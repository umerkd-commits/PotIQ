-- RevenueCat is the native purchase/receipt verification provider. Only the
-- authenticated Premium billing Edge Function may write verified events.

alter table public.premium_subscription_entitlements
  add column store_environment text not null default 'production'
    check (store_environment in ('production', 'sandbox')),
  add column revenuecat_last_event_timestamp_ms bigint,
  add column revenuecat_last_event_id text;

alter table public.premium_subscription_entitlements
  drop constraint if exists premium_trial_duration_14_days;
alter table public.premium_subscription_entitlements
  add constraint premium_trial_duration_14_days check (
    state <> 'trialing' or (
      trial_started_at is not null and (
        (store_environment = 'production' and abs(
          extract(epoch from (expires_at - trial_started_at)) - 1209600
        ) < 60)
        or
        (store_environment = 'sandbox' and expires_at > trial_started_at)
      )
    )
  );

create table public.premium_revenuecat_events (
  event_id text primary key check (char_length(btrim(event_id)) between 1 and 200),
  user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null check (char_length(btrim(event_type)) between 1 and 80),
  event_timestamp_ms bigint not null check (event_timestamp_ms > 0),
  processed_at timestamptz not null default now()
);
alter table public.premium_revenuecat_events enable row level security;
revoke all on public.premium_revenuecat_events from public, anon, authenticated;
grant select, insert on public.premium_revenuecat_events to service_role;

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

  insert into public.premium_revenuecat_events(
    event_id, user_id, event_type, event_timestamp_ms
  ) values (v_event_id, v_user_id, v_event_type, v_timestamp_ms)
  on conflict (event_id) do nothing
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
       'pending', 'trialing', 'active', 'grace_period', 'billing_retry',
       'expired', 'refunded', 'revoked'
     ) or v_expires_at is null or v_environment not in ('production', 'sandbox') then
    raise exception 'Invalid verified subscription fields.' using errcode = '22023';
  end if;

  if v_state = 'trialing' then
    if v_trial_started_at is null then
      raise exception 'A verified trial must include its store start time.'
        using errcode = '22023';
    end if;
    if v_environment = 'production' and abs(
      extract(epoch from (v_expires_at - v_trial_started_at)) - 1209600
    ) >= 60 then
      raise exception 'Production trials must match the approved 14-day offer.'
        using errcode = '22023';
    end if;
    if v_environment = 'sandbox' and v_expires_at <= v_trial_started_at then
      raise exception 'Invalid sandbox trial interval.' using errcode = '22023';
    end if;
  end if;

  -- Reuse the entitlement id on same-transaction updates so the existing
  -- single-trial-per-user trigger recognizes duplicate deliveries.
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
    v_trial_started_at, v_environment, v_timestamp_ms, v_event_id, now()
  )
  on conflict (store, store_transaction_id) do update set
    user_id = excluded.user_id,
    plan_key = excluded.plan_key,
    product_id = excluded.product_id,
    original_transaction_id = excluded.original_transaction_id,
    state = excluded.state,
    verified_at = excluded.verified_at,
    expires_at = excluded.expires_at,
    will_renew = excluded.will_renew,
    trial_started_at = excluded.trial_started_at,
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
