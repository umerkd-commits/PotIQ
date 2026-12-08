-- Event-driven Friends activity for completed Standard Snooker and Doubles
-- matches already stored in the existing match schema.
-- The event ledger is server-written; callers can only read a filtered feed
-- through list_friend_activity().

create table public.friend_activity_events (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  event_type text not null default 'match_completed'
    check (event_type = 'match_completed'),
  created_at timestamptz not null default now(),
  constraint friend_activity_event_once
    unique (match_id, player_id, event_type)
);

create index friend_activity_player_created_idx
  on public.friend_activity_events(player_id, created_at desc);

alter table public.friend_activity_events enable row level security;
revoke all on public.friend_activity_events from public, anon, authenticated;

create or replace function private.record_friend_match_completion()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if tg_op = 'INSERT' then
    if new.status <> 'completed' then return new; end if;
  elsif new.status <> 'completed' or old.status = 'completed' then
    return new;
  end if;

  if new.status = 'completed' then
    insert into public.friend_activity_events(match_id, player_id)
    select new.id, participant.user_id
    from public.match_participants participant
    where participant.match_id = new.id
      and participant.user_id is not null
    on conflict (match_id, player_id, event_type) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function private.record_friend_match_completion()
  from public, anon, authenticated, service_role;

create trigger matches_record_friend_completion
  after insert or update of status on public.matches
  for each row execute function private.record_friend_match_completion();

create or replace function public.list_friend_activity(p_limit integer default 50)
returns table (
  activity_id uuid,
  player_name text,
  game_mode text,
  completed_at timestamptz
)
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
begin
  perform public.require_premium_for_social();

  return query
  select
    activity_event.id,
    case
      when public.can_view_profile_category(activity_event.player_id, 'profile')
        then coalesce(nullif(btrim(profile.display_name), ''), 'A friend')
      else 'A friend'
    end,
    m.game_mode,
    coalesce(m.ended_at, activity_event.created_at)
  from public.friend_activity_events activity_event
  join public.matches m on m.id = activity_event.match_id
  join public.profiles profile on profile.id = activity_event.player_id
  where activity_event.player_id <> auth.uid()
    and m.status = 'completed'
    and m.game_mode in (
      'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2'
    )
    and public.is_friend_with(activity_event.player_id)
    and public.can_view_profile_category(activity_event.player_id, 'activity')
    and public.can_view_match_results(m.id)
  order by coalesce(m.ended_at, activity_event.created_at) desc, activity_event.id
  limit greatest(1, least(coalesce(p_limit, 50), 50));
end;
$$;
revoke all on function public.list_friend_activity(integer) from public, anon;
grant execute on function public.list_friend_activity(integer) to authenticated;

comment on table public.friend_activity_events is
  'Server-generated completed Standard/Doubles match activity; never directly readable by clients.';
comment on function public.list_friend_activity(integer) is
  'Lists current friends’ completed match events only when Premium, activity visibility, friend relationship, and match-result privacy all allow access.';
