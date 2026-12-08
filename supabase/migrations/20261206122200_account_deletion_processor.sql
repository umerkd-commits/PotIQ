-- Auditable policy-aware account deletion processor. Accounts with any match
-- history are held until the owner approves retention/anonymization semantics.

alter table public.account_deletion_requests
  add column hold_reason text;
alter table public.account_deletion_requests
  drop constraint account_deletion_requests_status_check;
alter table public.account_deletion_requests
  add constraint account_deletion_requests_status_check
    check (status in ('pending', 'in_progress', 'policy_hold', 'completed', 'rejected'));
alter table public.account_deletion_requests
  drop constraint account_deletion_requests_processed_state;
alter table public.account_deletion_requests
  add constraint account_deletion_requests_processed_state check (
    (status in ('pending', 'in_progress', 'policy_hold') and processed_at is null)
    or (status in ('completed', 'rejected') and processed_at is not null)
  );
drop index public.account_deletion_one_active_per_user;
create unique index account_deletion_one_active_per_user
  on public.account_deletion_requests(requester_id)
  where requester_id is not null and status in ('pending', 'in_progress', 'policy_hold');

-- Preserve Standard/Doubles match history even if an account deletion races
-- with the read-only preflight. Existing participants already have a NO ACTION
-- profile FK; this extends that protection to match creators.
alter table public.matches drop constraint matches_created_by_fkey;
alter table public.matches add constraint matches_created_by_fkey
  foreign key (created_by) references auth.users(id) on delete restrict;

-- scoring_events.user_id was historically unconstrained. A NOT VALID FK keeps
-- old rows untouched while preserving new event references against deletion.
do $body$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.scoring_events'::regclass
      and conname = 'scoring_events_user_id_fkey'
  ) then
    alter table public.scoring_events
      add constraint scoring_events_user_id_fkey
      foreign key (user_id) references public.profiles(id)
      on delete restrict not valid;
  end if;
end;
$body$;

create table public.account_deletion_processing_events (
  id uuid primary key default gen_random_uuid(),
  request_id uuid not null references public.account_deletion_requests(id) on delete restrict,
  event_key text not null,
  outcome text not null check (outcome in ('policy_hold', 'preflight_blocked', 'completed')),
  policy_id text,
  details jsonb not null default '{}'::jsonb check (jsonb_typeof(details) = 'object'),
  created_at timestamptz not null default now(),
  constraint account_deletion_processing_event_once unique (request_id, event_key)
);

-- Replace the earlier zero-argument RPC so consent is checked at the trusted
-- database boundary, not merely by client UI.
revoke all on function public.request_account_deletion() from public, anon, authenticated;
drop function public.request_account_deletion();
create or replace function public.request_account_deletion(p_confirmation text)
returns table (request_id uuid, request_status text, submitted_at timestamptz)
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_request public.account_deletion_requests%rowtype;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if p_confirmation is distinct from 'DELETE' then
    raise exception 'Explicit deletion confirmation is required.' using errcode = '22023';
  end if;
  perform pg_advisory_xact_lock(hashtextextended(v_user_id::text || ':account_deletion', 0));
  select * into v_request
    from public.account_deletion_requests r
    where r.requester_id = v_user_id and r.status in ('pending', 'in_progress', 'policy_hold')
    order by r.requested_at desc limit 1 for update;
  if not found then
    insert into public.account_deletion_requests(requester_id)
      values (v_user_id) returning * into v_request;
  end if;
  return query select v_request.id, v_request.status, v_request.requested_at;
end;
$$;
revoke all on function public.request_account_deletion(text) from public, anon;
grant execute on function public.request_account_deletion(text) to authenticated;

alter table public.account_deletion_processing_events enable row level security;
revoke all on public.account_deletion_processing_events from public, anon, authenticated;

