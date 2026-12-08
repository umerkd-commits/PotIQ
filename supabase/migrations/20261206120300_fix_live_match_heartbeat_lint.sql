-- Keep the shared live-match heartbeat function free of unused state.
create or replace function public.heartbeat_live_match(p_match_id uuid)
returns jsonb
language plpgsql security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_candidate uuid;
  v_seq bigint;
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.status not in ('joining','live') then raise exception 'Active match not found.' using errcode = 'P0002'; end if;
  update public.live_match_participants set last_seen_at = now()
    where match_id = p_match_id and user_id = auth.uid() and approval_status = 'approved';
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
