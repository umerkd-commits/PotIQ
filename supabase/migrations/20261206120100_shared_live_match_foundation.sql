-- Shared authenticated live-match foundation for PotIQ's six launch modes.
-- Additive only: the existing Standard/Doubles tables and event history remain
-- unchanged. This file is not applied automatically.
--
-- The event log serializes permission-checked, idempotent actions and records
-- an authoritative sequence. Mode-specific rule validation/reduction still
-- belongs in trusted server reducers before this can be called a complete
-- server-authoritative scoring system.

create table public.live_matches (
  id uuid primary key default gen_random_uuid(),
  created_by uuid not null references auth.users(id) on delete restrict,
  manager_id uuid not null references auth.users(id) on delete restrict,
  game_mode text not null,
  status text not null default 'joining',
  settings jsonb not null default '{}'::jsonb,
  initial_snapshot jsonb not null default '{}'::jsonb,
  sequence_no bigint not null default 0,
  join_open boolean not null default true,
  join_token_digest text,
  backup_code_digest text,
  join_expires_at timestamptz,
  invite_revoked_at timestamptz,
  manager_heartbeat_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz,
  constraint live_matches_game_mode check (game_mode in (
    'snooker_standard',
    'snooker_doubles_v1',
    'snooker_doubles_v2',
    'century',
    'team_century',
    'shootout',
    'points'
  )),
  constraint live_matches_status check (status in (
    'joining', 'live', 'completed', 'cancelled'
  )),
  constraint live_matches_sequence_nonnegative check (sequence_no >= 0),
  constraint live_matches_settings_object check (jsonb_typeof(settings) = 'object'),
  constraint live_matches_snapshot_object check (jsonb_typeof(initial_snapshot) = 'object'),
  constraint live_matches_token_digest check (
    join_token_digest is null or join_token_digest ~ '^[a-f0-9]{64}$'
  ),
  constraint live_matches_backup_digest check (
    backup_code_digest is null or backup_code_digest ~ '^[a-f0-9]{64}$'
  )
);

