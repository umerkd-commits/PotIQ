-- Extend Friends activity to completed shared matches whose completion was
-- written by the trusted live-match reducer. Legacy local/cloud match rows
-- remain covered by 20261206121800_friends_activity_feed.sql.

create table public.live_friend_activity_events (
  id uuid primary key default gen_random_uuid(),
  live_match_id uuid not null references public.live_matches(id) on delete cascade,
  player_id uuid not null references public.profiles(id) on delete cascade,
  event_type text not null default 'match_completed'
    check (event_type = 'match_completed'),
  created_at timestamptz not null default now(),
  constraint live_friend_activity_event_once
    unique (live_match_id, player_id, event_type)
);

create index live_friend_activity_player_created_idx
  on public.live_friend_activity_events(player_id, created_at desc);

alter table public.live_friend_activity_events enable row level security;
revoke all on public.live_friend_activity_events from public, anon, authenticated;

-- This stamp is set only when the trusted append RPC writes a scoring event
-- as the final reducer action. The older user-callable lifecycle end RPC can
-- mark a match completed, but cannot make that completion a verified result.
alter table public.live_matches
  add column verified_completed_at timestamptz;

create or replace function private.mark_verified_live_match_completion()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if old.verified_completed_at is not null then
    new.verified_completed_at := old.verified_completed_at;
    return new;
  end if;

  new.verified_completed_at := null;
  if new.status = 'completed'
     and old.status is distinct from 'completed'
     and coalesce(auth.role(), '') = 'service_role'
     and exists (
       select 1
       from public.live_match_events e
       where e.match_id = new.id
         and e.sequence_no = new.sequence_no
         and e.event_type = 'scoring_action'
         and jsonb_typeof(e.payload -> 'command') = 'object'
         and jsonb_typeof(e.payload -> 'audit') = 'object'
     ) then
    new.verified_completed_at := coalesce(new.completed_at, now());
  end if;
  return new;
end;
$$;
revoke all on function private.mark_verified_live_match_completion()
  from public, anon, authenticated, service_role;

create trigger live_matches_mark_verified_completion
  before update of status on public.live_matches
  for each row execute function private.mark_verified_live_match_completion();

-- Recover previously completed matches only when their final event is the
-- server-shaped scoring action emitted by the trusted reducer path.
update public.live_matches live_match
set verified_completed_at = live_match.completed_at
where live_match.status = 'completed'
  and live_match.completed_at is not null
  and live_match.game_mode in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
    'century', 'team_century', 'shootout', 'points'
  )
  and exists (
    select 1 from public.live_match_events started
    where started.match_id = live_match.id
      and started.sequence_no = 1
      and started.event_type = 'match_started'
      and started.payload ->> 'snapshot_sha256' ~ '^[a-f0-9]{64}$'
  )
  and exists (
    select 1 from public.live_match_events completed
    where completed.match_id = live_match.id
      and completed.sequence_no = live_match.sequence_no
      and completed.event_type = 'scoring_action'
      and jsonb_typeof(completed.payload -> 'command') = 'object'
      and jsonb_typeof(completed.payload -> 'audit') = 'object'
  );

create or replace function private.record_verified_live_match_activity()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  if new.status = 'completed'
     and new.verified_completed_at is not null
     and old.verified_completed_at is null then
    insert into public.live_friend_activity_events(live_match_id, player_id)
    select new.id, participant.user_id
    from public.live_match_participants participant
    where participant.match_id = new.id
      and participant.approval_status = 'approved'
      and (
        participant.role = 'participant'
        or (
          new.game_mode = 'points'
          and participant.role = 'viewer'
          and exists (
            select 1 from public.live_match_events roster_event
            where roster_event.match_id = new.id
              and roster_event.event_type = 'scoring_action'
              and roster_event.payload #>> '{command,request,playerId}' = participant.user_id::text
              and (
                roster_event.payload #>> '{command,request,role}' = 'participant'
                or roster_event.payload #>> '{command,command,type}' = 'depart_player'
              )
          )
        )
      )
    on conflict (live_match_id, player_id, event_type) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function private.record_verified_live_match_activity()
  from public, anon, authenticated, service_role;

