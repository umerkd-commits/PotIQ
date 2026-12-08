-- Privacy-minimal, read-only commercial analytics over existing trusted rows.
-- No analytics events or per-user identifiers are persisted by this migration.
-- Actual store cash/revenue cannot be computed until the verified billing
-- webhook stores transaction currency, gross amount and paid-period values.

create or replace function public.commercial_analytics_snapshot(
  p_from timestamptz,
  p_to timestamptz
)
returns jsonb
language plpgsql
volatile
security definer
set search_path = pg_catalog, public, auth, pg_temp
set statement_timeout = '5s'
as $$
declare
  v_registered bigint;
  v_referral_attributions bigint;
  v_unattributed_registrations bigint;
  v_referral_statuses jsonb;
  v_account_trial_14 bigint;
  v_account_trial_21 bigint;
  v_native_trials bigint;
  v_trial_to_paid bigint;
  v_paid_transactions jsonb;
  v_latest_billing_events jsonb;
  v_current_paid_accounts bigint;
  v_reward_activity jsonb;
  v_reward_liabilities jsonb;
  v_game_usage jsonb;
  v_30d_retention jsonb;
begin
  if p_from is null or p_to is null or p_from >= p_to then
    raise exception 'A valid analytics time window is required.'
      using errcode = '22023';
  end if;
  if p_to - p_from > interval '366 days' then
    raise exception 'Analytics time window cannot exceed 366 days.'
      using errcode = '22023';
  end if;
  if p_to > clock_timestamp() + interval '5 minutes' then
    raise exception 'Analytics time window cannot end in the future.'
      using errcode = '22023';
  end if;

  select count(*) into v_registered
  from auth.users u
  where u.created_at >= p_from and u.created_at < p_to;

  select count(*) into v_referral_attributions
  from public.referral_attributions a
  where a.attributed_at >= p_from and a.attributed_at < p_to;

  select count(*) into v_unattributed_registrations
  from auth.users u
  where u.created_at >= p_from and u.created_at < p_to
    and not exists (
      select 1 from public.referral_attributions a
      where a.referred_user_id = u.id
    );

  select coalesce(jsonb_agg(jsonb_build_object(
    'status', q.status,
    'count', q.status_count
  ) order by q.status), '[]'::jsonb)
  into v_referral_statuses
  from (
    select a.status, count(*) as status_count
    from public.referral_attributions a
    where a.attributed_at >= p_from and a.attributed_at < p_to
    group by a.status
  ) q;

  select count(*) filter (where a.trial_days = 14),
         count(*) filter (where a.trial_days = 21)
  into v_account_trial_14, v_account_trial_21
  from public.account_premium_trial_ledger a
  where a.started_at >= p_from and a.started_at < p_to;

  select count(*) into v_native_trials
  from public.premium_trial_claims c
  join public.premium_subscription_entitlements e
    on e.id = c.entitlement_id
  where c.claimed_at >= p_from and c.claimed_at < p_to
    and e.store_environment = 'production';

  -- The current source cannot identify first paid conversion events. This
  -- proxy counts distinct trial accounts whose production paid entitlement
  -- was updated during the window. Renewals or lifecycle updates can also
  -- update the same row, so the count must not be reported as conversions.
  with trials as (
    select a.user_id, a.started_at
    from public.account_premium_trial_ledger a
    union all
    select c.user_id, coalesce(e.trial_started_at, c.claimed_at)
    from public.premium_trial_claims c
    join public.premium_subscription_entitlements e
      on e.id = c.entitlement_id
    where e.store_environment = 'production'
  )
  select count(distinct t.user_id) into v_trial_to_paid
  from trials t
  where exists (
    select 1
    from public.premium_subscription_entitlements e
    where e.user_id = t.user_id
      and e.store_environment = 'production'
      and e.trial_started_at is null
      and e.state in ('active', 'expired', 'grace_period', 'billing_retry')
      and e.updated_at >= t.started_at
      and e.updated_at >= p_from and e.updated_at < p_to
  );

  select coalesce(jsonb_agg(jsonb_build_object(
    'plan', q.plan_key,
    'store', q.store,
    'verified_paid_transaction_records', q.transaction_count
  ) order by q.plan_key, q.store), '[]'::jsonb)
  into v_paid_transactions
  from (
    select e.plan_key, e.store, count(*) as transaction_count
    from public.premium_subscription_entitlements e
    where e.store_environment = 'production'
      and e.trial_started_at is null
      and e.state in ('active', 'expired', 'grace_period', 'billing_retry')
      and e.created_at >= p_from and e.created_at < p_to
    group by e.plan_key, e.store
  ) q;

  -- The current source retains the latest event id per transaction row, not a
  -- joinable history of every transaction event. Report it explicitly as a
  -- latest-state view rather than presenting it as a complete renewal ledger.
  select coalesce(jsonb_agg(jsonb_build_object(
    'event_type', q.event_type,
    'state', q.state,
    'plan', q.plan_key,
    'store', q.store,
    'count', q.event_count
  ) order by q.event_type, q.state, q.plan_key, q.store), '[]'::jsonb)
  into v_latest_billing_events
  from (
    select r.event_type, e.state, e.plan_key, e.store, count(*) as event_count
    from public.premium_subscription_entitlements e
    join public.premium_revenuecat_events r
      on r.event_id = e.revenuecat_last_event_id
    where e.store_environment = 'production'
      and r.event_timestamp_ms >= (extract(epoch from p_from) * 1000)::bigint
      and r.event_timestamp_ms < (extract(epoch from p_to) * 1000)::bigint
    group by r.event_type, e.state, e.plan_key, e.store
  ) q;

  select count(distinct e.user_id) into v_current_paid_accounts
  from public.premium_subscription_entitlements e
  where e.store_environment = 'production'
    and e.trial_started_at is null
    and e.state in ('active', 'grace_period', 'billing_retry')
    and e.verified_at <= clock_timestamp()
    and e.expires_at > clock_timestamp();

  select coalesce(jsonb_agg(jsonb_build_object(
    'currency', q.currency_code,
    'entry_type', q.entry_type,
    'entries', q.entry_count,
    'net_amount_minor', q.net_amount_minor,
    'gross_amount_minor', q.gross_amount_minor
  ) order by q.currency_code, q.entry_type), '[]'::jsonb)
  into v_reward_activity
  from (
    select l.currency_code, l.entry_type, count(*) as entry_count,
      sum(l.amount_minor) as net_amount_minor,
      sum(abs(l.amount_minor)) as gross_amount_minor
    from public.subscription_credit_ledger l
    where l.created_at >= p_from and l.created_at < p_to
    group by l.currency_code, l.entry_type
  ) q;

  with wallet_balances as (
    select l.user_id, l.currency_code, sum(l.amount_minor) as available_minor
    from public.subscription_credit_ledger l
    group by l.user_id, l.currency_code
  ),
  currencies as (
    select currency_code from wallet_balances
    union
    select c.currency_code from public.subscription_reward_claims c
    where c.status in ('pending', 'pending_configuration')
      and c.currency_code is not null
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'currency', currency_code,
    'available_credit_liability_minor', available_minor,
    'pending_claim_liability_minor', pending_minor,
    'pending_configuration_count', pending_configuration_count
  ) order by currency_code), '[]'::jsonb)
  into v_reward_liabilities
  from (
    select c.currency_code,
      coalesce((
        select sum(greatest(w.available_minor, 0))
        from wallet_balances w where w.currency_code = c.currency_code
      ), 0) as available_minor,
      coalesce((
        select sum(r.amount_minor)
        from public.subscription_reward_claims r
        where r.currency_code = c.currency_code
          and r.status = 'pending' and r.amount_minor is not null
      ), 0) as pending_minor,
      coalesce((
        select count(*)
        from public.subscription_reward_claims r
        where r.currency_code = c.currency_code
          and r.status = 'pending_configuration'
      ), 0) as pending_configuration_count
    from currencies c
  ) q;

  with mode_records as (
    select 'player_match_records'::text as source,
      m.game_mode, m.status, m.created_at
    from public.matches m
    where m.created_at >= p_from and m.created_at < p_to
    union all
    select 'shared_match_sessions'::text as source,
      l.game_mode, l.status, l.created_at
    from public.live_matches l
    where l.created_at >= p_from and l.created_at < p_to
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'source', q.source,
    'game_mode', q.game_mode,
    'status', q.status,
    'count', q.record_count
  ) order by q.source, q.game_mode, q.status), '[]'::jsonb)
  into v_game_usage
  from (
    select source, game_mode, status, count(*) as record_count
    from mode_records
    group by source, game_mode, status
  ) q;

  -- Cohort data is emitted only as month-level aggregates. The numerator is
  -- users who returned to a persisted match during their first 30 days; it is
  -- not a general app-open or notification-retention measure.
  with cohorts as (
    select u.id as user_id, u.created_at,
      date_trunc('month', u.created_at at time zone 'UTC') as cohort_month
    from auth.users u
    where u.created_at >= p_from and u.created_at < p_to
      and u.created_at + interval '30 days' <= clock_timestamp()
  ),
  cohort_counts as (
    select date_trunc('month', c.cohort_month) as cohort_month,
      count(*) as registered,
      count(*) filter (where
        exists (
          select 1 from public.matches m
          where m.created_at >= c.created_at
            and m.created_at < c.created_at + interval '30 days'
            and (m.created_by = c.user_id or exists (
              select 1 from public.match_participants p
              where p.match_id = m.id and p.user_id = c.user_id
            ))
        ) or exists (
          select 1 from public.live_matches l
          where l.created_at >= c.created_at
            and l.created_at < c.created_at + interval '30 days'
            and (l.created_by = c.user_id or exists (
              select 1 from public.live_match_participants p
              where p.match_id = l.id and p.user_id = c.user_id
                and p.approval_status = 'approved'
            ))
        )
      ) as returned_30d
    from cohorts c
    group by date_trunc('month', c.cohort_month)
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'cohort_month', q.cohort_month,
    'registered_accounts', q.registered,
    'returned_to_match_within_30_days', q.returned_30d
  ) order by q.cohort_month), '[]'::jsonb)
  into v_30d_retention
  from cohort_counts q;

  return jsonb_build_object(
    'schema_version', 1,
    'window', jsonb_build_object('from', p_from, 'to', p_to),
    'acquisition', jsonb_build_object(
      'registered_accounts', v_registered,
      'referral_attributions', v_referral_attributions,
      'registered_accounts_without_referral_attribution',
        v_unattributed_registrations,
      'supported_attribution_channels', jsonb_build_array('referral'),
      'other_acquisition_channels', 'not_instrumented'
    ),
    'trials', jsonb_build_object(
      'complimentary_14_day_starts', v_account_trial_14,
      'complimentary_21_day_referred_starts', v_account_trial_21,
      'verified_native_store_trial_starts', v_native_trials,
      'trial_accounts_with_paid_entitlement_update_proxy', v_trial_to_paid
    ),
    'trial_to_paid_conversion', jsonb_build_object(
      'status', 'unavailable',
      'reason',
        'The current entitlement source retains only the latest transaction correlation and update time, not an idempotent first-paid conversion event.'
    ),
    'subscriptions', jsonb_build_object(
      'verified_paid_transaction_records_by_plan', v_paid_transactions,
      'latest_verified_event_per_entitlement_by_type_state_plan_store',
        v_latest_billing_events,
      'current_verified_paid_access_accounts', v_current_paid_accounts,
      'historical_event_limitation',
        'The source retains each event ID but correlates only the latest event to an entitlement transaction.'
    ),
    'revenue', jsonb_build_object(
      'status', 'unavailable',
      'actual_cash_by_currency_minor', null,
      'mrr_by_currency_minor', null,
      'arr_by_currency_minor', null,
      'reason',
        'The verified billing source does not retain transaction gross amount, transaction currency, or a verified paid-period amount. Do not infer cash or MRR/ARR from plan names.'
    ),
    'referrals', jsonb_build_object(
      'attribution_status_counts_for_window', v_referral_statuses
    ),
    'subscription_rewards', jsonb_build_object(
      'ledger_activity_for_window', v_reward_activity,
      'current_credit_liabilities_by_currency', v_reward_liabilities,
      'coupon_campaigns', 'not_instrumented'
    ),
    'game_mode_usage', jsonb_build_object(
      'records_for_window_by_source_mode_status', v_game_usage,
      'feature_usage_events', 'not_instrumented'
    ),
    'retention', jsonb_build_object(
      'shared_or_persisted_match_return_30d_by_registration_month',
        v_30d_retention,
      'test_account_exclusion', 'not_configured'
    ),
    'limitations', jsonb_build_array(
      'Actual cash, MRR, ARR and store price savings require verified transaction amount, currency and paid-period fields from the billing webhook.',
      'Test-account exclusions require a trusted server-side test-account marker; none exists in the current source schema.',
      'Coupon, campaign and general feature-use events have no trusted source table.',
      'The report stores no user IDs, emails, device identifiers, or raw event payloads.'
    )
  );
end;
$$;

revoke all on function public.commercial_analytics_snapshot(timestamptz, timestamptz)
  from public, anon, authenticated;
grant execute on function public.commercial_analytics_snapshot(timestamptz, timestamptz)
  to service_role;

comment on function public.commercial_analytics_snapshot(timestamptz, timestamptz) is
  'Read-only aggregate analytics over existing trusted PotIQ records. Service role only. Does not persist analytics events or expose account identifiers. Revenue remains unavailable until verified transaction amounts, currencies and paid periods are retained.';