create table public.live_match_participants (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.live_matches(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete restrict,
  role text not null default 'participant',
  approval_status text not null default 'pending',
  joined_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  constraint live_match_participants_role check (role in ('participant', 'scorer', 'viewer')),
  constraint live_match_participants_approval check (approval_status in ('pending', 'approved', 'rejected')),
  constraint live_match_participants_unique unique (match_id, user_id)
);

create table public.live_match_events (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.live_matches(id) on delete cascade,
  sequence_no bigint not null,
  actor_id uuid not null references auth.users(id) on delete restrict,
  idempotency_key uuid not null,
  event_type text not null,
  payload jsonb not null default '{}'::jsonb,
  reference_event_id uuid references public.live_match_events(id) on delete restrict,
  created_at timestamptz not null default now(),
  constraint live_match_events_sequence_unique unique (match_id, sequence_no),
  constraint live_match_events_actor_idempotency unique (match_id, actor_id, idempotency_key),
  constraint live_match_events_sequence_positive check (sequence_no > 0),
  constraint live_match_events_type_length check (char_length(btrim(event_type)) between 1 and 80),
  constraint live_match_events_payload_object check (jsonb_typeof(payload) = 'object')
);

-- Per-account invite-guess budget. No client grants or read policy are added.
create table public.live_match_join_attempts (
  user_id uuid primary key references auth.users(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  attempts integer not null default 0 check (attempts >= 0)
);

create index live_matches_created_by_idx on public.live_matches(created_by, created_at desc);
create index live_matches_manager_idx on public.live_matches(manager_id, status);
create unique index live_matches_join_token_digest_idx on public.live_matches(join_token_digest)
  where join_token_digest is not null and invite_revoked_at is null;
create unique index live_matches_backup_code_digest_idx on public.live_matches(backup_code_digest)
  where backup_code_digest is not null and invite_revoked_at is null;
create index live_match_participants_user_idx on public.live_match_participants(user_id, approval_status);
create index live_match_events_order_idx on public.live_match_events(match_id, sequence_no);
revoke all on public.live_match_join_attempts from public, anon, authenticated;

create or replace function public.is_live_match_approved_member(target_match uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1 from public.live_match_participants p
    where p.match_id = target_match
      and p.user_id = auth.uid()
      and p.approval_status = 'approved'
  );
$$;

create or replace function public.is_live_match_manager(target_match uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select auth.uid() is not null and exists (
    select 1 from public.live_matches m
    where m.id = target_match and m.manager_id = auth.uid()
  );
$$;

create or replace function public.can_read_live_match_roster(target_match uuid)
returns boolean
language sql stable security definer
set search_path = public, pg_temp
as $$
  select public.is_live_match_approved_member(target_match)
    or public.is_live_match_manager(target_match)
    or exists (
      select 1 from public.live_match_participants p
      where p.match_id = target_match and p.user_id = auth.uid()
        and p.approval_status = 'pending'
    );
$$;

revoke all on function public.is_live_match_approved_member(uuid) from public, anon;
revoke all on function public.is_live_match_manager(uuid) from public, anon;
revoke all on function public.can_read_live_match_roster(uuid) from public, anon;
grant execute on function public.is_live_match_approved_member(uuid) to authenticated;
grant execute on function public.is_live_match_manager(uuid) to authenticated;
grant execute on function public.can_read_live_match_roster(uuid) to authenticated;

alter table public.live_matches enable row level security;
alter table public.live_match_participants enable row level security;
alter table public.live_match_events enable row level security;
alter table public.live_match_join_attempts enable row level security;

create policy live_matches_read on public.live_matches
  for select to authenticated using (
    public.is_live_match_approved_member(id) or manager_id = auth.uid()
  );
create policy live_participants_read on public.live_match_participants
  for select to authenticated using (public.can_read_live_match_roster(match_id));
create policy live_events_read on public.live_match_events
  for select to authenticated using (public.is_live_match_approved_member(match_id));

revoke all on public.live_matches from public, anon, authenticated;
revoke all on public.live_match_participants from public, anon, authenticated;
revoke all on public.live_match_events from public, anon, authenticated;
grant select on public.live_matches to authenticated;
grant select on public.live_match_participants to authenticated;
grant select on public.live_match_events to authenticated;

-- Creation and all mutations are transactional, permission-checked RPCs.
create or replace function public.create_live_match(
  p_game_mode text,
  p_settings jsonb,
  p_initial_snapshot jsonb,
  p_join_token_digest text,
  p_backup_code_digest text,
  p_join_expires_at timestamptz
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  if p_game_mode not in ('snooker_standard','snooker_doubles_v1','snooker_doubles_v2','century','team_century','shootout','points') then
    raise exception 'Unsupported game mode.' using errcode = '22023';
  end if;
  if jsonb_typeof(coalesce(p_settings, '{}'::jsonb)) <> 'object'
     or jsonb_typeof(coalesce(p_initial_snapshot, '{}'::jsonb)) <> 'object' then
    raise exception 'Settings and initial snapshot must be JSON objects.' using errcode = '22023';
  end if;
  if p_join_token_digest is null or p_backup_code_digest is null
     or p_join_token_digest !~ '^[a-f0-9]{64}$'
     or p_backup_code_digest !~ '^[a-f0-9]{64}$'
     or p_join_expires_at is null or p_join_expires_at <= now() then
    raise exception 'A valid expiring invite digest is required.' using errcode = '22023';
  end if;
  insert into public.live_matches (
    created_by, manager_id, game_mode, settings, initial_snapshot,
    join_token_digest, backup_code_digest, join_expires_at
  ) values (
    v_uid, v_uid, p_game_mode, coalesce(p_settings, '{}'::jsonb),
    coalesce(p_initial_snapshot, '{}'::jsonb), p_join_token_digest,
    p_backup_code_digest, p_join_expires_at
  ) returning * into v_match;
  insert into public.live_match_participants(match_id, user_id, role, approval_status)
  values (v_match.id, v_uid, 'scorer', 'approved');
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
  values (v_match.id, 1, v_uid, gen_random_uuid(), 'match_created', jsonb_build_object('mode', p_game_mode));
  update public.live_matches set sequence_no = 1 where id = v_match.id;
  return jsonb_build_object('match_id', v_match.id, 'sequence_no', 1, 'status', v_match.status);
end;
$$;

create or replace function public.join_live_match(p_token_digest text, p_backup_digest text default null)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_participant public.live_match_participants%rowtype;
  v_uid uuid := auth.uid();
  v_attempts integer;
begin
  if v_uid is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  if (p_token_digest is null or p_token_digest !~ '^[a-f0-9]{64}$')
     and (p_backup_digest is null or p_backup_digest !~ '^[a-f0-9]{64}$') then
    raise exception 'Invalid invite.' using errcode = '22023';
  end if;
  insert into public.live_match_join_attempts(user_id, window_started_at, attempts)
    values (v_uid, now(), 1)
    on conflict (user_id) do update set
      window_started_at = case
        when public.live_match_join_attempts.window_started_at < now() - interval '15 minutes' then now()
        else public.live_match_join_attempts.window_started_at
      end,
      attempts = case
        when public.live_match_join_attempts.window_started_at < now() - interval '15 minutes' then 1
        else public.live_match_join_attempts.attempts + 1
      end
    returning attempts into v_attempts;
  if v_attempts > 10 then
    return jsonb_build_object('error', 'Too many invite attempts. Try again later.', 'code', 'rate_limited');
  end if;
  select * into v_match from public.live_matches m
    where m.invite_revoked_at is null and m.join_open
      and m.join_expires_at > now()
      and (m.join_token_digest = p_token_digest or (p_backup_digest is not null and m.backup_code_digest = p_backup_digest))
      and m.status in ('joining','live')
    limit 1 for update;
  if not found then return jsonb_build_object('error', 'Invite is invalid, expired, revoked, or closed.', 'code', 'invalid_invite'); end if;
  if v_match.created_by = v_uid then return jsonb_build_object('error', 'Match creator is already a participant.', 'code', 'already_member'); end if;
  select * into v_participant from public.live_match_participants
    where match_id = v_match.id and user_id = v_uid;
  if found then
    return jsonb_build_object('match_id', v_match.id, 'participant_id', v_participant.id, 'approval_status', v_participant.approval_status, 'duplicate', true);
  end if;
  insert into public.live_match_participants(match_id, user_id, role, approval_status)
    values (v_match.id, v_uid, 'participant', 'pending') returning * into v_participant;
  return jsonb_build_object('match_id', v_match.id, 'participant_id', v_participant.id, 'approval_status', 'pending', 'duplicate', false);
end;
$$;

create or replace function public.approve_live_match_join(p_match_id uuid, p_user_id uuid, p_approve boolean)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_seq bigint;
  v_status text;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  if v_match.status not in ('joining','live') then raise exception 'Only an active match can approve join requests.' using errcode = '22023'; end if;
  update public.live_match_participants
    set approval_status = case when p_approve then 'approved' else 'rejected' end
    where match_id = p_match_id and user_id = p_user_id and approval_status = 'pending'
    returning approval_status into v_status;
  if not found then raise exception 'No pending participant request exists.' using errcode = 'P0002'; end if;
  v_seq := v_match.sequence_no + 1;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'join_' || v_status, jsonb_build_object('participant_user_id', p_user_id));
  update public.live_matches set sequence_no = v_seq where id = p_match_id;
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq, 'approval_status', v_status);
end;
$$;

create or replace function public.set_live_match_role(p_match_id uuid, p_user_id uuid, p_role text)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_seq bigint;
begin
  if p_role not in ('participant','scorer','viewer') then raise exception 'Invalid participant role.' using errcode = '22023'; end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  if v_match.status not in ('joining','live') then raise exception 'Only an active match can change roles.' using errcode = '22023'; end if;
  if p_user_id = v_match.manager_id then raise exception 'Current manager role cannot be changed.' using errcode = '22023'; end if;
  update public.live_match_participants set role = p_role
    where match_id = p_match_id and user_id = p_user_id and approval_status = 'approved';
  if not found then raise exception 'Approved participant not found.' using errcode = 'P0002'; end if;
  v_seq := v_match.sequence_no + 1;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'role_changed', jsonb_build_object('participant_user_id', p_user_id, 'role', p_role));
  update public.live_matches set sequence_no = v_seq where id = p_match_id;
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

create or replace function public.replace_live_match_invite(
  p_match_id uuid, p_token_digest text, p_backup_digest text, p_expires_at timestamptz, p_join_open boolean
)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_match public.live_matches%rowtype; v_seq bigint;
begin
  if p_token_digest is null or p_backup_digest is null or p_expires_at is null
     or p_token_digest !~ '^[a-f0-9]{64}$' or p_backup_digest !~ '^[a-f0-9]{64}$'
     or p_expires_at <= now() then
    raise exception 'A valid expiring invite is required.' using errcode = '22023';
  end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  if v_match.status in ('completed','cancelled') then raise exception 'Completed matches cannot change invitations.' using errcode = '22023'; end if;
  v_seq := v_match.sequence_no + 1;
  update public.live_matches set join_token_digest = p_token_digest, backup_code_digest = p_backup_digest,
    join_expires_at = p_expires_at, invite_revoked_at = null, join_open = p_join_open, sequence_no = v_seq
    where id = p_match_id;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'invite_rotated', jsonb_build_object('join_open', p_join_open, 'expires_at', p_expires_at));
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

