-- Additive player identity, friendship, blocking, and privacy controls.
-- This migration is source code only and has not been applied to any project.

alter table public.profiles
  add column potiq_id text,
  add column match_results_visibility text not null default 'friends'
    check (match_results_visibility in ('public', 'friends', 'private')),
  add column statistics_visibility text not null default 'friends'
    check (statistics_visibility in ('public', 'friends', 'private')),
  add column rankings_visibility text not null default 'public'
    check (rankings_visibility in ('public', 'friends', 'private')),
  add column profile_visibility text not null default 'public'
    check (profile_visibility in ('public', 'friends', 'private')),
  add column activity_visibility text not null default 'friends'
    check (activity_visibility in ('public', 'friends', 'private'));

update public.profiles
set potiq_id = 'POTIQ-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10))
where potiq_id is null;

alter table public.profiles alter column potiq_id set not null;
alter table public.profiles alter column potiq_id
  set default ('POTIQ-' || upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)));
create unique index profiles_potiq_id_unique on public.profiles (potiq_id);

create table public.friend_relationships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending'
    check (status in ('pending', 'accepted')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint friend_relationships_not_self check (requester_id <> receiver_id),
  constraint friend_relationships_direction_unique unique (requester_id, receiver_id)
);

create index friend_relationships_receiver_status_idx
  on public.friend_relationships (receiver_id, status, created_at desc);
create index friend_relationships_requester_status_idx
  on public.friend_relationships (requester_id, status, created_at desc);

create table public.player_blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  constraint player_blocks_not_self check (blocker_id <> blocked_id)
);

create table public.player_search_events (
  id bigint generated always as identity primary key,
  searched_by uuid not null references public.profiles(id) on delete cascade,
  searched_at timestamptz not null default now()
);
create index player_search_events_rate_idx
  on public.player_search_events (searched_by, searched_at desc);

alter table public.friend_relationships enable row level security;
alter table public.player_blocks enable row level security;
alter table public.player_search_events enable row level security;

create policy friend_relationships_participant_read on public.friend_relationships
  for select to authenticated
  using (requester_id = auth.uid() or receiver_id = auth.uid());
create policy player_blocks_owner_read on public.player_blocks
  for select to authenticated using (blocker_id = auth.uid());

revoke all on public.friend_relationships from anon;
revoke all on public.player_blocks from anon;
revoke all on public.player_search_events from anon;
revoke insert, update, delete on public.friend_relationships from authenticated;
revoke insert, update, delete on public.player_blocks from authenticated;
revoke all on public.player_search_events from authenticated;
grant select on public.friend_relationships, public.player_blocks to authenticated;

create or replace function public.is_friend_with(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select auth.uid() is not null and exists (
    select 1 from public.friend_relationships r
    where r.status = 'accepted'
      and ((r.requester_id = auth.uid() and r.receiver_id = target_user)
        or (r.receiver_id = auth.uid() and r.requester_id = target_user))
  );
$$;

create or replace function public.can_view_profile_category(
  target_user uuid,
  category text
)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = target_user
      and (
        p.id = auth.uid()
        or case category
          when 'profile' then p.profile_visibility = 'public'
            or (p.profile_visibility = 'friends' and public.is_friend_with(p.id))
          when 'results' then p.match_results_visibility = 'public'
            or (p.match_results_visibility = 'friends' and public.is_friend_with(p.id))
          when 'statistics' then p.statistics_visibility = 'public'
            or (p.statistics_visibility = 'friends' and public.is_friend_with(p.id))
          when 'rankings' then p.rankings_visibility = 'public'
            or (p.rankings_visibility = 'friends' and public.is_friend_with(p.id))
          when 'activity' then p.activity_visibility = 'public'
            or (p.activity_visibility = 'friends' and public.is_friend_with(p.id))
          else false
        end
      )
      and not exists (
        select 1 from public.player_blocks b
        where (b.blocker_id = auth.uid() and b.blocked_id = p.id)
           or (b.blocker_id = p.id and b.blocked_id = auth.uid())
      )
  );
$$;

drop policy if exists profiles_read on public.profiles;
create policy profiles_read_scoped on public.profiles
  for select to authenticated
  using (public.can_view_profile_category(id, 'profile'));

