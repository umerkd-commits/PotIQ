-- Retained private match archives also require an owner-approved retention
-- outcome. Do not allow Auth deletion to cascade them before that decision.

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
  v_personal_archives integer := 0;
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
  select count(*) into v_subscription_records
    from public.premium_subscription_entitlements where user_id = v_user_id;
  select count(*) into v_personal_archives
    from public.personal_match_archives where owner_id = v_user_id;

  if v_standard_created > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_matches_created','count',v_standard_created)); end if;
  if v_standard_participations > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_match_participation','count',v_standard_participations)); end if;
  if v_standard_scoring_events > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','standard_scoring_events','count',v_standard_scoring_events)); end if;
  if v_guest_match_references > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','owned_guest_match_references','count',v_guest_match_references)); end if;
  if v_live_created > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_matches','count',v_live_created)); end if;
  if v_live_participations > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_participation','count',v_live_participations)); end if;
  if v_live_event_actors > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','shared_live_event_actor','count',v_live_event_actors)); end if;
  if v_subscription_records > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','store_subscription_history','count',v_subscription_records)); end if;
  if v_personal_archives > 0 then v_blockers := v_blockers || jsonb_build_array(jsonb_build_object('code','private_match_archives','count',v_personal_archives)); end if;

  return jsonb_build_object('request_id',p_request_id,'status',v_request.status,'user_id',v_user_id,'blockers',v_blockers);
end;
$$;

revoke all on function public.preflight_account_deletion(uuid)
  from public, anon, authenticated;
grant execute on function public.preflight_account_deletion(uuid)
  to service_role;
