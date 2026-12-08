-- Read-only security and default-configuration assertions. Run only after the
-- additive rewards migration is reviewed and applied to an isolated local DB.
create extension if not exists pgtap with schema extensions;

begin;
select extensions.plan(22);

select extensions.ok(
  (select relrowsecurity from pg_class where oid = 'public.subscription_credit_ledger'::regclass)
  and not has_table_privilege('authenticated', 'public.subscription_credit_ledger', 'INSERT')
  and not has_table_privilege('authenticated', 'public.subscription_credit_ledger', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.subscription_credit_ledger', 'DELETE'),
  'Credit ledger is RLS protected and clients cannot write it'
);
select extensions.ok(
  has_table_privilege('authenticated', 'public.subscription_credit_ledger', 'SELECT'),
  'Authenticated clients can read only through owner RLS'
);
select extensions.ok(
  (select relrowsecurity from pg_class where oid = 'public.subscription_reward_claims'::regclass)
  and not has_table_privilege('authenticated', 'public.subscription_reward_claims', 'INSERT')
  and not has_table_privilege('authenticated', 'public.subscription_reward_claims', 'UPDATE'),
  'Reward claims are server-owned'
);
select extensions.ok(
  (select relrowsecurity from pg_class where oid = 'public.referral_attributions'::regclass)
  and not has_table_privilege('authenticated', 'public.referral_attributions', 'INSERT')
  and not has_table_privilege('authenticated', 'public.referral_attributions', 'UPDATE'),
  'Referral attribution can be created only through its validated RPC'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.ensure_my_referral_code()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.ensure_my_referral_code()', 'EXECUTE'),
  'Referral-code issuance requires authentication'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.attribute_referral_code(text)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.attribute_referral_code(text)', 'EXECUTE'),
  'Referral attribution requires authentication'
);
select extensions.ok(
  has_function_privilege('service_role', 'public.referral_trial_eligibility(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.referral_trial_eligibility(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'public.referral_trial_eligibility(uuid)', 'EXECUTE'),
  'Referral-trial eligibility is available only to the trusted trial processor'
);
select extensions.ok(
  has_function_privilege('service_role', 'public.process_subscription_rewards()', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.process_subscription_rewards()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.process_subscription_rewards()', 'EXECUTE'),
  'Only service role can issue or reverse rewards'
);
select extensions.ok(
  has_function_privilege('service_role', 'public.set_subscription_reward_market(uuid,text,text)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'public.set_subscription_reward_market(uuid,text,text)', 'EXECUTE'),
  'Only trusted server workflows can assign a reward market'
);
select extensions.ok(
  has_function_privilege('authenticated', 'public.my_subscription_rewards()', 'EXECUTE')
  and not has_function_privilege('anon', 'public.my_subscription_rewards()', 'EXECUTE'),
  'Wallet reads require authentication'
);
select extensions.ok(
  has_function_privilege('authenticated',
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)', 'EXECUTE')
    and not has_function_privilege('anon',
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)', 'EXECUTE')
    and not has_function_privilege('service_role',
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)', 'EXECUTE'),
  'Paginated credit-history reads are restricted to authenticated accounts'
);
select extensions.ok(
  position('l.user_id = v_user_id' in pg_get_functiondef(
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)'::regprocedure
  )) > 0
  and position('p_before_created_at' in pg_get_functiondef(
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)'::regprocedure
  )) > 0
  and position('p_page_size + 1' in pg_get_functiondef(
    'public.my_subscription_credit_history(timestamp with time zone,uuid,integer)'::regprocedure
  )) > 0,
  'History pagination is account-scoped and cursor-bounded'
);
select extensions.ok(
  position('history_has_more' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('loyalty_progress' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('redemption_available' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0,
  'Wallet snapshot reports bounded-history, real loyalty and redemption availability fields'
);
select extensions.ok(
  position('reward.amount_minor' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) = 0
  and position('reward.loyalty_3_month_minor' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('reward.loyalty_6_month_minor' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('reward.loyalty_12_month_minor' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('reward.loyalty_24_month_minor' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0,
  'Loyalty progress resolves each milestone from its configured market-rate column'
);
select set_config('request.jwt.claim.sub', gen_random_uuid()::text, true);
set local role authenticated;
select extensions.ok(
  (select payload ?& array[
      'referral_code', 'share_url', 'wallet', 'referrals', 'history',
      'history_has_more', 'loyalty_progress', 'redemption_available',
      'redemption_message'
    ]
    and jsonb_typeof(payload->'wallet') = 'object'
    and jsonb_typeof(payload->'referrals') = 'array'
    and jsonb_typeof(payload->'history') = 'array'
    and jsonb_typeof(payload->'history_has_more') = 'boolean'
    and jsonb_typeof(payload->'loyalty_progress') = 'object'
    and jsonb_typeof(payload->'loyalty_progress'->'milestones') = 'array'
    and jsonb_typeof(payload->'redemption_available') = 'boolean'
   from (select public.my_subscription_rewards() as payload) snapshot),
  'Authenticated rewards snapshot matches the Flutter response contract'
);
reset role;
select extensions.ok(
  position('weekly_period_policy_pending' in pg_get_functiondef(
    'public.my_subscription_rewards()'::regprocedure
  )) > 0
  and position('period_end' in pg_get_functiondef(
    'private.current_completed_paid_streak(uuid)'::regprocedure
  )) > 0,
  'Weekly loyalty stays unresolved and consecutive paid-periods use verified period boundaries'
);
select extensions.ok(
  (select not enabled and settlement_days is null
   from public.subscription_reward_program_config where singleton),
  'Reward issuance is disabled until settlement policy is configured'
);
select extensions.ok(
  (select referral_reward_minor = 1500 and currency_code = 'AED'
    and loyalty_3_month_minor = 500 and loyalty_6_month_minor = 1000
    and loyalty_12_month_minor = 1500 and loyalty_24_month_minor = 2500
   from public.subscription_reward_market_config where market_code = 'UAE'),
  'UAE referral award and owner-approved loyalty milestones match the configured AED amounts'
);
select extensions.ok(
  (select referral_reward_minor = 100000 and currency_code = 'PKR'
    and loyalty_3_month_minor is null and loyalty_6_month_minor is null
    and loyalty_12_month_minor is null and loyalty_24_month_minor is null
   from public.subscription_reward_market_config where market_code = 'PAKISTAN'),
  'Pakistan referral award is configured while unapproved loyalty values stay null'
);
select extensions.ok(
  exists (select 1 from pg_indexes where schemaname = 'public'
    and indexname = 'referral_attributions_referred_user_id_key')
  and exists (select 1 from pg_indexes where schemaname = 'public'
    and indexname = 'referral_reward_once_per_attribution'),
  'Each account and attribution can receive at most one referral reward'
);
select extensions.ok(
  exists (select 1 from pg_trigger where tgname = 'subscription_credit_ledger_append_only'
    and not tgisinternal),
  'Ledger updates and deletes are rejected by an append-only trigger'
);
select extensions.ok(
  (select position('Table Bank/T' in obj_description('public.subscription_credit_ledger'::regclass)) > 0),
  'Subscription credits are explicitly separate from Points/T and cash'
);

select * from extensions.finish();
rollback;
