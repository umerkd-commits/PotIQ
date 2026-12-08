-- Bring databases that already applied the first processor version forward
-- without resetting history. The earlier migration source was corrected after
-- it had been applied to the isolated local database.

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
  -- Expired/refunded rows are still retained billing history. Hold until the
  -- owner approves their retention treatment and cancellation is confirmed.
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
