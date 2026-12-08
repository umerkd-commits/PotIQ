-- Free authenticated accounts may use QR/shared multiplayer for Standard and
-- Doubles. Modes outside this basic set still require verified Premium.
-- This migration is additive and must be reviewed/applied by the project owner.

create or replace function public.live_match_requires_premium(target_match uuid)
returns boolean
language sql stable security definer
set search_path = public, private, pg_temp
as $$
  select coalesce(bool_or(m.game_mode not in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2'
  )), true)
  from public.live_matches m
  where m.id = target_match;
$$;
revoke all on function public.live_match_requires_premium(uuid)
  from public, anon;
grant execute on function public.live_match_requires_premium(uuid)
  to authenticated;

create or replace function private.require_active_premium_for_live_write()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  target_user uuid;
  target_match uuid;
  target_mode text;
begin
  if tg_table_name = 'live_matches' then
    target_user := new.created_by;
    target_mode := new.game_mode;
  elsif tg_table_name = 'live_match_join_attempts' then
    -- Guess throttling remains enabled for every account. The actual match
    -- join is authorized by the participant insert trigger after its mode is
    -- known, so a guess counter itself must not require Premium.
    return new;
  elsif tg_table_name = 'live_match_participants' then
    if tg_op = 'UPDATE' and new.approval_status = old.approval_status
       and new.role = old.role then
      return new;
    end if;
    target_user := new.user_id;
    target_match := new.match_id;
  else
    target_user := new.actor_id;
    target_match := new.match_id;
  end if;

  if target_mode is null and target_match is not null then
    select m.game_mode into target_mode
    from public.live_matches m
    where m.id = target_match;
  end if;

  if target_mode in (
    'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2'
  ) then
    return new;
  end if;
  if not private.premium_user_is_active(target_user) then
    raise exception 'Active, verified PotIQ Premium is required for this live mode.'
      using errcode = '42501';
  end if;
  return new;
end;
$$;

drop policy if exists live_matches_read on public.live_matches;
create policy live_matches_read on public.live_matches
  for select to authenticated using (
    (not public.live_match_requires_premium(id)
      or public.has_active_premium_access())
    and (public.is_live_match_approved_member(id) or manager_id = auth.uid())
  );

drop policy if exists live_participants_read on public.live_match_participants;
create policy live_participants_read on public.live_match_participants
  for select to authenticated using (
    (not public.live_match_requires_premium(match_id)
      or public.has_active_premium_access())
    and public.can_read_live_match_roster(match_id)
  );

drop policy if exists live_events_read on public.live_match_events;
create policy live_events_read on public.live_match_events
  for select to authenticated using (
    (not public.live_match_requires_premium(match_id)
      or public.has_active_premium_access())
    and public.is_live_match_approved_member(match_id)
  );

-- The column remains smallint for on-disk compatibility. Standard Snooker
-- accepts any positive odd frame target within that type; Doubles keeps its
-- existing approved set.
alter table public.matches drop constraint if exists matches_best_of;
alter table public.matches add constraint matches_best_of check (
  (game_mode = 'snooker_standard'
    and best_of between 1 and 32767 and best_of % 2 = 1)
  or (game_mode in ('snooker_doubles_v1', 'snooker_doubles_v2')
    and best_of in (1, 3, 5, 7, 9, 11, 13))
);
