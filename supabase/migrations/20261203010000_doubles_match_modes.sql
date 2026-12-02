-- Additive doubles support. Does not edit the original Standard Snooker migration.
-- Not applied until this file is explicitly approved.
--
-- Team mapping stored by slot:
--   slot 0 and slot 2 = Team A (team_slot 0)
--   slot 1 and slot 3 = Team B (team_slot 1)
-- A row CHECK cannot count the other participants, so the roster rule is a
-- deferred constraint trigger. It runs when the participant statement commits.

-- Refuse to continue if anything already stored would break Standard Snooker.
do $$
begin
  if exists (
    select 1
    from public.matches
    where game_mode <> 'snooker_standard'
      or best_of not in (1, 3, 5, 7)
      or (winner_slot is not null and winner_slot not in (0, 1))
  ) then
    raise exception 'Existing matches are not Standard Snooker best of 1, 3, 5 or 7.';
  end if;

  if exists (
    select 1
    from public.matches match
    join lateral (
      select coalesce(array_agg(participant.slot order by participant.slot), '{}'::smallint[]) as slots
      from public.match_participants participant
      where participant.match_id = match.id
    ) roster on true
    where roster.slots <> '{}'::smallint[]
      and roster.slots <> array[0, 1]::smallint[]
  ) then
    raise exception 'Existing Standard Snooker matches do not have exactly slots 0 and 1.';
  end if;

  if exists (
    select 1
    from public.frames frame
    join public.matches match on match.id = frame.match_id
    where frame.breaker_slot not in (0, 1)
      or (frame.winner_slot is not null and frame.winner_slot not in (0, 1))
  ) then
    raise exception 'Existing frames do not use Standard Snooker slots.';
  end if;
end $$;

alter table public.matches drop constraint matches_standard_only;
alter table public.matches add constraint matches_game_mode check (
  game_mode in ('snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2')
);

alter table public.matches drop constraint matches_best_of;
alter table public.matches add constraint matches_best_of check (
  (
    game_mode = 'snooker_standard'
    and best_of in (1, 3, 5, 7)
  )
  or (
    game_mode in ('snooker_doubles_v1', 'snooker_doubles_v2')
    and best_of in (1, 3, 5, 7, 9, 11, 13)
  )
);

alter table public.match_participants drop constraint match_participants_slot;
alter table public.match_participants add constraint match_participants_slot check (
  slot between 0 and 3
);

alter table public.match_participants
  add column team_slot smallint generated always as (
    case when slot in (0, 2) then 0 else 1 end
  ) stored;

alter table public.match_participants
  add constraint match_participants_team check (team_slot in (0, 1));

comment on column public.match_participants.team_slot is
  'Derived from slot. Slots 0 and 2 are Team A. Slots 1 and 3 are Team B.';

alter table public.frames drop constraint frames_slots;
alter table public.frames add constraint frames_slots check (
  breaker_slot between 0 and 3
  and (winner_slot is null or winner_slot in (0, 1))
);

