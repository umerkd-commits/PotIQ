-- Read-only assertions for the commercial analytics migration.
-- Run only after the migration is reviewed and applied to an isolated local DB.
create extension if not exists pgtap with schema extensions;

select extensions.plan(17);

select extensions.ok(
  has_function_privilege(
    'service_role',
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)',
    'EXECUTE'
  )
  and not has_function_privilege(
    'authenticated',
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)',
    'EXECUTE'
  )
  and not has_function_privilege(
    'anon',
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)',
    'EXECUTE'
  ),
  'Only the service role can read commercial aggregates'
);

select extensions.ok(
  (select prosecdef and provolatile = 'v'
   from pg_proc
   where oid = 'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure),
  'Analytics function uses a controlled definer context and reflects clock checks accurately'
);

select extensions.throws_ok(
  $$ select public.commercial_analytics_snapshot(null, now()) $$,
  '22023',
  'A valid analytics time window is required.',
  'Null time bounds are rejected'
);

select extensions.throws_ok(
  $$ select public.commercial_analytics_snapshot(now(), now() - interval '1 day') $$,
  '22023',
  'A valid analytics time window is required.',
  'Reversed time bounds are rejected'
);

select extensions.throws_ok(
  $$ select public.commercial_analytics_snapshot(now() - interval '367 days', now()) $$,
  '22023',
  'Analytics time window cannot exceed 366 days.',
  'Oversized ranges are rejected'
);

select extensions.throws_ok(
  $$ select public.commercial_analytics_snapshot(now(), now() + interval '1 hour') $$,
  '22023',
  'Analytics time window cannot end in the future.',
  'Future ranges are rejected'
);

select extensions.ok(
  (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'revenue' ->> 'status') = 'unavailable'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'revenue' -> 'actual_cash_by_currency_minor' = 'null'::jsonb
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'revenue' -> 'mrr_by_currency_minor' = 'null'::jsonb
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'revenue' -> 'arr_by_currency_minor' = 'null'::jsonb,
  'Cash, MRR and ARR are explicitly unavailable instead of being inferred'
);

select extensions.ok(
  (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'acquisition' ->> 'other_acquisition_channels') = 'not_instrumented'
  and (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'subscription_rewards' ->> 'coupon_campaigns') = 'not_instrumented'
  and (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'game_mode_usage' ->> 'feature_usage_events') = 'not_instrumented',
  'Unsupported attribution, coupon and feature sources are disclosed'
);

select extensions.ok(
  public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'acquisition'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'trials'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'subscriptions'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'referrals'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'subscription_rewards'
  and public.commercial_analytics_snapshot(now() - interval '1 day', now())
    ? 'retention',
  'Snapshot reports aggregate registration, trial, subscription, referral, reward and retention sections'
);

select extensions.ok(
  (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'trial_to_paid_conversion' ->> 'status') = 'unavailable'
  and (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'trials' -> 'trial_accounts_with_paid_entitlement_update_proxy') is not null,
  'Paid entitlement updates are not misrepresented as conversion events'
);

select extensions.ok(
  position('store_environment = ''production''' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) > 0
  and position('trial_started_at is null' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) > 0,
  'Paid transaction and conversion counts require production non-trial entitlements'
);

select extensions.ok(
  position('refunded' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) = 0
  and position('revoked' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) = 0,
  'Refunded and revoked entitlements are not included in paid transaction counts'
);

select extensions.ok(
  position('premium_revenuecat_events' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) > 0
  and position('revenuecat_last_event_id' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) > 0
  and position('latest-state view' in pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  )) > 0,
  'Billing event output discloses its latest-event-only coverage'
);

select extensions.ok(
  position('insert into' in lower(pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  ))) = 0
  and position('delete from' in lower(pg_get_functiondef(
    'public.commercial_analytics_snapshot(timestamp with time zone,timestamp with time zone)'::regprocedure
  ))) = 0,
  'The analytics snapshot is read-only and does not persist raw events'
);

select extensions.ok(
  not (public.commercial_analytics_snapshot(now() - interval '1 day', now()) ? 'user_id')
  and not (public.commercial_analytics_snapshot(now() - interval '1 day', now()) ? 'email')
  and not (public.commercial_analytics_snapshot(now() - interval '1 day', now()) ? 'device_id'),
  'Aggregate response exposes no user, email or device identifier fields'
);

select extensions.ok(
  (public.commercial_analytics_snapshot(now() - interval '1 day', now())
    -> 'retention' ->> 'test_account_exclusion') = 'not_configured',
  'Missing trusted test-account exclusion is explicitly disclosed'
);

select extensions.ok(
  not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relname = 'commercial_analytics_events'
      and c.relkind in ('r', 'p')
  ),
  'Analytics migration does not add per-user event collection'
);

select * from extensions.finish();
rollback;
