-- Read-only pgTAP contract checks for Friends search. Run against the
-- isolated local database only after all migrations, including
-- 20261207101100_friends_display_name_search.sql, have been reviewed/applied.
begin;
create extension if not exists pgtap with schema extensions;

select extensions.plan(8);

select extensions.ok(
  position('require_premium_for_social' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Player discovery requires verified Premium access'
);
select extensions.ok(
  position('can_view_profile_category' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Search enforces profile discoverability settings'
);
select extensions.ok(
  position('player_blocks' in pg_get_functiondef(
    'public.can_view_profile_category(uuid,text)'::regprocedure
  )) > 0,
  'Search privacy helper excludes blocked users in either direction'
);
select extensions.ok(
  position('p.display_name' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Player discovery matches display names'
);
select extensions.ok(
  position('p.username' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Player discovery continues to match usernames'
);
select extensions.ok(
  position('p.potiq_id' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Player discovery continues to match permanent PotIQ IDs'
);
select extensions.ok(
  position('player_search_events' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0
  and position('recent_searches >= 30' in pg_get_functiondef(
    'public.search_players(text)'::regprocedure
  )) > 0,
  'Per-account search throttling remains in place'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.search_players(text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.search_players(text)', 'EXECUTE'),
  'Only authenticated accounts can invoke player discovery'
);

select * from extensions.finish();
rollback;