create or replace function public.revoke_live_match_invite(p_match_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_match public.live_matches%rowtype; v_seq bigint;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  v_seq := v_match.sequence_no + 1;
  update public.live_matches set join_open = false, invite_revoked_at = now(), sequence_no = v_seq where id = p_match_id;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'invite_revoked', '{}'::jsonb);
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

create or replace function public.start_live_match(p_match_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_match public.live_matches%rowtype; v_seq bigint;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  if v_match.status <> 'joining' then raise exception 'Match cannot be started from its current state.' using errcode = '22023'; end if;
  v_seq := v_match.sequence_no + 1;
  update public.live_matches set status = 'live', started_at = now(), sequence_no = v_seq where id = p_match_id;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'match_started', '{}'::jsonb);
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

create or replace function public.end_live_match(p_match_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_match public.live_matches%rowtype; v_seq bigint;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then raise exception 'Manager permission required.' using errcode = '42501'; end if;
  if v_match.status <> 'live' then raise exception 'Only a live match can be completed.' using errcode = '22023'; end if;
  v_seq := v_match.sequence_no + 1;
  update public.live_matches set status = 'completed', join_open = false, completed_at = now(), sequence_no = v_seq where id = p_match_id;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'match_completed', '{}'::jsonb);
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

create or replace function public.append_live_match_event(
  p_match_id uuid,
  p_expected_sequence bigint,
  p_idempotency_key uuid,
  p_event_type text,
  p_payload jsonb,
  p_reference_event_id uuid default null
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
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  if p_expected_sequence is null or p_idempotency_key is null or p_event_type is null
     or char_length(btrim(p_event_type)) not between 1 and 80
     or p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'Invalid event envelope.' using errcode = '22023';
  end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status <> 'live' then raise exception 'Live match not found.' using errcode = 'P0002'; end if;
  select role into v_role from public.live_match_participants
    where match_id = p_match_id and user_id = auth.uid() and approval_status = 'approved';
  if v_role is null or (v_role <> 'scorer' and v_match.manager_id <> auth.uid()) then
    raise exception 'Scorer permission required.' using errcode = '42501';
  end if;
  select * into v_event from public.live_match_events
    where match_id = p_match_id and actor_id = auth.uid() and idempotency_key = p_idempotency_key;
  if found then
    if v_event.event_type is distinct from p_event_type
       or v_event.payload is distinct from p_payload
       or v_event.reference_event_id is distinct from p_reference_event_id then
      raise exception 'Idempotency key was already used for a different event.' using errcode = '22023';
    end if;
    return jsonb_build_object('duplicate', true, 'sequence_no', v_event.sequence_no, 'event_id', v_event.id);
  end if;
  if p_expected_sequence <> v_match.sequence_no then
    raise exception 'Stale match sequence; reload before retrying.' using errcode = '40001', detail = v_match.sequence_no::text;
  end if;
  if p_reference_event_id is not null and not exists (
    select 1 from public.live_match_events where id = p_reference_event_id and match_id = p_match_id
  ) then raise exception 'Referenced event does not belong to this match.' using errcode = '23503'; end if;
  v_next := v_match.sequence_no + 1;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload, reference_event_id)
    values (p_match_id, v_next, auth.uid(), p_idempotency_key, p_event_type, p_payload, p_reference_event_id)
    returning * into v_event;
  update public.live_matches set sequence_no = v_next where id = p_match_id;
  return jsonb_build_object('duplicate', false, 'sequence_no', v_next, 'event_id', v_event.id);
