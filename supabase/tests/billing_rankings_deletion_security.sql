-- Read-only security assertions for the billing, rankings, and deletion
-- migrations. Run against an isolated local Supabase database.
create extension if not exists pgtap with schema extensions;

select extensions.plan(17);

select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.premium_subscription_entitlements'::regclass),
  'Premium entitlement ledger has row-level security enabled'
);
select extensions.ok(
  not has_table_privilege(
    'authenticated', 'public.premium_subscription_entitlements', 'SELECT'
  ) and not has_table_privilege(
    'anon', 'public.premium_subscription_entitlements', 'SELECT'
  ),
  'Client roles cannot read the raw Premium entitlement ledger'
);
select extensions.ok(
  has_function_privilege(
    'service_role', 'public.apply_revenuecat_premium_event(jsonb)', 'EXECUTE'
  ) and not has_function_privilege(
    'authenticated', 'public.apply_revenuecat_premium_event(jsonb)', 'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.apply_revenuecat_premium_event(jsonb)', 'EXECUTE'
  ),
  'Only the trusted billing function can write RevenueCat events'
);
select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.premium_revenuecat_events'::regclass)
  and not has_table_privilege(
    'authenticated', 'public.premium_revenuecat_events', 'SELECT'
  ),
  'RevenueCat webhook ledger is not client-readable'
);
select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.potiq_elo_policy'::regclass)
  and not has_table_privilege('authenticated', 'public.potiq_elo_policy', 'SELECT'),
  'Rating policy is server-only'
);
select extensions.ok(
  not exists (select 1 from public.potiq_elo_policy),
  'Unapproved initial rating and K-factor are not seeded'
);
select extensions.ok(
  exists (
    select 1 from information_schema.columns
    where table_schema = 'public' and table_name = 'potiq_elo_policy'
      and column_name = 'provisional_k_factor'
  ),
  'Provisional and established K-factors have separate configurable policy fields'
);
select extensions.ok(
  has_function_privilege(
    'authenticated', 'public.visible_live_ranking_matches(uuid[])', 'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.visible_live_ranking_matches(uuid[])', 'EXECUTE'
  ),
  'Authenticated ranking reads are available only through the privacy RPC'
);
select extensions.ok(
  has_function_privilege(
    'service_role', 'public.preflight_account_deletion(uuid)', 'EXECUTE'
  ) and not has_function_privilege(
    'authenticated', 'public.preflight_account_deletion(uuid)', 'EXECUTE'
  ),
  'Only the trusted processor can inspect deletion blockers'
);
select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.record_account_deletion_policy_hold(uuid,text,text,jsonb)',
    'EXECUTE'
  ) and not has_function_privilege(
    'authenticated',
    'public.record_account_deletion_policy_hold(uuid,text,text,jsonb)',
    'EXECUTE'
  ),
  'Only the trusted processor can apply a deletion policy hold'
);
select extensions.ok(
  has_function_privilege(
    'service_role', 'public.complete_account_deletion(uuid,text)', 'EXECUTE'
  ) and not has_function_privilege(
    'authenticated', 'public.complete_account_deletion(uuid,text)', 'EXECUTE'
  ),
  'Only the trusted processor can complete account deletion'
);
select extensions.ok(
  has_function_privilege(
    'authenticated', 'public.request_account_deletion(text)', 'EXECUTE'
  ) and not has_function_privilege(
    'anon', 'public.request_account_deletion(text)', 'EXECUTE'
  ),
  'Deletion requests are available only to authenticated callers'
);
select extensions.ok(
  position('policy_hold' in pg_get_constraintdef(
    (select oid from pg_constraint
     where conrelid = 'public.account_deletion_requests'::regclass
       and conname = 'account_deletion_requests_status_check')
  )) > 0,
  'Deletion requests preserve their policy-hold state'
);
select extensions.ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.matches'::regclass
      and conname = 'matches_created_by_fkey'
      and confdeltype = 'r'
  ),
  'Standard match creators cannot be cascade-deleted while history remains'
);
select extensions.ok(
  exists (
    select 1 from pg_constraint
    where conrelid = 'public.scoring_events'::regclass
      and conname = 'scoring_events_user_id_fkey'
      and confdeltype = 'r'
      and not convalidated
  ),
  'New scoring-event references are protected without rejecting legacy rows'
);

select extensions.ok(
  position('premium_subscription_entitlements where user_id = v_user_id' in
    pg_get_functiondef('public.preflight_account_deletion(uuid)'::regprocedure)
  ) > 0,
  'Deletion preflight holds retained subscription history, including expired rows'
);
select extensions.ok(
  position('personal_match_archives where owner_id = v_user_id' in
    pg_get_functiondef('public.preflight_account_deletion(uuid)'::regprocedure)
  ) > 0,
  'Deletion preflight holds private match archives until retention policy approval'
);

select * from extensions.finish();
rollback;
