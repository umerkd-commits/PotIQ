-- Trusted append boundary for Deno reducers. Client roles cannot directly
-- start a shared game with an empty projection or append arbitrary actions.
-- The Edge Function must authenticate the caller, rebuild state, reduce the
-- command, then invoke these transaction-scoped RPCs with the verified actor.

alter table public.live_matches
  drop constraint live_matches_initial_snapshot_empty;

revoke all on function public.start_live_match(uuid) from public, anon, authenticated;
revoke all on function public.append_live_match_event(uuid,bigint,uuid,text,jsonb,uuid)
  from public, anon, authenticated;

create or replace function public.start_live_match_trusted(
  p_match_id uuid,
  p_actor_id uuid,
  p_initial_snapshot jsonb,
  p_idempotency_key uuid,
  p_snapshot_sha256 text
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_event public.live_match_events%rowtype;
  v_approved_count integer;
  v_next bigint;
  v_payload jsonb;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Trusted server role required.' using errcode = '42501';
  end if;
  if p_match_id is null or p_actor_id is null or p_idempotency_key is null
     or p_initial_snapshot is null or jsonb_typeof(p_initial_snapshot) <> 'object'
     or p_initial_snapshot = '{}'::jsonb
     or p_snapshot_sha256 is null or p_snapshot_sha256 !~ '^[a-f0-9]{64}$' then
    raise exception 'Invalid server-owned opening state.' using errcode = '22023';
  end if;

  v_payload := jsonb_build_object('snapshot_sha256', p_snapshot_sha256);
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found then raise exception 'Match not found.' using errcode = 'P0002'; end if;

  select * into v_event from public.live_match_events
    where match_id = p_match_id and actor_id = p_actor_id
      and idempotency_key = p_idempotency_key;
  if found then
    if v_event.event_type <> 'match_started' or v_event.payload is distinct from v_payload
       or v_match.initial_snapshot is distinct from p_initial_snapshot
       or v_match.status not in ('live','completed') then
      raise exception 'Idempotency key was already used for a different start.' using errcode = '22023';
    end if;
    return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_event.sequence_no, 'duplicate', true);
  end if;

  if v_match.manager_id <> p_actor_id then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status <> 'joining' then
    raise exception 'Match cannot be started from its current state.' using errcode = '22023';
  end if;
  select count(*) into v_approved_count from public.live_match_participants
    where match_id = p_match_id and approval_status = 'approved'
      and role <> 'viewer';
  if not public.live_match_roster_is_valid(v_match.game_mode, v_approved_count) then
    raise exception 'Approved roster is invalid for this game mode.' using errcode = '22023';
  end if;

  v_next := v_match.sequence_no + 1;
  update public.live_matches
    set status = 'live', initial_snapshot = p_initial_snapshot,
        started_at = now(), sequence_no = v_next
    where id = p_match_id;
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload
  ) values (
    p_match_id, v_next, p_actor_id, p_idempotency_key, 'match_started', v_payload
  ) returning * into v_event;
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_next, 'event_id', v_event.id, 'duplicate', false);
end;
$$;