end;
$$;

-- Presence uses a 30-second manager lease. The first approved scorer with a
-- heartbeat during the last 60 seconds is selected by join time then user id.
-- Promotion and audit event insertion occur under the match row lock. A
-- reconnecting original creator does not reclaim management automatically.
create or replace function public.heartbeat_live_match(p_match_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_role text;
  v_candidate uuid;
  v_seq bigint;
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status not in ('joining','live') then raise exception 'Active match not found.' using errcode = 'P0002'; end if;
  update public.live_match_participants set last_seen_at = now()
    where match_id = p_match_id and user_id = auth.uid() and approval_status = 'approved'
    returning role into v_role;
  if not found then raise exception 'Approved participant required.' using errcode = '42501'; end if;
  if v_match.manager_heartbeat_at < now() - interval '30 seconds' then
    select user_id into v_candidate from public.live_match_participants
      where match_id = p_match_id and user_id <> v_match.manager_id
        and approval_status = 'approved' and role = 'scorer'
        and last_seen_at > now() - interval '60 seconds'
      order by joined_at asc, user_id asc limit 1;
    if v_candidate is not null then
      v_seq := v_match.sequence_no + 1;
      update public.live_matches set manager_id = v_candidate, manager_heartbeat_at = now(), sequence_no = v_seq
        where id = p_match_id;
      insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
        values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'manager_handover',
          jsonb_build_object('previous_manager_id', v_match.manager_id, 'new_manager_id', v_candidate));
      return jsonb_build_object('match_id', p_match_id, 'manager_id', v_candidate, 'sequence_no', v_seq, 'handed_over', true);
    end if;
  end if;
  if v_match.manager_id = auth.uid() then
    update public.live_matches set manager_heartbeat_at = now() where id = p_match_id;
  end if;
  return jsonb_build_object('match_id', p_match_id, 'manager_id', v_match.manager_id, 'sequence_no', v_match.sequence_no, 'handed_over', false);