-- Match results and event-derived statistics are visible only when every
-- registered participant permits this viewer to see results. Match members
-- retain access regardless of their own public profile setting.
create or replace function public.can_view_match_results(target_match uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.is_match_member(target_match)
    or exists (
      select 1
      from public.matches m
      where m.id = target_match
        and m.status = 'completed'
        and exists (
          select 1 from public.match_participants p
          where p.match_id = m.id and p.user_id is not null
        )
        and not exists (
          select 1 from public.match_participants p
          where p.match_id = m.id
            and p.user_id is not null
            and not public.can_view_profile_category(p.user_id, 'results')
        )
    );
$$;

drop policy if exists matches_read on public.matches;
create policy matches_read on public.matches
  for select to authenticated using (public.can_view_match_results(id));
drop policy if exists participants_read on public.match_participants;
create policy participants_read on public.match_participants
  for select to authenticated using (public.can_view_match_results(match_id));
drop policy if exists frames_read on public.frames;
create policy frames_read on public.frames
  for select to authenticated using (public.can_view_match_results(match_id));
drop policy if exists frame_results_read on public.frame_results;
create policy frame_results_read on public.frame_results
  for select to authenticated using (public.can_view_match_results(match_id));
drop policy if exists events_read on public.scoring_events;
create policy events_read on public.scoring_events
  for select to authenticated using (public.can_view_match_results(match_id));

create or replace function public.update_my_visibility(
  results text,
  statistics text,
  rankings text,
  profile text,
  activity text
)
returns void
language plpgsql
security invoker
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if results not in ('public', 'friends', 'private')
    or statistics not in ('public', 'friends', 'private')
    or rankings not in ('public', 'friends', 'private')
    or profile not in ('public', 'friends', 'private')
    or activity not in ('public', 'friends', 'private') then
    raise exception 'Invalid visibility value.' using errcode = '22023';
  end if;
  update public.profiles
  set match_results_visibility = results,
      statistics_visibility = statistics,
      rankings_visibility = rankings,
      profile_visibility = profile,
      activity_visibility = activity,
      updated_at = now()
  where id = auth.uid();
  if not found then
    raise exception 'Profile not found.' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.search_players(search_term text)
returns table (
  id uuid,
  potiq_id text,
  username text,
  display_name text,
  avatar_url text
)
language plpgsql
security definer
set search_path = public
as $$
declare
  term text := btrim(search_term);
  recent_searches integer;
begin
  if auth.uid() is null then
    raise exception 'Authentication required.' using errcode = '42501';
  end if;
  if term is null or char_length(term) < 3 or term !~ '^[A-Za-z0-9_.@-]+$' then
    raise exception 'Enter at least three letters, numbers, or allowed username characters.' using errcode = '22023';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(auth.uid()::text || ':player_search', 0));
  delete from public.player_search_events
    where searched_at < now() - interval '2 days';
  select count(*) into recent_searches
    from public.player_search_events
    where searched_by = auth.uid()
      and searched_at > now() - interval '1 minute';
  if recent_searches >= 30 then
    raise exception 'Search limit reached. Try again shortly.' using errcode = '54000';
  end if;
  insert into public.player_search_events(searched_by) values (auth.uid());

  return query
  select p.id, p.potiq_id, p.username, p.display_name, p.avatar_url
  from public.profiles p
  where p.id <> auth.uid()
    and public.can_view_profile_category(p.id, 'profile')
    and (left(lower(p.username), char_length(term)) = lower(term)
      or left(upper(p.potiq_id), char_length(term)) = upper(term))
  order by lower(p.username)
  limit 20;
end;
$$;

create or replace function public.send_friend_request(target_user uuid)
returns public.friend_relationships
language plpgsql
security definer
set search_path = public
as $$
declare
  actor uuid := auth.uid();
  current_row public.friend_relationships;
begin
  if actor is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  if target_user = actor then raise exception 'You cannot add yourself.' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtextextended(least(actor::text, target_user::text) || ':' || greatest(actor::text, target_user::text), 0));
  if not exists (select 1 from public.profiles p where p.id = target_user)
    or not public.can_view_profile_category(target_user, 'profile') then
    raise exception 'Player is unavailable.' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.player_blocks b where
      (b.blocker_id = actor and b.blocked_id = target_user)
      or (b.blocker_id = target_user and b.blocked_id = actor)) then
    raise exception 'This friendship is unavailable.' using errcode = '42501';
  end if;

  select * into current_row from public.friend_relationships r
    where r.requester_id = target_user and r.receiver_id = actor and r.status = 'pending'
    for update;
  if found then
    update public.friend_relationships set status = 'accepted', updated_at = now()
      where id = current_row.id returning * into current_row;
    return current_row;
  end if;
  if exists (select 1 from public.friend_relationships r
      where r.requester_id = actor and r.receiver_id = target_user) then
    raise exception 'A friend request or friendship already exists.' using errcode = '23505';
  end if;
  insert into public.friend_relationships(requester_id, receiver_id)
    values (actor, target_user) returning * into current_row;
  return current_row;
