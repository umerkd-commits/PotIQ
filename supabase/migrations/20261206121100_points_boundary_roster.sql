-- Keep live match slots and the Points ledger in sync. Late arrivals default
-- to viewer; a live Points player can be added only through the server-only
-- atomic approval + canonical event function below.

create or replace function public.guard_live_match_participant_roster()
returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_status text;
begin
  select status into v_status from public.live_matches where id = new.match_id;
  if tg_op = 'INSERT' and v_status = 'live' and new.role <> 'viewer' then
    new.role := 'viewer';
  end if;
  if v_status = 'live' and new.approval_status = 'approved'
     and new.role <> 'viewer' and coalesce(auth.role(), '') <> 'service_role'
     and (tg_op = 'INSERT' or old.approval_status <> 'approved'
       or old.role <> new.role) then
    raise exception 'A running match cannot add a scorer or player outside the trusted mode-specific roster event.'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

create or replace function public.approve_live_match_join(
  p_match_id uuid,
  p_user_id uuid,
  p_approve boolean
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_role text;
  v_seq bigint;
  v_status text;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status not in ('joining','live') then
    raise exception 'Only an active match can approve join requests.' using errcode = '22023';
  end if;
  select role into v_role from public.live_match_participants
    where match_id = p_match_id and user_id = p_user_id
      and approval_status = 'pending' for update;
  if not found then raise exception 'No pending participant request exists.' using errcode = 'P0002'; end if;
  if v_match.status = 'live' and p_approve and v_role <> 'viewer' then
    raise exception 'A running match can approve late arrivals as viewers only; a Points player requires a canonical boundary event.'
      using errcode = '22023';
  end if;
  update public.live_match_participants
    set approval_status = case when p_approve then 'approved' else 'rejected' end
    where match_id = p_match_id and user_id = p_user_id and approval_status = 'pending'
    returning approval_status into v_status;
  v_seq := v_match.sequence_no + 1;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'join_' || v_status, jsonb_build_object('participant_user_id', p_user_id, 'role', v_role));
  update public.live_matches set sequence_no = v_seq where id = p_match_id;
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq, 'approval_status', v_status);
end;
$$;

create or replace function public.approve_live_match_join_with_role(
  p_match_id uuid,
  p_user_id uuid,
  p_approve boolean,
  p_role text
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_seq bigint;
  v_status text;
begin
  if p_role not in ('participant','scorer','viewer') then
    raise exception 'Invalid participant role.' using errcode = '22023';
  end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status not in ('joining','live') then
    raise exception 'Only an active match can approve join requests.' using errcode = '22023';
  end if;
  if v_match.status = 'live' and p_approve
     and p_role <> 'viewer' then
    raise exception 'Running matches accept late arrivals as viewers only, except for trusted Points boundary joins.'
      using errcode = '22023';
  end if;
  update public.live_match_participants
    set approval_status = case when p_approve then 'approved' else 'rejected' end,
        role = p_role
    where match_id = p_match_id and user_id = p_user_id
      and approval_status = 'pending'
    returning approval_status into v_status;
  if not found then raise exception 'No pending participant request exists.' using errcode = 'P0002'; end if;
  v_seq := v_match.sequence_no + 1;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'join_' || v_status, jsonb_build_object('participant_user_id', p_user_id, 'role', p_role));
  update public.live_matches set sequence_no = v_seq where id = p_match_id;
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq, 'approval_status', v_status, 'role', p_role);
end;
$$;

revoke all on function public.approve_live_match_join_with_role(uuid,uuid,boolean,text)
  from public, anon;
grant execute on function public.approve_live_match_join_with_role(uuid,uuid,boolean,text)
  to authenticated;