create trigger live_matches_record_verified_activity
  after update of status on public.live_matches
  for each row execute function private.record_verified_live_match_activity();

insert into public.live_friend_activity_events(live_match_id, player_id)
select live_match.id, participant.user_id
from public.live_matches live_match
join public.live_match_participants participant
  on participant.match_id = live_match.id
where live_match.status = 'completed'
  and live_match.verified_completed_at is not null
  and participant.approval_status = 'approved'
  and (
    participant.role = 'participant'
    or (
      live_match.game_mode = 'points'
      and participant.role = 'viewer'
      and exists (
        select 1 from public.live_match_events roster_event
        where roster_event.match_id = live_match.id
          and roster_event.event_type = 'scoring_action'
          and roster_event.payload #>> '{command,request,playerId}' = participant.user_id::text
          and (
            roster_event.payload #>> '{command,request,role}' = 'participant'
            or roster_event.payload #>> '{command,command,type}' = 'depart_player'
          )
      )
    )
  )
on conflict (live_match_id, player_id, event_type) do nothing;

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
  with visible_activity as (
    select
      activity_event.id as activity_id,
      case
        when public.can_view_profile_category(activity_event.player_id, 'profile')
          then coalesce(nullif(btrim(profile.display_name), ''), 'A friend')
        else 'A friend'
      end as player_name,
      match_row.game_mode,
      coalesce(match_row.ended_at, activity_event.created_at) as completed_at
    from public.friend_activity_events activity_event
    join public.matches match_row on match_row.id = activity_event.match_id
    join public.profiles profile on profile.id = activity_event.player_id
    where activity_event.player_id <> auth.uid()
      and match_row.status = 'completed'
      and match_row.game_mode in (
        'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2'
      )
      and public.is_friend_with(activity_event.player_id)
      and public.can_view_profile_category(activity_event.player_id, 'activity')
      and public.can_view_match_results(match_row.id)

    union all

    select
      activity_event.id as activity_id,
      case
        when public.can_view_profile_category(activity_event.player_id, 'profile')
          then coalesce(nullif(btrim(profile.display_name), ''), 'A friend')
        else 'A friend'
      end as player_name,
      live_match.game_mode,
      coalesce(live_match.verified_completed_at, activity_event.created_at)
        as completed_at
    from public.live_friend_activity_events activity_event
    join public.live_matches live_match
      on live_match.id = activity_event.live_match_id
    join public.profiles profile on profile.id = activity_event.player_id
    where activity_event.player_id <> auth.uid()
      and live_match.status = 'completed'
      and live_match.verified_completed_at is not null
      and live_match.game_mode in (
        'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
        'century', 'team_century', 'shootout', 'points'
      )
      and public.is_friend_with(activity_event.player_id)
      and public.can_view_profile_category(activity_event.player_id, 'activity')
      and not exists (
        select 1
        from public.live_friend_activity_events result_player
        where result_player.live_match_id = live_match.id
          and not public.can_view_profile_category(result_player.player_id, 'results')
      )
  )
  select visible.activity_id, visible.player_name,
    visible.game_mode, visible.completed_at
  from visible_activity visible
  order by visible.completed_at desc, visible.activity_id
  limit greatest(1, least(coalesce(p_limit, 50), 50));
end;
$$;
revoke all on function public.list_friend_activity(integer) from public, anon;
grant execute on function public.list_friend_activity(integer) to authenticated;

comment on column public.live_matches.verified_completed_at is
  'Set by the trusted scoring append only when its final reducer event completes the match.';
comment on table public.live_friend_activity_events is
  'Idempotent activity index for players in trusted, completed shared matches; raw rows are not client-readable.';
comment on function public.list_friend_activity(integer) is
  'Lists completed legacy Standard/Doubles and trusted shared-mode activity only for active Premium friends whose activity and all match-result privacy settings allow it.';
