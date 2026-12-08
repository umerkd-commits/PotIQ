-- Read-only pgTAP invariants for the isolated local backend.
-- The rollback-only integration flow lives in ../local-tests/local_backend_smoke.psql.
create extension if not exists pgtap with schema extensions;

select extensions.plan(37);

select extensions.is(public.live_match_capacity('snooker_standard'), 2,
  'Standard Snooker capacity is two players');
select extensions.is(public.live_match_capacity('snooker_doubles_v1'), 4,
  'Doubles capacity is four players');
select extensions.is(public.live_match_capacity('points'), 12,
  'Points capacity is twelve players');
select extensions.ok(public.live_match_roster_is_valid('team_century', 4),
  'Team Century accepts four players');
select extensions.ok(not public.live_match_roster_is_valid('team_century', 3),
  'Team Century rejects an uneven three-player roster');
select extensions.is(
  (select count(*)::integer from pg_publication_tables
   where pubname = 'supabase_realtime' and schemaname = 'public'
     and tablename in ('live_matches', 'live_match_participants', 'live_match_events')),
  3,
  'All live-match tables are published for realtime updates'
);
select extensions.ok(
  (select relrowsecurity from pg_class where oid = 'public.live_matches'::regclass),
  'Live match rows are protected by RLS'
);
select extensions.ok(
  (select relrowsecurity from pg_class where oid = 'public.live_match_events'::regclass),
  'Live event rows are protected by RLS'
);
select extensions.ok(
  not has_function_privilege(
    'authenticated',
    'public.append_live_match_event(uuid,bigint,uuid,text,jsonb,uuid)',
    'EXECUTE'
  ),
  'Untrusted clients cannot append live scoring events'
);
select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.start_live_match_trusted(uuid,uuid,jsonb,uuid,text)',
    'EXECUTE'
  ),
  'Only the trusted server boundary can initialize canonical game state'
);
select extensions.ok(
  not has_function_privilege('authenticated', 'public.start_live_match(uuid)', 'EXECUTE'),
  'Authenticated clients cannot bypass server-owned match initialization'
);
select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.append_trusted_live_match_event(uuid,bigint,uuid,uuid,jsonb,jsonb,uuid,boolean)',
    'EXECUTE'
  ),
  'Trusted server role can append validated scoring events transactionally'
);
select extensions.ok(
  not has_function_privilege(
    'authenticated',
    'public.append_trusted_live_match_event(uuid,bigint,uuid,uuid,jsonb,jsonb,uuid,boolean)',
    'EXECUTE'
  ),
  'Authenticated clients cannot call the trusted event append boundary'
);
select extensions.ok(
  exists (
    select 1 from pg_trigger
    where tgrelid = 'auth.users'::regclass
      and tgname = 'potiq_profile_on_auth_user_created'
      and not tgisinternal
  ),
  'New authenticated accounts receive a public player profile'
);
select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.approve_live_points_player_join(uuid,uuid,uuid,text,bigint,uuid,jsonb,jsonb)',
    'EXECUTE'
  ),
  'Only the trusted server can atomically approve and record a boundary Points join'
);
select extensions.ok(
  not has_function_privilege(
    'authenticated',
    'public.approve_live_points_player_join(uuid,uuid,uuid,text,bigint,uuid,jsonb,jsonb)',
    'EXECUTE'
  ),
  'Authenticated clients cannot bypass Points boundary join validation'
);
select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.depart_live_points_player(uuid,uuid,uuid,bigint,uuid,jsonb,jsonb)',
    'EXECUTE'
  ),
  'Only the trusted server can atomically settle and record a Points departure'
);
select extensions.ok(
  not has_function_privilege(
    'authenticated',
    'public.depart_live_points_player(uuid,uuid,uuid,bigint,uuid,jsonb,jsonb)',
    'EXECUTE'
  ),
  'Authenticated clients cannot bypass Points departure settlement'
);
select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.premium_subscription_entitlements'::regclass),
  'Premium entitlement ledger is protected by RLS'
);
select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.premium_trial_claims'::regclass),
  'Premium trial claims are protected by RLS'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.premium_subscription_entitlements', 'SELECT'),
  'Clients cannot read raw store transaction metadata'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.premium_subscription_entitlements', 'INSERT'),
  'Clients cannot create Premium entitlements'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.premium_trial_claims', 'SELECT'),
  'Clients cannot inspect trial abuse-prevention claims'
);
select extensions.ok(
  has_table_privilege('service_role', 'public.premium_subscription_entitlements', 'INSERT'),
  'Only the trusted store verifier can write Premium entitlements'
);
select extensions.ok(
  not has_function_privilege('authenticated', 'private.premium_user_is_active(uuid)', 'EXECUTE'),
  'Clients cannot ask whether arbitrary accounts have Premium'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.my_premium_entitlement()', 'EXECUTE'),
  'Authenticated users can read their own sanitized entitlement status'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.has_active_premium_access()', 'EXECUTE'),
  'Authenticated users can check only their own active Premium access'
);
select extensions.ok(
  not has_function_privilege('authenticated', 'public.require_premium_for_social()', 'EXECUTE'),
  'Clients cannot call the internal social entitlement guard'
);
select extensions.ok(
  (select position('has_active_premium_access' in qual) > 0
   from pg_policies where schemaname = 'public' and tablename = 'live_matches'
     and policyname = 'live_matches_read'),
  'Live match history visibility requires active Premium'
);
select extensions.ok(
  (select position('has_active_premium_access' in qual) > 0
   from pg_policies where schemaname = 'public' and tablename = 'friend_relationships'
     and policyname = 'friend_relationships_participant_read'),
  'Friend relationship reads require active Premium'
);

select set_config('request.jwt.claim.sub', '90000000-0000-4000-8000-000000000001', false);
select set_config('request.jwt.claims', '{"sub":"90000000-0000-4000-8000-000000000001","role":"authenticated"}', false);
select extensions.ok(
  not public.has_active_premium_access(),
  'An account without a verified entitlement is Free by default'
);
select extensions.is(
  public.my_premium_entitlement()->>'state', 'none',
  'No entitlement is the sanitized Free status'
);
select extensions.ok(
  not (public.my_premium_entitlement() ? 'store_transaction_id'),
  'The client status response does not expose store transaction identifiers'
);
select extensions.throws_ok(
  $$select * from public.search_players('potiq')$$,
  '42501',
  'Active, verified PotIQ Premium is required for Friends and player discovery.',
  'Free accounts cannot search players through the backend RPC'
);
select extensions.throws_ok(
  $$select public.send_friend_request('90000000-0000-4000-8000-000000000002'::uuid)$$,
  '42501',
  'Active, verified PotIQ Premium is required for Friends and player discovery.',
  'Free accounts cannot send friend requests through the backend RPC'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.update_my_visibility(text,text,text,text,text)', 'EXECUTE'),
  'Free accounts retain their own privacy controls'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.block_player(uuid)', 'EXECUTE')
    and has_function_privilege('authenticated', 'public.unblock_player(uuid)', 'EXECUTE')
    and has_function_privilege('authenticated', 'public.list_blocked_players()', 'EXECUTE'),
  'Free accounts retain safety block and unblock controls'
);

select * from extensions.finish();
