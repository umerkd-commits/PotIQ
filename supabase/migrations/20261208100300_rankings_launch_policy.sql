-- Owner-approved PotIQ launch rating policy (2026-12-08).
-- Keep public ratings disabled until hosted integration/security verification.
alter table public.potiq_elo_policy
  drop constraint if exists potiq_elo_policy_established_match_threshold_check;

alter table public.potiq_elo_policy
  alter column established_match_threshold set default 10,
  add column if not exists minimum_public_matches integer not null default 5
    check (minimum_public_matches > 0);

alter table public.potiq_elo_policy
  add constraint potiq_elo_policy_established_match_threshold_check
    check (established_match_threshold > 0);

insert into public.potiq_elo_policy (
  id,
  active,
  ratings_enabled,
  initial_rating,
  k_factor,
  provisional_k_factor,
  established_match_threshold,
  minimum_public_matches,
  updated_at
)
values (true, true, false, 1200, 24, 32, 10, 5, now())
on conflict (id) do update set
  active = true,
  ratings_enabled = false,
  initial_rating = 1200,
  k_factor = 24,
  provisional_k_factor = 32,
  established_match_threshold = 10,
  minimum_public_matches = 5,
  updated_at = now();

comment on table public.potiq_elo_policy is
  'Owner-approved Elo defaults: 1200 starting rating, provisional K=32 for 10 category matches, established K=24, five eligible category matches for public ranking. Ratings stay disabled until verification is approved.';
comment on column public.potiq_elo_policy.minimum_public_matches is
  'Minimum verified eligible matches in this category before a player appears on its public leaderboard.';