-- These checks must see every player in the match. The caller's row-security
-- policies are not used: a hidden match row would otherwise look like a
-- delete and skip the roster check. The functions return no rows. They are
-- not granted to API roles; triggers run them without an EXECUTE grant.
create or replace function public.enforce_match_roster_for(target uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  mode text;
  slots smallint[];
begin
  select game_mode into mode from public.matches where id = target;

  -- The match row is already gone during a cascading delete.
  if not found then
    return;
  end if;

  select coalesce(array_agg(participant.slot order by participant.slot), '{}'::smallint[])
    into slots
  from public.match_participants participant
  where participant.match_id = target;

  if mode = 'snooker_standard' and slots is distinct from array[0, 1]::smallint[] then
    raise exception 'A Standard Snooker match must have exactly two participants, in slots 0 and 1.'
      using errcode = '23514';
  elsif mode in ('snooker_doubles_v1', 'snooker_doubles_v2')
    and slots is distinct from array[0, 1, 2, 3]::smallint[] then
    raise exception 'A doubles match must have exactly four participants, in slots 0, 1, 2 and 3.'
      using errcode = '23514';
  elsif mode not in ('snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2') then
    raise exception 'This match mode is not supported.'
      using errcode = '23514';
  end if;
end;
$$;

create or replace function public.enforce_match_roster()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.enforce_match_roster_for(coalesce(new.match_id, old.match_id));
  return null;
end;
$$;

-- Deferred so both players in one insert are visible together.
-- A match row may still be created before its players, because the app saves
-- those in a later request. The first committed participant change must
-- leave the full roster in place.
create constraint trigger match_participants_roster
after insert or update or delete on public.match_participants
deferrable initially deferred
for each row
execute function public.enforce_match_roster();

create or replace function public.enforce_match_mode_roster()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if tg_op = 'UPDATE' and new.game_mode is distinct from old.game_mode then
    if exists (select 1 from public.match_participants where match_id = new.id) then
      perform public.enforce_match_roster_for(new.id);
    end if;
  end if;
  return null;
end;
$$;

create constraint trigger matches_mode_roster
after update of game_mode on public.matches
deferrable initially deferred
for each row
execute function public.enforce_match_mode_roster();

create or replace function public.enforce_frame_slots()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  mode text;
begin
  select game_mode into mode
  from public.matches
  where id = new.match_id;

  if not found then
    raise exception 'The frame does not belong to a match.'
      using errcode = '23503';
  end if;

  if new.winner_slot is not null and new.winner_slot not in (0, 1) then
    raise exception 'The frame winner must be 0 or 1.'
      using errcode = '23514';
  end if;

  if mode = 'snooker_standard' then
    if new.breaker_slot not in (0, 1) then
      raise exception 'A Standard Snooker breaker must be slot 0 or 1.'
        using errcode = '23514';
    end if;
  elsif mode in ('snooker_doubles_v1', 'snooker_doubles_v2') then
    if new.breaker_slot < 0 or new.breaker_slot > 3 then
      raise exception 'A doubles breaker must be player slot 0, 1, 2 or 3.'
        using errcode = '23514';
    end if;
  else
    raise exception 'This match mode is not supported.'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

create trigger frames_mode_slots
before insert or update on public.frames
for each row
execute function public.enforce_frame_slots();

create or replace function public.enforce_scoring_event_slots()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  mode text;
begin
  select game_mode into mode
  from public.matches
  where id = new.match_id;

  if not found then
    raise exception 'The scoring event does not belong to a match.'
      using errcode = '23503';
  end if;

  if mode = 'snooker_standard' then
    if new.player_slot is not null and new.player_slot not in (0, 1) then
      raise exception 'A Standard Snooker event must name player slot 0 or 1.'
        using errcode = '23514';
    end if;
  elsif new.player_slot is not null and (new.player_slot < 0 or new.player_slot > 3) then
    raise exception 'A doubles event must name player slot 0, 1, 2 or 3.'
      using errcode = '23514';
  end if;

  if new.awarded_to_slot is not null and new.awarded_to_slot not in (0, 1) then
    raise exception 'Points must be awarded to side 0 or 1.'
      using errcode = '23514';
  end if;

  return new;
end;
$$;

create trigger scoring_events_mode_slots
before insert on public.scoring_events
for each row
execute function public.enforce_scoring_event_slots();

-- Supabase grants new public functions to anon, authenticated, and
-- service_role by default. Revoking public alone does not remove those
-- grants. Triggers do not need them, and a direct call could probe a
-- private match by seeing which roster error comes back.
revoke all on function public.enforce_match_roster() from public, anon, authenticated, service_role;
revoke all on function public.enforce_match_roster_for(uuid) from public, anon, authenticated, service_role;
revoke all on function public.enforce_match_mode_roster() from public, anon, authenticated, service_role;
revoke all on function public.enforce_frame_slots() from public, anon, authenticated, service_role;
revoke all on function public.enforce_scoring_event_slots() from public, anon, authenticated, service_role;

-- Rollback, not executed. Run only after an explicit decision to remove doubles.
-- Delete doubles matches first. Existing Standard Snooker rows are not deleted.
--
-- delete from public.matches
-- where game_mode in ('snooker_doubles_v1', 'snooker_doubles_v2');
--
-- drop trigger if exists scoring_events_mode_slots on public.scoring_events;
-- drop trigger if exists frames_mode_slots on public.frames;
-- drop trigger if exists matches_mode_roster on public.matches;
-- drop trigger if exists match_participants_roster on public.match_participants;
--
-- drop function if exists public.enforce_scoring_event_slots();
-- drop function if exists public.enforce_frame_slots();
-- drop function if exists public.enforce_match_mode_roster();
-- drop function if exists public.enforce_match_roster_for(uuid);
-- drop function if exists public.enforce_match_roster();
--
-- alter table public.match_participants drop constraint if exists match_participants_team;
-- alter table public.match_participants drop column if exists team_slot;
--
-- alter table public.frames drop constraint frames_slots;
-- alter table public.frames add constraint frames_slots check (
--   breaker_slot in (0, 1) and (winner_slot is null or winner_slot in (0, 1))
-- );
--
-- alter table public.match_participants drop constraint match_participants_slot;
-- alter table public.match_participants add constraint match_participants_slot check (slot in (0, 1));
--
-- alter table public.matches drop constraint matches_best_of;
-- alter table public.matches add constraint matches_best_of check (best_of in (1, 3, 5, 7));
--
-- alter table public.matches drop constraint matches_game_mode;
-- alter table public.matches add constraint matches_standard_only check (game_mode = 'snooker_standard');