end;
$$;

create or replace function public.respond_friend_request(request_id uuid, accept boolean)
returns public.friend_relationships
language plpgsql
security definer
set search_path = public
as $$
declare current_row public.friend_relationships;
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  select * into current_row from public.friend_relationships r
    where r.id = request_id and r.receiver_id = auth.uid() and r.status = 'pending'
    for update;
  if not found then raise exception 'Friend request not found.' using errcode = 'P0002'; end if;
  if accept then
    if exists (select 1 from public.player_blocks b where
      (b.blocker_id = auth.uid() and b.blocked_id = current_row.requester_id)
      or (b.blocker_id = current_row.requester_id and b.blocked_id = auth.uid())) then
      raise exception 'This friendship is unavailable.' using errcode = '42501';
    end if;
    update public.friend_relationships set status = 'accepted', updated_at = now()
      where id = request_id returning * into current_row;
    return current_row;
  end if;
  delete from public.friend_relationships where id = request_id;
  return current_row;
end;
$$;

create or replace function public.cancel_friend_request(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  delete from public.friend_relationships
  where requester_id = auth.uid() and receiver_id = target_user and status = 'pending';
end;
$$;

create or replace function public.remove_friend(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  delete from public.friend_relationships r
  where r.status = 'accepted'
    and ((r.requester_id = auth.uid() and r.receiver_id = target_user)
      or (r.receiver_id = auth.uid() and r.requester_id = target_user));
end;
$$;

create or replace function public.block_player(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  if target_user = auth.uid() then raise exception 'You cannot block yourself.' using errcode = '22023'; end if;
  insert into public.player_blocks(blocker_id, blocked_id)
    values (auth.uid(), target_user) on conflict do nothing;
  delete from public.friend_relationships r
    where (r.requester_id = auth.uid() and r.receiver_id = target_user)
       or (r.receiver_id = auth.uid() and r.requester_id = target_user);
end;
$$;

create or replace function public.unblock_player(target_user uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required.' using errcode = '42501'; end if;
  delete from public.player_blocks where blocker_id = auth.uid() and blocked_id = target_user;
end;
$$;

create or replace function public.list_blocked_players()
returns table (
  id uuid,
  potiq_id text,
  username text,
  display_name text,
  avatar_url text
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.potiq_id, p.username, p.display_name, p.avatar_url
  from public.player_blocks b
  join public.profiles p on p.id = b.blocked_id
  where b.blocker_id = auth.uid()
  order by p.username;
$$;

revoke all on function public.is_friend_with(uuid) from public, anon;
revoke all on function public.can_view_profile_category(uuid, text) from public, anon;
revoke all on function public.can_view_match_results(uuid) from public, anon;
revoke all on function public.update_my_visibility(text, text, text, text, text) from public, anon;
revoke all on function public.search_players(text) from public, anon;
revoke all on function public.send_friend_request(uuid) from public, anon;
revoke all on function public.respond_friend_request(uuid, boolean) from public, anon;
revoke all on function public.cancel_friend_request(uuid) from public, anon;
revoke all on function public.remove_friend(uuid) from public, anon;
revoke all on function public.block_player(uuid) from public, anon;
revoke all on function public.unblock_player(uuid) from public, anon;
revoke all on function public.list_blocked_players() from public, anon;
grant execute on function public.is_friend_with(uuid) to authenticated;
grant execute on function public.can_view_profile_category(uuid, text) to authenticated;
grant execute on function public.can_view_match_results(uuid) to authenticated;
grant execute on function public.update_my_visibility(text, text, text, text, text) to authenticated;
grant execute on function public.search_players(text) to authenticated;
grant execute on function public.send_friend_request(uuid) to authenticated;
grant execute on function public.respond_friend_request(uuid, boolean) to authenticated;
grant execute on function public.cancel_friend_request(uuid) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.block_player(uuid) to authenticated;
grant execute on function public.unblock_player(uuid) to authenticated;
grant execute on function public.list_blocked_players() to authenticated;

comment on table public.friend_relationships is 'Authenticated player friend requests and accepted friendships.';
comment on table public.player_blocks is 'One-way player blocks; either-direction blocks prevent profile access and friend requests.';
comment on column public.profiles.potiq_id is 'Non-secret public player search identifier; never a match join token.';
