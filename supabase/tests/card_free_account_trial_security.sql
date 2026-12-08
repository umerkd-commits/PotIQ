-- Rollback-only policy and claim tests for the complimentary server trial.
-- Requires the additive account-trial and subscription-rewards migrations.
begin;
create extension if not exists pgtap with schema extensions;
select extensions.plan(18);

select extensions.ok(
  (select relrowsecurity from pg_class
   where oid = 'public.account_premium_trial_ledger'::regclass),
  'account trial ledger has RLS enabled'
);
select extensions.ok(
  not has_table_privilege('authenticated', 'public.account_premium_trial_ledger', 'SELECT')
  and not has_table_privilege('authenticated', 'public.account_premium_trial_ledger', 'INSERT')
  and not has_table_privilege('authenticated', 'public.account_premium_trial_ledger', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.account_premium_trial_ledger', 'DELETE'),
  'clients cannot read or write raw account trial rows'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.claim_account_premium_trial()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.claim_account_premium_trial()', 'EXECUTE')
  and not has_function_privilege('service_role', 'public.claim_account_premium_trial()', 'EXECUTE'),
  'only authenticated players can explicitly claim their own account trial'
);
select extensions.ok(
  to_regprocedure('public.claim_account_premium_trial()') is not null
  and to_regprocedure('public.claim_account_premium_trial(integer)') is null
  and to_regprocedure('public.claim_account_premium_trial(text)') is null,
  'the claim RPC accepts no client-controlled duration or referral code'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.my_premium_entitlement()', 'EXECUTE'),
  'authenticated players can read their own sanitized account entitlement'
);
select extensions.ok(
  has_function_privilege('service_role', 'public.referral_trial_eligibility(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.referral_trial_eligibility(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.referral_trial_eligibility(uuid)', 'EXECUTE'),
  'referral trial eligibility is not directly callable by clients'
);

insert into auth.users (
  id, aud, role, email, email_confirmed_at, created_at, updated_at,
  raw_user_meta_data
) values
  ('71000000-0000-4000-8000-000000000001', 'authenticated', 'authenticated', 'account-trial@potiq.invalid', now(), now(), now(), '{"display_name":"Account Trial","username":"account_trial"}'),
  ('71000000-0000-4000-8000-000000000002', 'authenticated', 'authenticated', 'referrer@potiq.invalid', now(), now(), now(), '{"display_name":"Referrer","username":"trial_referrer"}'),
  ('71000000-0000-4000-8000-000000000003', 'authenticated', 'authenticated', 'referred-trial@potiq.invalid', now(), now(), now(), '{"display_name":"Referred Trial","username":"referred_trial"}'),
  ('71000000-0000-4000-8000-000000000004', 'authenticated', 'authenticated', 'native-trial@potiq.invalid', now(), now(), now(), '{"display_name":"Native Trial","username":"native_trial"}');

insert into public.referral_codes(user_id, code, active)
values ('71000000-0000-4000-8000-000000000002', 'ABCDEF123456', true);
insert into public.referral_attributions(
  referred_user_id, referrer_user_id, referral_code, status
) values (
  '71000000-0000-4000-8000-000000000003',
  '71000000-0000-4000-8000-000000000002',
  'ABCDEF123456',
  'registered'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select extensions.is(
  public.claim_account_premium_trial()->>'trial_days', '14',
  'ordinary eligible account claims the server-selected 14-day trial'
);
reset role;
-- The production client reads the entitlement in a new transaction after the
-- claim RPC commits. Backdate within this rollback-only test to model that
-- cross-request boundary while preserving the exact server-selected duration.
update public.account_premium_trial_ledger
set started_at = transaction_timestamp() - interval '1 second',
    expires_at = transaction_timestamp() - interval '1 second'
      + make_interval(days => trial_days)
where user_id = '71000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"71000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select extensions.ok(
  public.has_active_premium_access()
  and public.my_premium_entitlement()->>'plan' = 'complimentary_account_trial',
  'the claim grants cross-device Premium only through trusted entitlement reads'
);
select extensions.is(
  (public.my_premium_entitlement()->>'expires_at')::timestamptz
    - (public.my_premium_entitlement()->>'trial_started_at')::timestamptz,
  interval '14 days',
  'ordinary trial expiry is calculated from the server timestamp'
);
select extensions.is(
  public.claim_account_premium_trial()->>'status', 'already_claimed',
  'the same account cannot claim a second time'
);
select extensions.is(
  (public.claim_account_premium_trial()->>'trial_days')::integer, 14,
  'repeat claims preserve the original duration instead of extending it'
);

reset role;
select extensions.is(
  (select count(*)::integer from public.account_premium_trial_ledger
   where user_id = '71000000-0000-4000-8000-000000000001'),
  1,
  'only one trial ledger row exists for the account'
);
select extensions.ok(
  exists (select 1 from pg_constraint
          where conrelid = 'public.premium_subscription_entitlements'::regclass
            and conname = 'premium_native_intro_trials_disabled'),
  'store subscription table prevents native introductory trial entitlements'
);
select extensions.throws_ok(
  $$select public.apply_revenuecat_premium_event(
    '{"event_id":"native-trial-test","user_id":"71000000-0000-4000-8000-000000000001","event_type":"INITIAL_PURCHASE","event_timestamp_ms":1,"state":"trialing"}'::jsonb
  )$$,
  '22023',
  'Store introductory trials are disabled; use the PotIQ account trial.',
  'trusted billing RPC rejects native introductory entitlements'
);

set local role authenticated;
select set_config('request.jwt.claim.sub', '71000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"71000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select extensions.is(
  (public.claim_account_premium_trial()->>'trial_days')::integer, 21,
  'a valid persisted server referral selects the 21-day trial'
);
select extensions.is(
  (public.my_premium_entitlement()->>'expires_at')::timestamptz
    - (public.my_premium_entitlement()->>'trial_started_at')::timestamptz,
  interval '21 days',
  'referred trial expiry is calculated from the server timestamp'
);
select extensions.is(
  public.claim_account_premium_trial()->>'status', 'already_claimed',
  'referred account cannot reclaim or extend the 21-day trial'
);
select extensions.is(
  (public.claim_account_premium_trial()->>'trial_days')::integer, 21,
  'repeat referred claims preserve the server-selected duration'
);

select * from extensions.finish();
rollback;
