-- The server-only start boundary stores the canonical opening snapshot. A
-- client must never populate the match projection during lobby creation.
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
  if v_uid is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if p_game_mode not in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
    'century', 'team_century', 'shootout', 'points'
  ) then
    raise exception 'Unsupported game mode.' using errcode = '22023';
  end if;
  if jsonb_typeof(coalesce(p_settings, '{}'::jsonb)) <> 'object'
     or jsonb_typeof(coalesce(p_initial_snapshot, '{}'::jsonb)) <> 'object' then
    raise exception 'Settings and initial snapshot must be JSON objects.' using errcode = '22023';
  end if;
  if coalesce(p_initial_snapshot, '{}'::jsonb) <> '{}'::jsonb then
    raise exception 'Opening game state is server-owned.' using errcode = '23514';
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
    v_uid, v_uid, p_game_mode, coalesce(p_settings, '{}'::jsonb), '{}'::jsonb,
    p_join_token_digest, p_backup_code_digest, p_join_expires_at
  ) returning * into v_match;
  insert into public.live_match_participants(match_id, user_id, role, approval_status)
    values (v_match.id, v_uid, 'scorer', 'approved');
  insert into public.live_match_events(
    match_id, sequence_no, actor_id, idempotency_key, event_type, payload
  ) values (
    v_match.id, 1, v_uid, gen_random_uuid(), 'match_created',
    jsonb_build_object('mode', p_game_mode)
  );
  update public.live_matches set sequence_no = 1 where id = v_match.id;
  return jsonb_build_object(
    'match_id', v_match.id,
    'sequence_no', 1,
    'status', v_match.status
  );
end;
$$;