create or replace function public.approve_live_points_player_join(
  p_match_id uuid,
  p_manager_id uuid,
  p_player_id uuid,
  p_new_role text,
  p_expected_sequence bigint,
  p_idempotency_key uuid,
  p_command jsonb,
  p_audit_event jsonb
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_participant public.live_match_participants%rowtype;
  v_event public.live_match_events%rowtype;
  v_payload jsonb;
  v_next bigint;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Trusted server role required.' using errcode = '42501';
  end if;
  if p_match_id is null or p_manager_id is null or p_player_id is null
     or p_expected_sequence is null or p_idempotency_key is null
     or p_new_role is null or p_new_role not in ('participant','scorer')
     or p_command is null or jsonb_typeof(p_command) <> 'object'
     or p_command->'request'->>'playerId' is distinct from p_player_id::text
     or p_command->'command'->>'type' is distinct from 'join_player'
     or p_command->'command'->'player'->>'id' is distinct from p_player_id::text
     or nullif(btrim(p_command->'command'->'player'->>'name'), '') is null
     or p_audit_event is null or jsonb_typeof(p_audit_event) <> 'object' then
    raise exception 'Invalid trusted Points roster event.' using errcode = '22023';
  end if;
  v_payload := jsonb_build_object('command', p_command, 'audit', p_audit_event);
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status <> 'live' or v_match.game_mode <> 'points'
     or v_match.manager_id <> p_manager_id then
    raise exception 'Live Points manager permission required.' using errcode = '42501';
  end if;
  select * into v_event from public.live_match_events
    where match_id = p_match_id and actor_id = p_manager_id
      and idempotency_key = p_idempotency_key;
  if found then
    select * into v_participant from public.live_match_participants
      where match_id = p_match_id and user_id = p_player_id;
    if v_event.event_type <> 'scoring_action'
       or v_event.payload is distinct from v_payload
       or v_participant.approval_status <> 'approved'
       or v_participant.role <> p_new_role then
      raise exception 'Idempotency key was already used for another roster event.' using errcode = '22023';
    end if;
    return jsonb_build_object('duplicate', true, 'sequence_no', v_event.sequence_no, 'event_id', v_event.id);
  end if;
  if p_expected_sequence <> v_match.sequence_no then
    raise exception 'Stale match sequence; reload before retrying.' using errcode = '40001', detail = v_match.sequence_no::text;
  end if;
  select * into v_participant from public.live_match_participants
    where match_id = p_match_id and user_id = p_player_id
      and approval_status = 'pending' for update;
  if not found then raise exception 'No pending Points player request exists.' using errcode = 'P0002'; end if;

  update public.live_match_participants
    set approval_status = 'approved', role = p_new_role
    where id = v_participant.id;
  v_next := v_match.sequence_no + 1;
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload
  ) values (
    p_match_id, v_next, p_manager_id, p_idempotency_key, 'scoring_action', v_payload
  ) returning * into v_event;
  update public.live_matches set sequence_no = v_next where id = p_match_id;
  return jsonb_build_object('duplicate', false, 'sequence_no', v_next, 'event_id', v_event.id);
end;
$$;

revoke all on function public.approve_live_points_player_join(uuid,uuid,uuid,text,bigint,uuid,jsonb,jsonb)
  from public, anon, authenticated;
grant execute on function public.approve_live_points_player_join(uuid,uuid,uuid,text,bigint,uuid,jsonb,jsonb)
  to service_role;

create or replace function public.depart_live_points_player(
  p_match_id uuid,
  p_manager_id uuid,
  p_player_id uuid,
  p_expected_sequence bigint,
  p_idempotency_key uuid,
  p_command jsonb,
  p_audit_event jsonb
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_participant public.live_match_participants%rowtype;
  v_event public.live_match_events%rowtype;
  v_payload jsonb;
  v_next bigint;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Trusted server role required.' using errcode = '42501';
  end if;
  if p_match_id is null or p_manager_id is null or p_player_id is null
     or p_expected_sequence is null or p_idempotency_key is null
     or p_command is null or jsonb_typeof(p_command) <> 'object'
     or p_command->'request'->>'playerId' is distinct from p_player_id::text
     or p_command->'command'->>'type' is distinct from 'depart_player'
     or p_command->'command'->>'playerId' is distinct from p_player_id::text
     or p_audit_event is null or jsonb_typeof(p_audit_event) <> 'object' then
    raise exception 'Invalid trusted Points departure event.' using errcode = '22023';
  end if;
  v_payload := jsonb_build_object('command', p_command, 'audit', p_audit_event);
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status <> 'live' or v_match.game_mode <> 'points'
     or v_match.manager_id <> p_manager_id then
    raise exception 'Live Points manager permission required.' using errcode = '42501';
  end if;
  if p_player_id = p_manager_id then
    raise exception 'The current manager must hand over before leaving.' using errcode = '22023';
  end if;
  select * into v_event from public.live_match_events
    where match_id = p_match_id and actor_id = p_manager_id
      and idempotency_key = p_idempotency_key;
  if found then
    select * into v_participant from public.live_match_participants
      where match_id = p_match_id and user_id = p_player_id;
    if v_event.event_type <> 'scoring_action'
       or v_event.payload is distinct from v_payload
       or v_participant.role <> 'viewer' then
      raise exception 'Idempotency key was already used for another departure.' using errcode = '22023';
    end if;
    return jsonb_build_object('duplicate', true, 'sequence_no', v_event.sequence_no, 'event_id', v_event.id);
  end if;
  if p_expected_sequence <> v_match.sequence_no then
    raise exception 'Stale match sequence; reload before retrying.' using errcode = '40001', detail = v_match.sequence_no::text;
  end if;
  select * into v_participant from public.live_match_participants
    where match_id = p_match_id and user_id = p_player_id
      and approval_status = 'approved' and role in ('participant','scorer')
    for update;
  if not found then raise exception 'Active Points player not found.' using errcode = 'P0002'; end if;

  update public.live_match_participants set role = 'viewer' where id = v_participant.id;
  v_next := v_match.sequence_no + 1;
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload
  ) values (
    p_match_id, v_next, p_manager_id, p_idempotency_key, 'scoring_action', v_payload
  ) returning * into v_event;
  update public.live_matches set sequence_no = v_next where id = p_match_id;
  return jsonb_build_object('duplicate', false, 'sequence_no', v_next, 'event_id', v_event.id);
end;
$$;

revoke all on function public.depart_live_points_player(uuid,uuid,uuid,bigint,uuid,jsonb,jsonb)
  from public, anon, authenticated;
grant execute on function public.depart_live_points_player(uuid,uuid,uuid,bigint,uuid,jsonb,jsonb)
  to service_role;
