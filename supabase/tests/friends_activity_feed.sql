-- Read-only pgTAP assertions for the privacy-filtered activity feed.
-- Run only against the isolated local database after its migrations are applied.
create extension if not exists pgtap with schema extensions;

select extensions.plan(9);

select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.friend_activity_events'::regclass),
  'Activity ledger has row-level security enabled'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.friend_activity_events', 'SELECT'),
  'Authenticated clients cannot query the raw activity ledger'
);
select extensions.ok(
  not has_table_privilege('anon', 'public.friend_activity_events', 'SELECT'),
  'Anonymous clients cannot query the raw activity ledger'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.list_friend_activity(integer)', 'EXECUTE'),
  'Authenticated callers can request their filtered activity feed'
);
select extensions.ok(
  not has_function_privilege('anon', 'public.list_friend_activity(integer)', 'EXECUTE'),
  'Anonymous callers cannot request activity'
);
select extensions.ok(
  exists (
    select 1 from pg_trigger
    where tgrelid = 'public.matches'::regclass
      and tgname = 'matches_record_friend_completion'
      and not tgisinternal
  ),
  'Match completion records activity through a database trigger'
);
select extensions.ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.friend_activity_events'::regclass
      and conname = 'friend_activity_event_once'
  ),
  'Completion activity is idempotent per match and player'
);
select extensions.ok(
  position('require_premium_for_social' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('can_view_profile_category' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed function checks Premium and activity/profile visibility'
);
select extensions.ok(
  position('can_view_match_results' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('is_friend_with' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed function checks friendship and match-result privacy'
);

select * from extensions.finish();
rollback;
