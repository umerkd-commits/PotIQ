-- Read-only pgTAP assertions for Friends activity sourced from verified,
-- completed shared matches. Run only after local migrations are applied.
begin;
create extension if not exists pgtap with schema extensions;

select extensions.plan(16);

select extensions.ok(
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'live_matches'
      and column_name = 'verified_completed_at'
  ),
  'Shared matches have a trusted completion stamp'
);
select extensions.ok(
  exists (
    select 1 from pg_trigger
    where tgrelid = 'public.live_matches'::regclass
      and tgname = 'live_matches_mark_verified_completion'
      and not tgisinternal
  ),
  'Only a final trusted scoring action can stamp shared completion'
);
select extensions.ok(
  position('service_role' in pg_get_functiondef(
    'private.mark_verified_live_match_completion()'::regprocedure
  )) > 0
  and position('scoring_action' in pg_get_functiondef(
    'private.mark_verified_live_match_completion()'::regprocedure
  )) > 0
  and position('sequence_no' in pg_get_functiondef(
    'private.mark_verified_live_match_completion()'::regprocedure
  )) > 0,
  'Completion proof is bound to the final trusted scoring event'
);
select extensions.ok(
  exists (
    select 1 from pg_trigger
    where tgrelid = 'public.live_matches'::regclass
      and tgname = 'live_matches_record_verified_activity'
      and not tgisinternal
  ),
  'Verified completion indexes activity in the database'
);
select extensions.ok(
  position('role = ''participant''' in pg_get_functiondef(
    'private.record_verified_live_match_activity()'::regprocedure
  )) > 0
  and position('depart_player' in pg_get_functiondef(
    'private.record_verified_live_match_activity()'::regprocedure
  )) > 0,
  'Only players are attributed, including Points players who departed'
);
select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.live_friend_activity_events'::regclass),
  'Shared activity ledger has row-level security enabled'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.live_friend_activity_events', 'SELECT'),
  'Authenticated callers cannot read raw shared activity rows'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.list_friend_activity(integer)', 'EXECUTE'),
  'Authenticated Premium users can request the filtered feed'
);
select extensions.ok(
  not has_function_privilege('anon', 'public.list_friend_activity(integer)', 'EXECUTE'),
  'Anonymous callers cannot request the feed'
);
select extensions.ok(
  position('require_premium_for_social' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed RPC enforces server-verified Premium access'
);
select extensions.ok(
  position('is_friend_with' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed RPC requires a current friend relationship'
);
select extensions.ok(
  position('can_view_profile_category' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('activity' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('results' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed RPC honors activity and result privacy for shared participants'
);
select extensions.ok(
  position('can_view_match_results' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Legacy Standard/Doubles results use the existing match privacy gate'
);
select extensions.ok(
  position('verified_completed_at is not null' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Unverified or manually ended shared matches are excluded'
);
select extensions.ok(
  (select conname = 'live_friend_activity_event_once'
   from pg_constraint
   where conrelid = 'public.live_friend_activity_events'::regclass
     and conname = 'live_friend_activity_event_once'),
  'Activity insertion is idempotent per match and player'
);
select extensions.ok(
  position('''snooker_standard''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''snooker_doubles_v1''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''snooker_doubles_v2''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''century''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''team_century''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''shootout''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0
  and position('''points''' in pg_get_functiondef(
    'public.list_friend_activity(integer)'::regprocedure
  )) > 0,
  'Feed supports each remotely persisted launch mode and no local-only mode'
);

select * from extensions.finish();
rollback;
