-- PotIQ complimentary trials are separate account entitlements. Native store
-- introductory offers must not grant access or stack with the PotIQ trial.

alter table public.premium_subscription_entitlements
  add constraint premium_native_intro_trials_disabled
  check (state <> 'trialing') not valid;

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
        and e.state in ('active', 'grace_period')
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

create or replace function public.apply_revenuecat_premium_event(p_event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_event_id text := nullif(btrim(p_event->>'event_id'), '');
  v_user_id uuid := nullif(p_event->>'user_id', '')::uuid;
  v_event_type text := nullif(btrim(p_event->>'event_type'), '');
  v_timestamp_ms bigint := nullif(p_event->>'event_timestamp_ms', '')::bigint;
  v_store text := nullif(p_event->>'store', '');
  v_plan text := nullif(p_event->>'plan_key', '');
  v_product_id text := nullif(btrim(p_event->>'product_id'), '');
  v_transaction_id text := nullif(btrim(p_event->>'store_transaction_id'), '');
  v_original_transaction_id text := nullif(
    btrim(p_event->>'original_transaction_id'), ''
  );
  v_state text := nullif(p_event->>'state', '');
  v_expires_at timestamptz := nullif(p_event->>'expires_at', '')::timestamptz;
  v_trial_started_at timestamptz := nullif(
    p_event->>'trial_started_at', ''
  )::timestamptz;
  v_environment text := coalesce(nullif(p_event->>'store_environment', ''), 'production');
  v_will_renew boolean := coalesce((p_event->>'will_renew')::boolean, false);
  v_inserted_event text;
  v_entitlement_id uuid;
begin
  if v_event_id is null or char_length(v_event_id) > 200
     or v_user_id is null or v_event_type is null or v_timestamp_ms is null
     or v_timestamp_ms <= 0 then
    raise exception 'Invalid verified billing event.' using errcode = '22023';
  end if;
  if v_state = 'trialing' then
    raise exception 'Store introductory trials are disabled; use the PotIQ account trial.'
      using errcode = '22023';
  end if;

  insert into public.premium_revenuecat_events(
    event_id, user_id, event_type, event_timestamp_ms
  ) values (
    v_event_id, v_user_id, v_event_type, v_timestamp_ms
  ) on conflict (event_id) do nothing
  returning event_id into v_inserted_event;

  if v_inserted_event is null then
    return jsonb_build_object('applied', false, 'duplicate', true);
  end if;

  if v_store not in ('apple', 'google') or v_plan not in ('weekly', 'monthly', 'annual')
     or v_product_id is null or char_length(v_product_id) > 200
     or v_transaction_id is null or char_length(v_transaction_id) > 255
     or v_original_transaction_id is null
     or char_length(v_original_transaction_id) > 255
     or v_state not in (
       'pending', 'active', 'grace_period', 'billing_retry',
       'expired', 'refunded', 'revoked'
     ) or v_expires_at is null or v_environment not in ('production', 'sandbox') then
    raise exception 'Invalid verified subscription fields.' using errcode = '22023';
  end if;
  if v_trial_started_at is not null then
    raise exception 'Store subscription events cannot set a PotIQ trial start.'
      using errcode = '22023';
  end if;

  select id into v_entitlement_id
    from public.premium_subscription_entitlements
    where store = v_store and store_transaction_id = v_transaction_id
    for update;

  insert into public.premium_subscription_entitlements as existing (
    id, user_id, store, plan_key, product_id, store_transaction_id,
    original_transaction_id, state, verified_at, expires_at, will_renew,
    trial_started_at, store_environment, revenuecat_last_event_timestamp_ms,
    revenuecat_last_event_id, updated_at
  ) values (
    coalesce(v_entitlement_id, gen_random_uuid()), v_user_id, v_store,
    v_plan, v_product_id, v_transaction_id,
    v_original_transaction_id, v_state, now(), v_expires_at, v_will_renew,
    null, v_environment, v_timestamp_ms, v_event_id, now()
  ) on conflict (store, store_transaction_id) do update set
    user_id = excluded.user_id,
    plan_key = excluded.plan_key,
    product_id = excluded.product_id,
    original_transaction_id = excluded.original_transaction_id,
    state = excluded.state,
    verified_at = excluded.verified_at,
    expires_at = excluded.expires_at,
    will_renew = excluded.will_renew,
    trial_started_at = null,
    store_environment = excluded.store_environment,
    revenuecat_last_event_timestamp_ms = excluded.revenuecat_last_event_timestamp_ms,
    revenuecat_last_event_id = excluded.revenuecat_last_event_id,
    updated_at = now()
  where coalesce(existing.revenuecat_last_event_timestamp_ms, 0)
        <= excluded.revenuecat_last_event_timestamp_ms;

  return jsonb_build_object('applied', true, 'duplicate', false);
end;
$$;
revoke all on function public.apply_revenuecat_premium_event(jsonb)
  from public, anon, authenticated;
grant execute on function public.apply_revenuecat_premium_event(jsonb)
  to service_role;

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
      'trial_started_at', null,
      'will_renew', e.will_renew,
      'active', e.state in ('active', 'grace_period')
        and e.verified_at <= now() and e.expires_at > now()
    ) as value,
    e.state in ('active', 'grace_period')
      and e.verified_at <= now() and e.expires_at > now() as active,
    (e.state = 'active') as paid,
    e.expires_at
    from public.premium_subscription_entitlements e
    where e.user_id = auth.uid()
      and e.state in ('active', 'grace_period', 'billing_retry', 'expired', 'refunded', 'revoked')
    order by
      (e.state in ('active', 'grace_period') and e.verified_at <= now()
        and e.expires_at > now()) desc,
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

comment on constraint premium_native_intro_trials_disabled
  on public.premium_subscription_entitlements is
  'Blocks store-managed introductory trials. PotIQ complimentary trials are held separately in account_premium_trial_ledger.';
