-- Standard snooker matches for the player app.
-- Guest players are match records, not auth users.

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text not null,
  username text not null,
  avatar_url text,
  updated_at timestamptz not null default now()
);

create table public.guest_players (
  id uuid primary key,
  created_by uuid not null references auth.users (id) on delete cascade,
  display_name text not null,
  created_at timestamptz not null default now(),
  constraint guest_players_name_length check (char_length(btrim(display_name)) between 1 and 40)
);

create table public.matches (
  id uuid primary key,
  created_by uuid not null references auth.users (id) on delete cascade,
  game_mode text not null default 'snooker_standard',
  best_of smallint not null,
  status text not null default 'live',
  winner_slot smallint,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  created_at timestamptz not null default now(),
  constraint matches_standard_only check (game_mode = 'snooker_standard'),
  constraint matches_best_of check (best_of in (1, 3, 5, 7)),
  constraint matches_status check (status in ('live', 'completed')),
  constraint matches_winner check (winner_slot is null or winner_slot in (0, 1))
);

create table public.match_participants (
  id uuid primary key,
  match_id uuid not null references public.matches (id) on delete cascade,
  slot smallint not null,
  user_id uuid references public.profiles (id),
  guest_player_id uuid references public.guest_players (id),
  display_name text not null,
  avatar_url text,
  is_guest boolean not null default false,
  constraint match_participants_slot check (slot in (0, 1)),
  constraint match_participants_slot_unique unique (match_id, slot),
  constraint match_participants_identity check (
    (
      is_guest = false
      and user_id is not null
      and guest_player_id is null
    )
    or (
      is_guest = true
      and user_id is null
      and guest_player_id is not null
    )
  )
);

create table public.frames (
  id uuid primary key,
  match_id uuid not null references public.matches (id) on delete cascade,
  frame_number integer not null,
  breaker_slot smallint not null,
  winner_slot smallint,
  score_slot_0 integer,
  score_slot_1 integer,
  status text not null default 'live',
  end_reason text,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  constraint frames_number_unique unique (match_id, frame_number),
  constraint frames_status check (status in ('live', 'completed')),
  constraint frames_slots check (breaker_slot in (0, 1) and (winner_slot is null or winner_slot in (0, 1)))
);

create table public.frame_results (
  frame_id uuid primary key references public.frames (id) on delete cascade,
  match_id uuid not null references public.matches (id) on delete cascade,
  frame_number integer not null,
  winner_slot smallint,
  score_slot_0 integer not null,
  score_slot_1 integer not null,
  highest_break integer not null default 0,
  end_reason text not null,
  completed_at timestamptz not null default now(),
  constraint frame_results_winner check (winner_slot is null or winner_slot in (0, 1))
);

create table public.scoring_events (
  id uuid primary key,
  match_id uuid not null references public.matches (id) on delete cascade,
  frame_id uuid not null references public.frames (id) on delete cascade,
  frame_number integer not null,
  event_index integer not null,
  player_slot smallint,
  user_id uuid,
  guest_player_id uuid references public.guest_players (id),
  event_type text not null,
  points_awarded integer not null default 0,
  awarded_to_slot smallint,
  shot_duration_ms integer,
  undoes_event_id uuid references public.scoring_events (id),
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  constraint scoring_events_order unique (match_id, event_index),
  constraint scoring_events_points check (points_awarded >= 0),
  constraint scoring_events_duration check (shot_duration_ms is null or shot_duration_ms >= 0),
  constraint scoring_events_player check (
    user_id is null or guest_player_id is null
  )
);

create index matches_created_by_started_idx on public.matches (created_by, started_at desc);
create index match_participants_user_idx on public.match_participants (user_id);
create index scoring_events_match_idx on public.scoring_events (match_id, event_index);

create or replace function public.is_match_member(target_match uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.matches
    where id = target_match and created_by = auth.uid()
  ) or exists (
    select 1 from public.match_participants
    where match_id = target_match and user_id = auth.uid()
  );
$$;

create or replace function public.is_match_scorer(target_match uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.matches
    where id = target_match and created_by = auth.uid()
  );
$$;

revoke all on function public.is_match_member(uuid) from public;
revoke all on function public.is_match_scorer(uuid) from public;
grant execute on function public.is_match_member(uuid) to authenticated;
grant execute on function public.is_match_scorer(uuid) to authenticated;

alter table public.profiles enable row level security;
alter table public.guest_players enable row level security;
alter table public.matches enable row level security;
alter table public.match_participants enable row level security;
alter table public.frames enable row level security;
alter table public.frame_results enable row level security;
alter table public.scoring_events enable row level security;

create policy profiles_read on public.profiles
  for select to authenticated using (true);
create policy profiles_insert on public.profiles
  for insert to authenticated with check (id = auth.uid());
create policy profiles_update on public.profiles
  for update to authenticated using (id = auth.uid()) with check (id = auth.uid());

create policy guests_insert on public.guest_players
  for insert to authenticated with check (created_by = auth.uid());
create policy guests_read on public.guest_players
  for select to authenticated using (
    created_by = auth.uid()
    or exists (
      select 1 from public.match_participants participant
      where participant.guest_player_id = guest_players.id
        and public.is_match_member(participant.match_id)
    )
  );
create policy guests_delete on public.guest_players
  for delete to authenticated using (created_by = auth.uid());

create policy matches_read on public.matches
  for select to authenticated using (public.is_match_member(id));
create policy matches_insert on public.matches
  for insert to authenticated with check (created_by = auth.uid());
create policy matches_update on public.matches
  for update to authenticated
  using (public.is_match_scorer(id))
  with check (created_by = auth.uid());
create policy matches_delete on public.matches
  for delete to authenticated using (created_by = auth.uid() and status = 'live');

create policy participants_read on public.match_participants
  for select to authenticated using (public.is_match_member(match_id));
create policy participants_insert on public.match_participants
  for insert to authenticated with check (public.is_match_scorer(match_id));

create policy frames_read on public.frames
  for select to authenticated using (public.is_match_member(match_id));
create policy frames_insert on public.frames
  for insert to authenticated with check (public.is_match_scorer(match_id));
create policy frames_update on public.frames
  for update to authenticated using (public.is_match_scorer(match_id));
create policy frames_delete on public.frames
  for delete to authenticated using (public.is_match_scorer(match_id));

create policy frame_results_read on public.frame_results
  for select to authenticated using (public.is_match_member(match_id));
create policy frame_results_insert on public.frame_results
  for insert to authenticated with check (public.is_match_scorer(match_id));
create policy frame_results_update on public.frame_results
  for update to authenticated using (public.is_match_scorer(match_id));
create policy frame_results_delete on public.frame_results
  for delete to authenticated using (public.is_match_scorer(match_id));

create policy events_read on public.scoring_events
  for select to authenticated using (public.is_match_member(match_id));
create policy events_insert on public.scoring_events
  for insert to authenticated with check (
    public.is_match_scorer(match_id)
    and (user_id is null or guest_player_id is null)
  );

revoke all on public.profiles from anon;
revoke all on public.guest_players from anon;
revoke all on public.matches from anon;
revoke all on public.match_participants from anon;
revoke all on public.frames from anon;
revoke all on public.frame_results from anon;
revoke all on public.scoring_events from anon;

grant select, insert, update on public.profiles to authenticated;
grant select, insert, delete on public.guest_players to authenticated;
grant select, insert, update, delete on public.matches to authenticated;
grant select, insert on public.match_participants to authenticated;
grant select, insert, update, delete on public.frames to authenticated;
grant select, insert, update, delete on public.frame_results to authenticated;
grant select, insert on public.scoring_events to authenticated;