create or replace function public.record_account_deletion_policy_hold(
  p_request_id uuid,
  p_event_key text,
  p_policy_id text,
  p_details jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_request public.account_deletion_requests%rowtype;
  v_inserted uuid;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Trusted processor permission required.' using errcode = '42501';
  end if;
  if p_request_id is null or p_event_key is null
     or p_event_key !~ '^[A-Za-z0-9._:-]{1,100}$'
     or p_details is null or jsonb_typeof(p_details) <> 'object' then
    raise exception 'Invalid processing audit event.' using errcode = '22023';
  end if;
  select * into v_request from public.account_deletion_requests
    where id = p_request_id for update;
  if not found then
    raise exception 'Deletion request not found.' using errcode = 'P0002';
  end if;
  if v_request.status = 'completed' then
    return jsonb_build_object('request_id', p_request_id, 'status', 'completed', 'outcome', 'completed', 'audit_recorded', false);
  end if;
  if v_request.status not in ('pending', 'in_progress', 'policy_hold') then
    raise exception 'Deletion request is not eligible for a policy hold.' using errcode = '55000';
  end if;
  update public.account_deletion_requests
    set status = 'policy_hold',
        hold_reason = coalesce(nullif(btrim(p_details->>'hold_reason'), ''), 'Owner-approved retention policy required.'),
        updated_at = now()
    where id = p_request_id;
  insert into public.account_deletion_processing_events
    (request_id, event_key, outcome, policy_id, details)
  values (p_request_id, p_event_key, 'policy_hold', nullif(btrim(p_policy_id), ''), p_details)
  on conflict (request_id, event_key) do nothing
  returning id into v_inserted;
  return jsonb_build_object(
    'request_id', p_request_id,
    'status', 'policy_hold',
    'outcome', 'policy_hold',
    'audit_recorded', v_inserted is not null
  );
end;
$$;

create or replace function public.preflight_account_deletion(p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_request public.account_deletion_requests%rowtype;
  v_user_id uuid;
  v_standard_created integer := 0;
  v_standard_participations integer := 0;
  v_standard_scoring_events integer := 0;
  v_guest_match_references integer := 0;
  v_live_created integer := 0;
  v_live_participations integer := 0;
  v_live_event_actors integer := 0;
  v_subscription_records integer := 0;
  v_blockers jsonb := '[]'::jsonb;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Trusted processor permission required.' using errcode = '42501';
  end if;
  select * into v_request from public.account_deletion_requests
    where id = p_request_id for update;
  if not found then raise exception 'Deletion request not found.' using errcode = 'P0002'; end if;
  if v_request.status not in ('pending', 'in_progress', 'policy_hold', 'completed') then
    raise exception 'Deletion request is not eligible for processing.' using errcode = '55000';
  end if;
  v_user_id := v_request.requester_id;
  if v_user_id is null then
    return jsonb_build_object('request_id', p_request_id, 'status', v_request.status, 'user_id', null, 'blockers', '[]'::jsonb);
  end if;

  select count(*) into v_standard_created from public.matches where created_by = v_user_id;
  select count(*) into v_standard_participations from public.match_participants where user_id = v_user_id;
  select count(*) into v_standard_scoring_events from public.scoring_events where user_id = v_user_id;
  select count(*) into v_guest_match_references
    from public.guest_players g join public.match_participants p on p.guest_player_id = g.id
    where g.created_by = v_user_id;
  select count(*) into v_live_created from public.live_matches
    where created_by = v_user_id or manager_id = v_user_id;
  select count(*) into v_live_participations from public.live_match_participants where user_id = v_user_id;
  select count(*) into v_live_event_actors from public.live_match_events where actor_id = v_user_id;
  -- Even expired/refunded rows are retained billing history. Hold until the
  -- owner approves their retention treatment and any active store contract is
  -- confirmed cancelled outside PotIQ.
  select count(*) into v_subscription_records
    from public.premium_subscription_entitlements where user_id = v_user_id;

  if v_standard_created > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_matches_created','count',v_standard_created)); end if;
  if v_standard_participations > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_match_participation','count',v_standard_participations)); end if;
  if v_standard_scoring_events > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_scoring_events','count',v_standard_scoring_events)); end if;
  if v_guest_match_references > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','owned_guest_match_references','count',v_guest_match_references)); end if;
  if v_live_created > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_matches','count',v_live_created)); end if;
  if v_live_participations > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_participation','count',v_live_participations)); end if;
  if v_live_event_actors > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_event_actor','count',v_live_event_actors)); end if;
  if v_subscription_records > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','store_subscription_history','count',v_subscription_records)); end if;

  return jsonb_build_object('request_id',p_request_id,'status',v_request.status,'user_id',v_user_id,'blockers',v_blockers);
end;
$$;

create or replace function public.complete_account_deletion(p_request_id uuid, p_event_key text)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v_request public.account_deletion_requests%rowtype; v_event uuid;
begin
  if auth.role() is distinct from 'service_role' then
    raise exception 'Trusted processor permission required.' using errcode = '42501';
  end if;
  select * into v_request from public.account_deletion_requests where id = p_request_id for update;
  if not found then raise exception 'Deletion request not found.' using errcode = 'P0002'; end if;
  if v_request.requester_id is not null then
    raise exception 'Account deletion has not been confirmed by Auth Admin.' using errcode = '55000';
  end if;
  if p_event_key is null or p_event_key !~ '^[A-Za-z0-9._:-]{1,100}$' then
    raise exception 'Invalid completion audit event key.' using errcode = '22023';
  end if;
  if v_request.status <> 'completed' then
    update public.account_deletion_requests
      set status = 'completed', processed_at = coalesce(processed_at, now()),
          updated_at = now(), hold_reason = null
      where id = p_request_id;
  end if;
  insert into public.account_deletion_processing_events(request_id,event_key,outcome,details)
    values (p_request_id,p_event_key,'completed',jsonb_build_object('auth_user_missing',true))
    on conflict (request_id,event_key) do nothing returning id into v_event;
  return jsonb_build_object('request_id',p_request_id,'status','completed','audit_recorded',v_event is not null);
end;
$$;

revoke all on function public.record_account_deletion_policy_hold(uuid,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.preflight_account_deletion(uuid) from public, anon, authenticated;
revoke all on function public.complete_account_deletion(uuid,text) from public, anon, authenticated;
grant execute on function public.record_account_deletion_policy_hold(uuid,text,text,jsonb) to service_role;
grant execute on function public.preflight_account_deletion(uuid) to service_role;
grant execute on function public.complete_account_deletion(uuid,text) to service_role;

comment on table public.account_deletion_processing_events is
  'Service-role-only idempotent audit events. Policy holds never delete accounts or associated data.';
