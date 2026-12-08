-- Validate both the minimum and mode-specific player-count shape before a
-- lobby starts. Team Century has equal-sized teams and accepts even rosters.

create or replace function public.live_match_roster_is_valid(
  target_mode text,
  player_count integer
)
returns boolean
language sql
stable
set search_path = public, pg_temp
as $$
  select case
    when target_mode = 'team_century' then player_count in (2, 4, 6, 8)
    else player_count between
      public.live_match_minimum_players(target_mode) and
      public.live_match_capacity(target_mode)
  end;
$$;

revoke all on function public.live_match_roster_is_valid(text, integer)
  from public, anon;
grant execute on function public.live_match_roster_is_valid(text, integer)
  to authenticated;

create or replace function public.start_live_match(p_match_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_match public.live_matches%rowtype;
  v_seq bigint;
  v_approved integer;
begin
  select * into v_match from public.live_matches where id = p_match_id for update;
  if not found or v_match.manager_id <> auth.uid() then
    raise exception 'Manager permission required.' using errcode = '42501';
  end if;
  if v_match.status <> 'joining' then
    raise exception 'Match cannot be started from its current state.' using errcode = '22023';
  end if;
  select count(*) into v_approved from public.live_match_participants
    where match_id = p_match_id and approval_status = 'approved';
  if not public.live_match_roster_is_valid(v_match.game_mode, v_approved) then
    raise exception 'Approved roster does not meet this mode''s player-count rules.'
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