create or replace function public.append_trusted_live_match_event(
  p_match_id uuid,
  p_expected_sequence bigint,
  p_actor_id uuid,
  p_idempotency_key uuid,
  p_command jsonb,
  p_audit_event jsonb,
  p_reference_event_id uuid default null,
  p_complete boolean default false
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_role text;
  v_event public.live_match_events%rowtype;
  v_next bigint;
  v_payload jsonb;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'Trusted server role required.' using errcode = '42501';
  end if;
  if p_match_id is null or p_expected_sequence is null or p_actor_id is null
     or p_idempotency_key is null or p_command is null
     or jsonb_typeof(p_command) <> 'object' or p_audit_event is null
     or jsonb_typeof(p_audit_event) <> 'object' then
    raise exception 'Invalid trusted scoring event.' using errcode = '22023';
  end if;
  v_payload := jsonb_build_object('command', p_command, 'audit', p_audit_event);

  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status <> 'live' then
    raise exception 'Live match not found.' using errcode = 'P0002';
  end if;
  select role into v_role from public.live_match_participants
    where match_id = p_match_id and user_id = p_actor_id and approval_status = 'approved';
  if v_role is null or (v_role <> 'scorer' and v_match.manager_id <> p_actor_id) then
    raise exception 'Scorer permission required.' using errcode = '42501';
  end if;

  select * into v_event from public.live_match_events
    where match_id = p_match_id and actor_id = p_actor_id
      and idempotency_key = p_idempotency_key;
  if found then
    if v_event.event_type <> 'scoring_action' or v_event.payload is distinct from v_payload
       or v_event.reference_event_id is distinct from p_reference_event_id then
      raise exception 'Idempotency key was already used for a different action.' using errcode = '22023';
    end if;
    return jsonb_build_object('duplicate', true, 'sequence_no', v_event.sequence_no, 'event_id', v_event.id);
  end if;
  if p_expected_sequence <> v_match.sequence_no then
    raise exception 'Stale match sequence; reload before retrying.' using errcode = '40001', detail = v_match.sequence_no::text;
  end if;
  if p_reference_event_id is not null and not exists (
    select 1 from public.live_match_events
      where id = p_reference_event_id and match_id = p_match_id
  ) then
    raise exception 'Referenced event does not belong to this match.' using errcode = '23503';
  end if;

  v_next := v_match.sequence_no + 1;
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload,
    reference_event_id
  ) values (
    p_match_id, v_next, p_actor_id, p_idempotency_key, 'scoring_action', v_payload,
    p_reference_event_id
  ) returning * into v_event;
  update public.live_matches
    set sequence_no = v_next,
        status = case when p_complete then 'completed' else status end,
        completed_at = case when p_complete then now() else completed_at end,
        join_open = case when p_complete then false else join_open end
    where id = p_match_id;
  return jsonb_build_object('duplicate', false, 'sequence_no', v_next, 'event_id', v_event.id);
end;
$$;

revoke all on function public.start_live_match_trusted(uuid,uuid,jsonb,uuid,text)
  from public, anon, authenticated;
revoke all on function public.append_trusted_live_match_event(uuid,bigint,uuid,uuid,jsonb,jsonb,uuid,boolean)
  from public, anon, authenticated;
grant execute on function public.start_live_match_trusted(uuid,uuid,jsonb,uuid,text)
  to service_role;
grant execute on function public.append_trusted_live_match_event(uuid,bigint,uuid,uuid,jsonb,jsonb,uuid,boolean)
  to service_role;

comment on function public.append_trusted_live_match_event(uuid,bigint,uuid,uuid,jsonb,jsonb,uuid,boolean) is
  'Server-only transaction boundary. Deno must authenticate, replay canonical state, validate the mode command and supply the derived audit event before this append.';

-- Late viewers can still read a running event stream. A late participant or
-- scorer would need a corresponding mode-specific canonical roster event;
-- until that transactional path exists, enforce the roster freeze in SQL so
-- direct authenticated RPC calls cannot bypass the Edge Function gate.
create or replace function public.guard_live_match_participant_roster()
returns trigger
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_status text;
begin
  select status into v_status from public.live_matches where id = new.match_id;
  if v_status = 'live' and new.approval_status = 'approved'
     and new.role <> 'viewer'
     and (tg_op = 'INSERT' or old.approval_status <> 'approved'
       or old.role <> new.role) then
    raise exception 'A running match cannot add a scorer or player before a trusted mode-specific roster event exists.'
      using errcode = '22023';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_live_match_participant_roster()
  from public, anon, authenticated;
drop trigger if exists live_match_participant_roster_guard
  on public.live_match_participants;
create trigger live_match_participant_roster_guard
  before insert or update of approval_status, role
  on public.live_match_participants
  for each row execute function public.guard_live_match_participant_roster();
