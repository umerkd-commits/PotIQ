-- Separate, complimentary PotIQ account trial. This is not an App Store or
-- Google Play introductory offer and never renews or collects payment data.
-- The trial is claimed by an explicit authenticated action and remains
-- server-authoritative across devices.

create table public.account_premium_trial_ledger (
  user_id uuid primary key references auth.users(id) on delete cascade,
  trial_days smallint not null check (trial_days in (14, 21)),
  started_at timestamptz not null,
  expires_at timestamptz not null,
  referral_attribution_id uuid,
  created_at timestamptz not null default clock_timestamp(),
  constraint account_premium_trial_exact_duration check (
    expires_at = started_at + make_interval(days => trial_days)
  ),
  constraint account_premium_trial_referral_shape check (
    (trial_days = 14 and referral_attribution_id is null)
    or (trial_days = 21 and referral_attribution_id is not null)
  ),
  constraint account_premium_trial_referral_unique unique (
    referral_attribution_id
  )
);

alter table public.account_premium_trial_ledger enable row level security;
revoke all on public.account_premium_trial_ledger
  from public, anon, authenticated, service_role;

create or replace function private.lock_account_premium_trial(target_user uuid)
returns void
language sql
volatile
security definer
set search_path = pg_catalog, pg_temp
as $$
  select pg_advisory_xact_lock(
    hashtextextended('potiq-account-premium-trial:' || target_user::text, 0)
  );
$$;
revoke all on function private.lock_account_premium_trial(uuid)
  from public, anon, authenticated, service_role;

create or replace function private.premium_user_is_active(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select target_user is not null and (
    exists (
      select 1
      from public.premium_subscription_entitlements e
      where e.user_id = target_user
        and e.state in ('trialing', 'active', 'grace_period')
        and e.verified_at <= now()
        and e.expires_at > now()
    ) or exists (
      select 1
      from public.account_premium_trial_ledger a
      where a.user_id = target_user
        and a.started_at <= now()
        and a.expires_at > now()
    )
  );
$$;
revoke all on function private.premium_user_is_active(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.claim_account_premium_trial()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public, private, auth, pg_temp
as $$
declare
  v_user_id uuid := auth.uid();
  v_existing public.account_premium_trial_ledger%rowtype;
  v_referral jsonb := '{}'::jsonb;
  v_referral_id uuid;
  v_trial_days smallint := 14;
  v_started_at timestamptz;
  v_expires_at timestamptz;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;

  perform private.lock_account_premium_trial(v_user_id);

  select * into v_existing
    from public.account_premium_trial_ledger a
    where a.user_id = v_user_id;
  if found then
    return jsonb_build_object(
      'status', 'already_claimed',
      'active', v_existing.started_at <= clock_timestamp()
        and v_existing.expires_at > clock_timestamp(),
      'trial_started_at', v_existing.started_at,
      'expires_at', v_existing.expires_at,
      'trial_days', v_existing.trial_days,
      'referral_attribution_id', v_existing.referral_attribution_id,
      'will_renew', false
    );
  end if;

  if private.premium_user_is_active(v_user_id) then
    return jsonb_build_object('status', 'already_premium', 'active', true);
  end if;

  -- This migration is timestamped before the referral migration. Resolve the
  -- trusted function at call time; if it is absent, only the ordinary 14-day
  -- offer is available. No client-supplied code, duration, or expiry is used.
  if to_regprocedure('public.referral_trial_eligibility(uuid)') is not null then
    execute 'select public.referral_trial_eligibility($1)'
      into v_referral using v_user_id;
    if v_referral->>'eligible' = 'true' then
      v_referral_id := nullif(v_referral->>'attribution_id', '')::uuid;
      if v_referral_id is not null then v_trial_days := 21; end if;
    end if;
  end if;

  v_started_at := clock_timestamp();
  v_expires_at := v_started_at + make_interval(days => v_trial_days);
  insert into public.account_premium_trial_ledger(
    user_id, trial_days, started_at, expires_at, referral_attribution_id
  ) values (
    v_user_id, v_trial_days, v_started_at, v_expires_at, v_referral_id
  );

  return jsonb_build_object(
    'status', 'started',
    'active', true,
    'trial_started_at', v_started_at,
    'expires_at', v_expires_at,
    'trial_days', v_trial_days,
    'referral_attribution_id', v_referral_id,
    'will_renew', false
  );
end;
$$;
revoke all on function public.claim_account_premium_trial()
  from public, anon, service_role;
grant execute on function public.claim_account_premium_trial()
  to authenticated;

create or replace function public.my_premium_entitlement()
returns jsonb
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  with native_entitlement as (
    select jsonb_build_object(
      'state', e.state,
      'plan', e.plan_key,
      'store', e.store,
      'expires_at', e.expires_at,
      'trial_started_at', e.trial_started_at,
      'will_renew', e.will_renew,
      'active', e.state in ('trialing', 'active', 'grace_period')
        and e.verified_at <= now() and e.expires_at > now()
    ) as value,
    e.state in ('trialing', 'active', 'grace_period')
      and e.verified_at <= now() and e.expires_at > now() as active,
    (e.state = 'active') as paid,
    e.expires_at
    from public.premium_subscription_entitlements e
    where e.user_id = auth.uid()
    order by
      (e.state in ('trialing', 'active', 'grace_period')
        and e.verified_at <= now() and e.expires_at > now()) desc,
      (e.state = 'active') desc,
      e.expires_at desc,
      e.updated_at desc
    limit 1
  ),
  account_entitlement as (
    select jsonb_build_object(
      'state', case when a.expires_at > now() then 'trialing' else 'expired' end,
      'plan', 'complimentary_account_trial',
      'expires_at', a.expires_at,
      'trial_started_at', a.started_at,
      'trial_days', a.trial_days,
      'will_renew', false,
      'active', a.started_at <= now() and a.expires_at > now()
    ) as value,
    a.started_at <= now() and a.expires_at > now() as active,
    false as paid,
    a.expires_at
    from public.account_premium_trial_ledger a
    where a.user_id = auth.uid()
  ),
  candidates as (
    select value, active, paid, expires_at from native_entitlement
    union all
    select value, active, paid, expires_at from account_entitlement
  )
  select case
    when auth.uid() is null then
      jsonb_build_object('state', 'unauthenticated', 'active', false)
    else coalesce(
      (select c.value from candidates c
       order by c.active desc, c.paid desc, c.expires_at desc nulls last
       limit 1),
      jsonb_build_object('state', 'none', 'active', false)
    )
  end;
$$;
revoke all on function public.my_premium_entitlement() from public, anon;
grant execute on function public.my_premium_entitlement() to authenticated;

comment on table public.account_premium_trial_ledger is
  'One-time, non-renewing complimentary PotIQ account Premium trial. Durations and expiry are assigned by the authenticated server RPC; never a store purchase or client grant.';
comment on function public.claim_account_premium_trial() is
  'Explicit authenticated claim. Server selects 14 days or 21 days from trusted persisted referral attribution, limits the complimentary entitlement to one per PotIQ account, and uses its own clock. Native store introductory offers remain independently governed by Apple or Google.';
