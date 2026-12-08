-- Add a bundled avatar identity to each player profile and improve Friends
-- discovery without widening privacy or authentication rules.

alter table public.match_participants
  add column avatar_id text not null default 'cue_01'
    check (avatar_id in (
      'ball_01', 'ball_02', 'ball_03', 'ball_04', 'ball_05', 'ball_06', 'ball_07', 'ball_08',
      'cue_01', 'cue_02', 'cue_03', 'cue_04', 'cue_05', 'cue_06', 'cue_07', 'cue_08',
      'geometry_01', 'geometry_02', 'geometry_03', 'geometry_04',
      'geometry_05', 'geometry_06', 'geometry_07', 'geometry_08',
      'emblem_01', 'emblem_02', 'emblem_03', 'emblem_04',
      'emblem_05', 'emblem_06', 'emblem_07', 'emblem_08'
    ));

alter table public.profiles
  add column avatar_id text not null default 'cue_01'
    check (avatar_id in (
      'ball_01', 'ball_02', 'ball_03', 'ball_04', 'ball_05', 'ball_06', 'ball_07', 'ball_08',
      'cue_01', 'cue_02', 'cue_03', 'cue_04', 'cue_05', 'cue_06', 'cue_07', 'cue_08',
      'geometry_01', 'geometry_02', 'geometry_03', 'geometry_04',
      'geometry_05', 'geometry_06', 'geometry_07', 'geometry_08',
      'emblem_01', 'emblem_02', 'emblem_03', 'emblem_04',
      'emblem_05', 'emblem_06', 'emblem_07', 'emblem_08'
    )),
  add column featured_achievement_id text;

create or replace function public.update_my_avatar(p_avatar_id text)
returns table (id uuid, avatar_id text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if p_avatar_id is null or p_avatar_id not in (
    'ball_01', 'ball_02', 'ball_03', 'ball_04', 'ball_05', 'ball_06', 'ball_07', 'ball_08',
    'cue_01', 'cue_02', 'cue_03', 'cue_04', 'cue_05', 'cue_06', 'cue_07', 'cue_08',
    'geometry_01', 'geometry_02', 'geometry_03', 'geometry_04',
    'geometry_05', 'geometry_06', 'geometry_07', 'geometry_08',
    'emblem_01', 'emblem_02', 'emblem_03', 'emblem_04',
    'emblem_05', 'emblem_06', 'emblem_07', 'emblem_08'
  ) then
    raise exception 'Choose an available PotIQ avatar.' using errcode = '22023';
  end if;

  update public.profiles p
    set avatar_id = p_avatar_id, updated_at = now()
    where p.id = v_user_id;
  if not found then
    raise exception 'Profile not found.' using errcode = 'P0002';
  end if;
  update auth.users u
    set raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb)
      || jsonb_build_object('avatar_id', p_avatar_id),
      updated_at = now()
    where u.id = v_user_id;
  return query select p.id, p.avatar_id
    from public.profiles p where p.id = v_user_id;
end;
$$;
revoke all on function public.update_my_avatar(text)
  from public, anon, service_role;
grant execute on function public.update_my_avatar(text) to authenticated;

create or replace function public.update_my_featured_achievement(p_achievement_id text)
returns table (id uuid, featured_achievement_id text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_achievement_id text := nullif(btrim(p_achievement_id), '');
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if v_achievement_id is not null and
      (char_length(v_achievement_id) > 80 or
       v_achievement_id !~ '^[a-z0-9_]+$') then
    raise exception 'Invalid achievement identifier.' using errcode = '22023';
  end if;
  update public.profiles p
    set featured_achievement_id = v_achievement_id, updated_at = now()
    where p.id = v_user_id;
  if not found then
    raise exception 'Profile not found.' using errcode = 'P0002';
  end if;
  update auth.users u
    set raw_user_meta_data = coalesce(u.raw_user_meta_data, '{}'::jsonb)
      || jsonb_build_object('featured_achievement_id', v_achievement_id),
      updated_at = now()
    where u.id = v_user_id;
  return query select p.id, p.featured_achievement_id
    from public.profiles p where p.id = v_user_id;
end;
$$;
revoke all on function public.update_my_featured_achievement(text)
  from public, anon, service_role;
grant execute on function public.update_my_featured_achievement(text)
  to authenticated;

drop function public.search_players(text);
create function public.search_players(search_term text)
returns table (
  id uuid,
  potiq_id text,
  username text,
  display_name text,
  avatar_url text,
  avatar_id text
)
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  term text := btrim(search_term);
  escaped_term text;
  recent_searches integer;
begin
  perform public.require_premium_for_social();
  if left(term, 1) = '@' then
    term := btrim(substring(term from 2));
  end if;
  if term is null or char_length(term) < 3 or char_length(term) > 64
     or term ~ '[[:cntrl:]]' then
    raise exception 'Enter at least 3 characters to search.'
      using errcode = '22023';
  end if;
  escaped_term := replace(replace(replace(term, '!', '!!'), '%', '!%'), '_', '!_');

  perform pg_advisory_xact_lock(
    hashtextextended(auth.uid()::text || ':player_search', 0)
  );
  delete from public.player_search_events
  where searched_at < now() - interval '2 days';
  select count(*) into recent_searches
  from public.player_search_events
  where searched_by = auth.uid()
    and searched_at > now() - interval '1 minute';
  if recent_searches >= 30 then
    raise exception 'Search limit reached. Try again shortly.'
      using errcode = '54000';
  end if;
  insert into public.player_search_events(searched_by) values (auth.uid());

  return query
  select p.id, p.potiq_id, p.username, p.display_name, p.avatar_url, p.avatar_id
  from public.profiles p
  where p.id <> auth.uid()
    and public.can_view_profile_category(p.id, 'profile')
    and (
      lower(p.username) like '%' || lower(escaped_term) || '%' escape '!'
      or lower(coalesce(p.display_name, ''))
        like '%' || lower(escaped_term) || '%' escape '!'
      or upper(p.potiq_id) = upper(term)
    )
  order by
    case
      when lower(p.username) = lower(term) then 0
      when upper(p.potiq_id) = upper(term) then 1
      when lower(coalesce(p.display_name, '')) = lower(term) then 2
      else 3
    end,
    lower(coalesce(p.display_name, '')),
    lower(p.username)
  limit 20;
end;
$$;

revoke all on function public.search_players(text) from public, anon;
grant execute on function public.search_players(text) to authenticated;

comment on column public.profiles.avatar_id is
  'Stable ID for one of the bundled PotIQ cue-sports avatars; no uploaded image is stored.';
comment on column public.profiles.featured_achievement_id is
  'Player-selected achievement identifier. The client revalidates it against earned evidence before display.';
