-- Keep provisional and established Elo parameters independently configurable.
-- No values are seeded and ratings remain unpublished until product approval.

alter table public.potiq_elo_policy
  add column provisional_k_factor numeric(12, 6)
    check (provisional_k_factor > 0);

comment on column public.potiq_elo_policy.initial_rating is
  'Service-configured starting rating; requires explicit product approval.';
comment on column public.potiq_elo_policy.provisional_k_factor is
  'Service-configured K-factor for a player before the category threshold; intentionally unseeded pending product approval.';
comment on column public.potiq_elo_policy.k_factor is
  'Service-configured established K-factor; intentionally unseeded pending product approval.';
comment on column public.potiq_elo_policy.established_match_threshold is
  'The fixed number of eligible results after which a player becomes established.';
