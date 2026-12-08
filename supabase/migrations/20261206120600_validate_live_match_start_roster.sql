-- Starting a shared match requires the minimum registered roster for its mode.

create or replace function public.live_match_minimum_players(target_mode text)
returns integer
language sql
immutable
set search_path = public, pg_temp
as $$
  select case target_mode
    when 'snooker_standard' then 2
    when 'snooker_doubles_v1' then 4
    when 'snooker_doubles_v2' then 4
    when 'century' then 2
    when 'team_century' then 2
    when 'shootout' then 2
    when 'points' then 2
    else null
  end;
$$;

revoke all on function public.live_match_minimum_players(text) from public, anon;
grant execute on function public.live_match_minimum_players(text) to authenticated;

create or replace function public.start_live_match(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_seq bigint;
  v_minimum integer;
  v_approved integer;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status <> 'joining' then
    raise exception 'Match cannot be started from its current state.' using errcode = '22023';
  end if;
  v_minimum := public.live_match_minimum_players(v_match.game_mode);
  select count(*) into v_approved from public.live_match_participants
    where match_id = p_match_id and approval_status = 'approved';
  if v_minimum is null or v_approved < v_minimum then
    raise exception 'Approve the minimum roster before starting this mode.'
      using errcode = '22023';
  end if;

  v_seq := v_match.sequence_no + 1;
  update public.live_matches
    set status = 'live', started_at = now(), sequence_no = v_seq
    where id = p_match_id;
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload
  ) values (
    p_match_id, v_seq, auth.uid(), gen_random_uuid(), 'match_started', '{}'::jsonb
  );
  return jsonb_build_object('match_id', p_match_id, 'sequence_no', v_seq);
end;
$$;

revoke all on function public.start_live_match(uuid) from public, anon;
grant execute on function public.start_live_match(uuid) to authenticated;