end;
$$;

create or replace function public.handover_live_match(p_match_id uuid, p_new_manager_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare v_match public.live_matches%rowtype; v_seq bigint;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status not in ('joining','live') then raise exception 'Only an active match can hand over management.' using errcode = '22023'; end if;
  if p_new_manager_id is null or p_new_manager_id = v_match.manager_id then
    raise exception 'A different approved scorer is required.' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.live_match_participants
    where match_id = p_match_id and user_id = p_new_manager_id
      and approval_status = 'approved' and role = 'scorer'
  ) then raise exception 'New manager must be an approved scorer.' using errcode = '42501'; end if;
  v_seq := v_match.sequence_no + 1;
  update public.live_matches set manager_id = p_new_manager_id,
    manager_heartbeat_at = now(), sequence_no = v_seq where id = p_match_id;
  insert into public.live_match_events(match_id, sequence_no, actor_id, idempotency_key, event_type, payload)
    values (p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'manager_handover',
      jsonb_build_object('previous_manager_id', v_match.manager_id, 'new_manager_id', p_new_manager_id, 'manual', true));
  return jsonb_build_object('match_id', p_match_id, 'manager_id', p_new_manager_id, 'sequence_no', v_seq);
end;
$$;

revoke all on function public.create_live_match(text,jsonb,jsonb,text,text,timestamptz) from public, anon;
revoke all on function public.join_live_match(text,text) from public, anon;
revoke all on function public.approve_live_match_join(uuid,uuid,boolean) from public, anon;
revoke all on function public.set_live_match_role(uuid,uuid,text) from public, anon;
revoke all on function public.replace_live_match_invite(uuid,text,text,timestamptz,boolean) from public, anon;
revoke all on function public.revoke_live_match_invite(uuid) from public, anon;
revoke all on function public.start_live_match(uuid) from public, anon;
revoke all on function public.end_live_match(uuid) from public, anon;
revoke all on function public.append_live_match_event(uuid,bigint,uuid,text,jsonb,uuid) from public, anon;
revoke all on function public.heartbeat_live_match(uuid) from public, anon;
revoke all on function public.handover_live_match(uuid,uuid) from public, anon;
grant execute on function public.create_live_match(text,jsonb,jsonb,text,text,timestamptz) to authenticated;
grant execute on function public.join_live_match(text,text) to authenticated;
grant execute on function public.approve_live_match_join(uuid,uuid,boolean) to authenticated;
grant execute on function public.set_live_match_role(uuid,uuid,text) to authenticated;
grant execute on function public.replace_live_match_invite(uuid,text,text,timestamptz,boolean) to authenticated;
grant execute on function public.revoke_live_match_invite(uuid) to authenticated;
grant execute on function public.start_live_match(uuid) to authenticated;
grant execute on function public.end_live_match(uuid) to authenticated;
grant execute on function public.append_live_match_event(uuid,bigint,uuid,text,jsonb,uuid) to authenticated;
grant execute on function public.heartbeat_live_match(uuid) to authenticated;
grant execute on function public.handover_live_match(uuid,uuid) to authenticated;

comment on table public.live_matches is
  'Additive shared live-match envelope. Mode settings and initial snapshot are mode-owned; events are append-only and sequenced.';
comment on table public.live_match_events is
  'Serialized authenticated event/audit log. RPC enforces actor roles, idempotency and sequence; game-rule reducer validation is a separate required server component.';
