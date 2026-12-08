begin;
select extensions.plan(6);

select extensions.ok(
  has_function_privilege(
    'authenticated', 'public.live_match_requires_premium(uuid)', 'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.live_match_requires_premium(uuid)', 'EXECUTE'
  ),
  'Only authenticated database sessions can evaluate the live-mode access helper'
);
select extensions.ok(
  position('snooker_standard' in pg_get_functiondef(
    'private.require_active_premium_for_live_write()'::regprocedure
  )) > 0 and
  position('snooker_doubles_v1' in pg_get_functiondef(
    'private.require_active_premium_for_live_write()'::regprocedure
  )) > 0 and
  position('premium_user_is_active' in pg_get_functiondef(
    'private.require_active_premium_for_live_write()'::regprocedure
  )) > 0,
  'Free modes are narrowly exempted while Premium checks remain for other modes'
);
select extensions.ok(
  position('live_match_requires_premium' in (
    select qual from pg_policies where schemaname = 'public'
      and tablename = 'live_matches' and policyname = 'live_matches_read'
  )) > 0 and position('has_active_premium_access' in (
    select qual from pg_policies where schemaname = 'public'
      and tablename = 'live_matches' and policyname = 'live_matches_read'
  )) > 0,
  'Live match read access is mode-scoped and retains Premium checks'
);
select extensions.ok(
  position('live_match_requires_premium' in (
    select qual from pg_policies where schemaname = 'public'
      and tablename = 'live_match_participants' and policyname = 'live_participants_read'
  )) > 0 and position('live_match_requires_premium' in (
    select qual from pg_policies where schemaname = 'public'
      and tablename = 'live_match_events' and policyname = 'live_events_read'
  )) > 0,
  'Roster and event reads use the same mode-specific Premium boundary'
);
select extensions.ok(
  has_function_privilege(
    'authenticated', 'public.has_active_premium_access()', 'EXECUTE'
  ),
  'The account-scoped Premium verifier remains available to policies'
);
select extensions.ok(
  position('best_of <= 32767' in pg_get_constraintdef(
    (select oid from pg_constraint where conname = 'matches_best_of'
      and conrelid = 'public.matches'::regclass)
  )) > 0,
  'Match-length constraint retains the smallint maximum for Standard Snooker'
);

select * from extensions.finish();
rollback;
