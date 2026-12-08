-- Privacy-aware Premium rankings over canonical shared-match results.
-- Elo constants deliberately have no seeded values: PotIQ has not approved
-- an initial rating or K-factor. The confirmed provisional threshold is 20.

create table public.potiq_elo_policy (
  id boolean primary key default true check (id),
  active boolean not null default false,
  -- Keep ratings private until the deployed edge/RLS path has passed real
  -- integration and security verification.
  ratings_enabled boolean not null default false,
  initial_rating numeric(12, 4) not null check (initial_rating >= 0),
  k_factor numeric(12, 6) not null check (k_factor > 0),
  established_match_threshold integer not null default 20
    check (established_match_threshold = 20),
  updated_at timestamptz not null default now()
);

create unique index potiq_elo_policy_one_active
  on public.potiq_elo_policy(active) where active;

alter table public.potiq_elo_policy enable row level security;
revoke all on public.potiq_elo_policy from public, anon, authenticated;
grant select, insert, update, delete on public.potiq_elo_policy to service_role;

create or replace function public.assert_rankings_access()
returns void
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
begin
  perform public.require_premium_for_social();
end;
$$;
revoke all on function public.assert_rankings_access() from public, anon;
grant execute on function public.assert_rankings_access() to authenticated;

-- A result can influence an authenticated caller's displayed ranking only if
-- that caller may see every registered player's match results. This respects
-- each participant's results visibility and bilateral block state.
create or replace function public.visible_live_ranking_matches(
  p_match_ids uuid[]
)
returns setof uuid
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
begin
  perform public.require_premium_for_social();
  return query
  select m.id
  from public.live_matches m
  where m.id = any(coalesce(p_match_ids, array[]::uuid[]))
    and m.status = 'completed'
    and m.game_mode in (
      'snooker_standard', 'snooker_doubles_v1', 'snooker_doubles_v2',
      'century', 'team_century', 'shootout'
    )
    and (
      select count(*)
      from public.live_match_participants participant
      where participant.match_id = m.id
        and participant.approval_status = 'approved'
        and participant.role <> 'viewer'
        and participant.user_id is not null
    ) >= 2
    and not exists (
      select 1
      from public.live_match_participants participant
      where participant.match_id = m.id
        and participant.approval_status = 'approved'
        and participant.role <> 'viewer'
        and participant.user_id is not null
        and not public.can_view_profile_category(participant.user_id, 'results')
    );
end;
$$;
revoke all on function public.visible_live_ranking_matches(uuid[])
  from public, anon;
grant execute on function public.visible_live_ranking_matches(uuid[])
  to authenticated;

-- Only aggregate ranking visibility is used here. Hidden profile names are
-- replaced; UUIDs are consumed only inside the trusted Edge Function.
create or replace function public.visible_ranking_profiles(
  p_player_ids uuid[]
)
returns table (user_id uuid, display_name text)
language plpgsql
stable
security definer
set search_path = public, private, pg_temp
as $$
begin
  perform public.require_premium_for_social();
  return query
  select
    profile.id,
    case
      when public.can_view_profile_category(profile.id, 'profile')
        then coalesce(nullif(btrim(profile.display_name), ''), 'PotIQ Player')
      else 'Private player'
    end
  from public.profiles profile
  where profile.id = any(coalesce(p_player_ids, array[]::uuid[]))
    and public.can_view_profile_category(profile.id, 'rankings');
end;
$$;
revoke all on function public.visible_ranking_profiles(uuid[])
  from public, anon;
grant execute on function public.visible_ranking_profiles(uuid[])
  to authenticated;

comment on table public.potiq_elo_policy is
  'Service-only rating constants. Intentionally empty until the product owner approves the initial rating and K-factor; established eligibility is fixed at 20 completed eligible matches.';
comment on function public.visible_live_ranking_matches(uuid[]) is
  'Premium-only canonical ranking inputs filtered by every registered participant’s results visibility and bilateral blocks.';
comment on function public.visible_ranking_profiles(uuid[]) is
  'Premium-only ranking rows filtered by each profile’s rankings visibility; profile-hidden names are anonymized.';
