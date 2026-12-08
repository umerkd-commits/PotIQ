-- Referral and subscription-credit foundation. All issuance stays disabled
-- until server-side market assignment and a settlement window are configured.
-- This is separate from Points Mode/T and from App Store/Play billing.

create table public.subscription_reward_program_config (
  singleton boolean primary key default true check (singleton),
  enabled boolean not null default false,
  settlement_days integer check (settlement_days between 0 and 365),
  referral_link_base text not null default 'https://www.potiq.ae/r',
  updated_at timestamptz not null default now()
);
insert into public.subscription_reward_program_config(singleton, enabled)
values (true, false)
on conflict (singleton) do nothing;
alter table public.subscription_reward_program_config enable row level security;
revoke all on public.subscription_reward_program_config
  from public, anon, authenticated;

create table public.subscription_reward_market_config (
  market_code text primary key check (market_code in ('UAE', 'PAKISTAN')),
  currency_code text not null check (currency_code in ('AED', 'PKR')),
  referral_reward_minor bigint not null check (referral_reward_minor >= 0),
  loyalty_3_month_minor bigint check (loyalty_3_month_minor >= 0),
  loyalty_6_month_minor bigint check (loyalty_6_month_minor >= 0),
  loyalty_12_month_minor bigint check (loyalty_12_month_minor >= 0),
  loyalty_24_month_minor bigint check (loyalty_24_month_minor >= 0),
  enabled boolean not null default true,
  updated_at timestamptz not null default now(),
  constraint reward_market_currency_pair check (
    (market_code = 'UAE' and currency_code = 'AED') or
    (market_code = 'PAKISTAN' and currency_code = 'PKR')
  )
);
insert into public.subscription_reward_market_config(
  market_code, currency_code, referral_reward_minor,
  loyalty_3_month_minor, loyalty_6_month_minor,
  loyalty_12_month_minor, loyalty_24_month_minor
) values
  -- UAE referral amount is configured; loyalty values await owner approval.
  ('UAE', 'AED', 1500, null, null, null, null),
  -- PKR referral is owner-approved. PKR loyalty values remain unconfigured.
  ('PAKISTAN', 'PKR', 100000, null, null, null, null)
on conflict (market_code) do nothing;
alter table public.subscription_reward_market_config enable row level security;
revoke all on public.subscription_reward_market_config
  from public, anon, authenticated;

-- Market is assigned only by a trusted server workflow. Never infer it from
-- locale, device settings, an entered referral code, or a client argument.
create table public.subscription_reward_user_markets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  market_code text not null references public.subscription_reward_market_config(market_code),
  configured_at timestamptz not null default now(),
  configuration_source text not null check (
    char_length(btrim(configuration_source)) between 1 and 80
  )
);
alter table public.subscription_reward_user_markets enable row level security;
revoke all on public.subscription_reward_user_markets
  from public, anon, authenticated;

create table public.referral_codes (
  user_id uuid primary key references auth.users(id) on delete cascade,
  code text not null unique check (code ~ '^[A-F0-9]{12}$'),
  active boolean not null default true,
  created_at timestamptz not null default now(),
  disabled_at timestamptz
);
alter table public.referral_codes enable row level security;
revoke all on public.referral_codes from public, anon, authenticated;
grant select on public.referral_codes to authenticated;
create policy referral_codes_visible_to_owner on public.referral_codes
  for select to authenticated using (user_id = auth.uid());

create table public.referral_attributions (
  id uuid primary key default gen_random_uuid(),
  referred_user_id uuid not null unique references auth.users(id) on delete cascade,
  referrer_user_id uuid not null references auth.users(id) on delete restrict,
  referral_code text not null references public.referral_codes(code) on delete restrict,
  status text not null default 'registered' check (status in (
    'registered', 'trial_active', 'subscribed', 'reward_pending',
    'reward_available', 'reversed', 'ineligible'
  )),
  attributed_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint referral_no_self_referral check (referred_user_id <> referrer_user_id)
);
create index referral_attributions_referrer_idx
  on public.referral_attributions(referrer_user_id, attributed_at desc);
alter table public.referral_attributions enable row level security;
revoke all on public.referral_attributions from public, anon, authenticated;
grant select on public.referral_attributions to authenticated;
create policy referral_attributions_visible_to_parties
  on public.referral_attributions for select to authenticated
  using (referrer_user_id = auth.uid() or referred_user_id = auth.uid());

-- Claims are mutable server-side workflow state; the credit ledger below is
-- append-only and is the only source of available/redeemed/reversed balances.
create table public.subscription_reward_claims (
  id uuid primary key default gen_random_uuid(),
  recipient_user_id uuid not null references auth.users(id) on delete cascade,
  reward_type text not null check (reward_type in ('referral', 'loyalty')),
  referral_attribution_id uuid references public.referral_attributions(id) on delete restrict,
  milestone_months integer check (milestone_months in (3, 6, 12, 24)),
  source_store text not null check (source_store in ('apple', 'google')),
  source_transaction_id text not null check (
    char_length(btrim(source_transaction_id)) between 1 and 255
  ),
  source_entitlement_ids uuid[] not null default '{}',
  currency_code text check (currency_code in ('AED', 'PKR')),
  amount_minor bigint check (amount_minor > 0),
  settlement_due_at timestamptz,
  status text not null check (status in (
    'pending_configuration', 'pending', 'available', 'reversed', 'ineligible'
  )),
  idempotency_key text not null unique,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint reward_claim_shape check (
    (reward_type = 'referral' and referral_attribution_id is not null
      and milestone_months is null)
    or
    (reward_type = 'loyalty' and referral_attribution_id is null
      and milestone_months is not null)
  ),
  constraint reward_claim_amount_pair check (
    (currency_code is null and amount_minor is null) or
    (currency_code is not null and amount_minor is not null) or
    (currency_code is not null and amount_minor is null
      and status = 'pending_configuration')
  )
);
create unique index referral_reward_once_per_attribution
  on public.subscription_reward_claims(referral_attribution_id)
  where reward_type = 'referral';
create unique index loyalty_reward_once_per_milestone
  on public.subscription_reward_claims(recipient_user_id, milestone_months)
  where reward_type = 'loyalty';
create index subscription_reward_claims_pending_idx
  on public.subscription_reward_claims(status, settlement_due_at);
alter table public.subscription_reward_claims enable row level security;
revoke all on public.subscription_reward_claims from public, anon, authenticated;
grant select on public.subscription_reward_claims to authenticated;
create policy subscription_reward_claims_visible_to_owner
  on public.subscription_reward_claims for select to authenticated
  using (recipient_user_id = auth.uid());

create table public.subscription_credit_ledger (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  currency_code text not null check (currency_code in ('AED', 'PKR')),
  amount_minor bigint not null check (amount_minor <> 0),
  entry_type text not null check (entry_type in (
    'referral_credit', 'loyalty_credit', 'reversal', 'redemption'
  )),
  reward_claim_id uuid references public.subscription_reward_claims(id) on delete restrict,
  idempotency_key text not null unique,
  description text not null check (char_length(btrim(description)) between 1 and 160),
  created_at timestamptz not null default now(),
  constraint credit_type_sign check (
    (entry_type in ('referral_credit', 'loyalty_credit') and amount_minor > 0)
    or (entry_type in ('reversal', 'redemption') and amount_minor < 0)
  )
);
create index subscription_credit_ledger_user_created_idx
  on public.subscription_credit_ledger(user_id, created_at desc);
alter table public.subscription_credit_ledger enable row level security;
revoke all on public.subscription_credit_ledger from public, anon, authenticated;
grant select on public.subscription_credit_ledger to authenticated;
create policy subscription_credit_ledger_visible_to_owner
  on public.subscription_credit_ledger for select to authenticated
  using (user_id = auth.uid());

create table public.subscription_credit_redemption_reservations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  currency_code text not null check (currency_code in ('AED', 'PKR')),
  amount_minor bigint not null check (amount_minor > 0),
  store text not null check (store in ('apple', 'google')),
  offer_key text not null check (char_length(btrim(offer_key)) between 1 and 120),
  provider_reference text,
  status text not null default 'reserved' check (status in (
    'reserved', 'confirmed', 'released', 'expired'
  )),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.subscription_credit_redemption_reservations enable row level security;
revoke all on public.subscription_credit_redemption_reservations
  from public, anon, authenticated;
grant select on public.subscription_credit_redemption_reservations to authenticated;
create policy subscription_redemptions_visible_to_owner
  on public.subscription_credit_redemption_reservations
  for select to authenticated using (user_id = auth.uid());

create or replace function private.reject_subscription_credit_ledger_mutation()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  raise exception 'Subscription credit ledger is append-only.' using errcode = '55000';
end;
$$;
revoke all on function private.reject_subscription_credit_ledger_mutation()
  from public, anon, authenticated, service_role;
create trigger subscription_credit_ledger_append_only
  before update or delete on public.subscription_credit_ledger
  for each row execute function private.reject_subscription_credit_ledger_mutation();

create or replace function public.ensure_my_referral_code()
returns table(referral_code text, share_url text)
language plpgsql security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_code text;
  v_base text;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;
  select c.code into v_code from public.referral_codes c
    where c.user_id = v_user_id and c.active;
  if v_code is null then
    for attempt in 1..5 loop
      v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
      insert into public.referral_codes(user_id, code)
        values (v_user_id, v_code) on conflict do nothing;
      if found then exit; end if;
      v_code := null;
    end loop;
    if v_code is null then
      select c.code into v_code from public.referral_codes c
        where c.user_id = v_user_id and c.active;
    end if;
  end if;
  if v_code is null then
    raise exception 'A referral code could not be created.' using errcode = 'P0001';
  end if;
  select r.referral_link_base into v_base
    from public.subscription_reward_program_config r where r.singleton;
  return query select v_code, rtrim(v_base, '/') || '/' || v_code;
end;
$$;
revoke all on function public.ensure_my_referral_code()
  from public, anon, service_role;
grant execute on function public.ensure_my_referral_code() to authenticated;

create or replace function public.attribute_referral_code(p_code text)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_referrer uuid;
  v_code text := upper(btrim(coalesce(p_code, '')));
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;
  if char_length(v_code) <> 12 or v_code !~ '^[A-F0-9]{12}$' then
    return jsonb_build_object('status', 'invalid_code');
  end if;
  if exists (select 1 from public.referral_attributions a
      where a.referred_user_id = v_user_id) then
    return jsonb_build_object('status', 'already_attributed');
  end if;
  if exists (select 1 from public.premium_subscription_entitlements e
      where e.user_id = v_user_id) then
    return jsonb_build_object('status', 'not_new_customer');
  end if;
  select c.user_id into v_referrer from public.referral_codes c
    where c.code = v_code and c.active and c.user_id <> v_user_id;
  if v_referrer is null then
    return jsonb_build_object('status', 'invalid_code');
  end if;
  insert into public.referral_attributions(
    referred_user_id, referrer_user_id, referral_code, status
  ) values (v_user_id, v_referrer, v_code, 'registered')
  on conflict (referred_user_id) do nothing;
  if not found then
    return jsonb_build_object('status', 'already_attributed');
  end if;
  return jsonb_build_object('status', 'attributed');
end;
$$;
revoke all on function public.attribute_referral_code(text)
  from public, anon, service_role;
grant execute on function public.attribute_referral_code(text) to authenticated;

-- Trusted account-trial service contract. It confirms attribution only; it
-- never selects a duration, creates a claim, or grants Premium. The caller
-- owns unique trial issuance and must apply the approved duration server-side.
create or replace function public.referral_trial_eligibility(p_user_id uuid)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_attribution public.referral_attributions%rowtype;
begin
  if p_user_id is null then
    return jsonb_build_object('eligible', false, 'attribution_id', null,
      'reason', 'invalid_account');
  end if;
  select a.* into v_attribution from public.referral_attributions a
    join public.referral_codes c on c.code = a.referral_code
      and c.user_id = a.referrer_user_id
    where a.referred_user_id = p_user_id
      and a.referred_user_id <> a.referrer_user_id
      and a.status = 'registered';
  if not found then
    return jsonb_build_object('eligible', false, 'attribution_id', null,
      'reason', 'no_eligible_referral');
  end if;
  return jsonb_build_object('eligible', true,
    'attribution_id', v_attribution.id, 'reason', 'eligible');
end;
$$;
revoke all on function public.referral_trial_eligibility(uuid)
  from public, anon, authenticated;
grant execute on function public.referral_trial_eligibility(uuid) to service_role;

create or replace function public.my_subscription_rewards()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_wallet jsonb;
  v_code text;
  v_referrals jsonb;
  v_history jsonb;
  v_history_count bigint;
  v_streak record;
  v_loyalty_progress jsonb;
  v_rewards_enabled boolean;
  v_has_streak boolean;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;
  select c.code into v_code from public.referral_codes c
    where c.user_id = v_user_id and c.active;
  select jsonb_build_object(
    'currency_balances', coalesce((
      select jsonb_agg(jsonb_build_object(
        'currency', b.currency_code,
        'available_minor', b.available_minor,
        'redeemed_minor', b.redeemed_minor
      ) order by b.currency_code)
      from (
        select currency_code,
          coalesce(sum(amount_minor), 0) as available_minor,
          -coalesce(sum(amount_minor) filter (where entry_type = 'redemption'), 0)
            as redeemed_minor
        from public.subscription_credit_ledger
        where user_id = v_user_id group by currency_code
      ) b
    ), '[]'::jsonb),
    'pending_balances', coalesce((
      select jsonb_agg(jsonb_build_object(
        'currency', p.currency_code,
        'pending_minor', p.pending_minor,
        'configuration_pending_count', p.configuration_pending_count
      ) order by p.currency_code nulls last)
      from (
        select c.currency_code,
          sum(c.amount_minor) filter (where c.status = 'pending') as pending_minor,
          count(*) filter (where c.status = 'pending_configuration')
            as configuration_pending_count
        from public.subscription_reward_claims c
        where c.recipient_user_id = v_user_id
          and c.status in ('pending', 'pending_configuration')
        group by c.currency_code
      ) p
    ), '[]'::jsonb),
    'market', (select m.market_code from public.subscription_reward_user_markets m
      where m.user_id = v_user_id)
  ) into v_wallet;
  select coalesce(jsonb_agg(jsonb_build_object(
    'status', a.status,
    'attributed_at', a.attributed_at,
    'reward_status', case when a.referrer_user_id = v_user_id then c.status else null end,
    'reward_currency', case when a.referrer_user_id = v_user_id then c.currency_code else null end,
    'reward_minor', case when a.referrer_user_id = v_user_id then c.amount_minor else null end
  ) order by a.attributed_at desc, a.id desc), '[]'::jsonb)
  into v_referrals
  from public.referral_attributions a
  left join public.subscription_reward_claims c
    on c.referral_attribution_id = a.id
  where a.referrer_user_id = v_user_id or a.referred_user_id = v_user_id;
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', l.id,
    'currency', l.currency_code,
    'amount_minor', l.amount_minor,
    'type', l.entry_type,
    'description', l.description,
    'created_at', l.created_at
  ) order by l.created_at desc, l.id desc), '[]'::jsonb)
  into v_history from (
    select * from public.subscription_credit_ledger
    where user_id = v_user_id order by created_at desc, id desc limit 100
  ) l;
  select count(*) into v_history_count
    from public.subscription_credit_ledger l where l.user_id = v_user_id;

  select * into v_streak
    from private.current_completed_paid_streak(v_user_id);
  v_has_streak := found;
  select r.enabled and r.settlement_days is not null into v_rewards_enabled
    from public.subscription_reward_program_config r where r.singleton;
  if not v_has_streak then
    v_loyalty_progress := jsonb_build_object(
      'status', 'no_paid_history',
      'completed_paid_months', 0,
      'contains_weekly_period', false,
      'milestones', jsonb_build_array(
        jsonb_build_object('months', 3, 'months_remaining', 3, 'status', 'progressing'),
        jsonb_build_object('months', 6, 'months_remaining', 6, 'status', 'progressing'),
        jsonb_build_object('months', 12, 'months_remaining', 12, 'status', 'progressing'),
        jsonb_build_object('months', 24, 'months_remaining', 24, 'status', 'progressing')
      )
    );
  elsif v_streak.contains_weekly then
    -- Weekly billing remains unconverted to months until the owner approves
    -- a rule. Do not show a fabricated total or milestone distance.
    v_loyalty_progress := jsonb_build_object(
      'status', 'weekly_period_policy_pending',
      'completed_paid_months', null,
      'contains_weekly_period', true,
      'milestones', jsonb_build_array(
        jsonb_build_object('months', 3, 'months_remaining', null, 'status', 'policy_pending'),
        jsonb_build_object('months', 6, 'months_remaining', null, 'status', 'policy_pending'),
        jsonb_build_object('months', 12, 'months_remaining', null, 'status', 'policy_pending'),
        jsonb_build_object('months', 24, 'months_remaining', null, 'status', 'policy_pending')
      )
    );
  else
    select jsonb_build_object(
      'status', 'tracking',
      'completed_paid_months', greatest(v_streak.completed_months, 0),
      'contains_weekly_period', false,
      'milestones', coalesce(jsonb_agg(jsonb_build_object(
        'months', milestone.months,
        'months_remaining', greatest(milestone.months - greatest(v_streak.completed_months, 0), 0),
        'status', case
          when claim.status = 'available' then 'available'
          when claim.status = 'pending' then 'pending'
          when claim.status = 'pending_configuration' then 'configuration_pending'
          when claim.status = 'reversed' then 'reversed'
          when claim.status = 'ineligible' then 'ineligible'
          when greatest(v_streak.completed_months, 0) >= milestone.months
            and (market.market_code is null or reward.amount_minor is null)
            then 'configuration_pending'
          when greatest(v_streak.completed_months, 0) >= milestone.months
            and not coalesce(v_rewards_enabled, false)
            then 'configuration_pending'
          when greatest(v_streak.completed_months, 0) >= milestone.months
            then 'eligible_for_processing'
          else 'progressing'
        end
      ) order by milestone.months), '[]'::jsonb)
    ) into v_loyalty_progress
    from unnest(array[3, 6, 12, 24]) as milestone(months)
    left join public.subscription_reward_claims claim
      on claim.recipient_user_id = v_user_id
      and claim.reward_type = 'loyalty'
      and claim.milestone_months = milestone.months
    left join public.subscription_reward_user_markets market
      on market.user_id = v_user_id
    left join public.subscription_reward_market_config reward
      on reward.market_code = market.market_code and reward.enabled;
  end if;
  return jsonb_build_object(
    'referral_code', v_code,
    'share_url', case when v_code is null then null else (
      select rtrim(r.referral_link_base, '/') || '/' || v_code
      from public.subscription_reward_program_config r where r.singleton
    ) end,
    'wallet', v_wallet,
    'referrals', v_referrals,
    'history', v_history,
    'history_has_more', v_history_count > 100,
    'loyalty_progress', v_loyalty_progress,
    'redemption_available', false,
    'redemption_message', 'Credits remain available until a verified, store-compliant offer is configured.'
  );
end;
$$;
revoke all on function public.my_subscription_rewards()
  from public, anon, service_role;
grant execute on function public.my_subscription_rewards() to authenticated;

-- Cursor-based wallet history is separate from the compact wallet snapshot so
-- older ledger rows remain reachable without placing an unbounded response in
-- every Premium screen request.
create or replace function public.my_subscription_credit_history(
  p_before_created_at timestamptz default null,
  p_before_id uuid default null,
  p_page_size integer default 50
) returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare
  v_user_id uuid := auth.uid();
  v_has_more boolean;
  v_transactions jsonb;
  v_next_cursor jsonb;
begin
  if v_user_id is null then
    raise exception 'Authentication required.' using errcode = '28000';
  end if;
  if p_page_size is null or p_page_size not between 1 and 100
     or ((p_before_created_at is null) <> (p_before_id is null)) then
    raise exception 'A valid history page size and cursor are required.' using errcode = '22023';
  end if;

  select count(*) > p_page_size into v_has_more
  from (
    select l.id from public.subscription_credit_ledger l
    where l.user_id = v_user_id
      and (p_before_created_at is null
        or (l.created_at, l.id) < (p_before_created_at, p_before_id))
    order by l.created_at desc, l.id desc
    limit p_page_size + 1
  ) page_rows;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', page_rows.id,
    'currency', page_rows.currency_code,
    'amount_minor', page_rows.amount_minor,
    'type', page_rows.entry_type,
    'description', page_rows.description,
    'created_at', page_rows.created_at
  ) order by page_rows.created_at desc, page_rows.id desc), '[]'::jsonb)
  into v_transactions
  from (
    select l.id, l.currency_code, l.amount_minor, l.entry_type,
      l.description, l.created_at
    from public.subscription_credit_ledger l
    where l.user_id = v_user_id
      and (p_before_created_at is null
        or (l.created_at, l.id) < (p_before_created_at, p_before_id))
    order by l.created_at desc, l.id desc
    limit p_page_size
  ) page_rows;

  if v_has_more then
    select jsonb_build_object('created_at', tail.created_at, 'id', tail.id)
      into v_next_cursor
    from (
      select l.created_at, l.id
      from public.subscription_credit_ledger l
      where l.user_id = v_user_id
        and (p_before_created_at is null
          or (l.created_at, l.id) < (p_before_created_at, p_before_id))
      order by l.created_at desc, l.id desc
      offset p_page_size - 1 limit 1
    ) tail;
  end if;

  return jsonb_build_object(
    'transactions', v_transactions,
    'has_more', coalesce(v_has_more, false),
    'next_cursor', v_next_cursor
  );
end;
$$;
revoke all on function public.my_subscription_credit_history(timestamptz, uuid, integer)
  from public, anon, service_role;
grant execute on function public.my_subscription_credit_history(timestamptz, uuid, integer)
  to authenticated;

-- The entitlement schema retains one server-verified row per store
-- transaction, but not the store's explicit period-start timestamp. Derive a
-- conservative billing-period start from the verified expiry and known plan
-- interval; webhook ingestion time is not a billing-period boundary.
-- Weekly periods remain unresolved because the product has not defined how
-- seven-day billing periods map to completed paid months.
create or replace function private.current_completed_paid_streak(target_user uuid)
returns table(
  completed_months integer,
  source_entitlement_ids uuid[],
  source_store text,
  source_transaction_id text,
  latest_period_end timestamptz,
  contains_weekly boolean
)
language sql stable security definer set search_path = '' as $$
  with base_periods as (
    select e.id, e.store, e.original_transaction_id, e.store_transaction_id,
      case e.plan_key
        when 'weekly' then e.expires_at - interval '7 days'
        when 'monthly' then e.expires_at - interval '1 month'
        when 'annual' then e.expires_at - interval '1 year'
      end as period_start,
      e.expires_at as period_end,
      e.plan_key,
      case e.plan_key when 'monthly' then 1 when 'annual' then 12 else 0 end as months,
      e.user_id
    from public.premium_subscription_entitlements e
    where e.user_id = target_user
      and e.store_environment = 'production'
      and e.state in ('active', 'expired')
      and e.trial_started_at is null
  ), periods as (
    select b.*,
      prior.previous_end
    from base_periods b
    left join lateral (
      select max(p.period_end) as previous_end
      from base_periods p
      where p.user_id = b.user_id and p.store = b.store
        and p.original_transaction_id = b.original_transaction_id
        and (p.period_start, p.id) < (b.period_start, b.id)
    ) prior on true
  ), grouped as (
    select p.*,
      sum(case when p.previous_end is not null
                    and p.period_start > p.previous_end then 1 else 0 end)
        over (partition by p.store, p.original_transaction_id
          order by p.period_start, p.id) as run_id
    from periods p
  ), summaries as (
    select g.store, g.original_transaction_id, g.run_id,
      coalesce(sum(g.months) filter (where g.period_end <= now()), 0)::integer
        as months_done,
      bool_or(g.plan_key = 'weekly') as weekly_present,
      max(g.period_start) as newest_period_start,
      max(g.period_end) as newest_period_end
    from grouped g
    group by g.store, g.original_transaction_id, g.run_id
  ), newest as (
    select s.* from summaries s
    order by s.newest_period_start desc, s.newest_period_end desc
    limit 1
  )
  select n.months_done,
    array(
      select g.id from grouped g
      where g.store = n.store
        and g.original_transaction_id = n.original_transaction_id
        and g.run_id = n.run_id
      order by g.period_start, g.id
    ),
    last_period.store,
    last_period.store_transaction_id,
    n.newest_period_end,
    n.weekly_present
  from newest n
  join lateral (
    select g.store, g.store_transaction_id
    from grouped g where g.store = n.store
      and g.original_transaction_id = n.original_transaction_id
      and g.run_id = n.run_id
    order by g.period_start desc, g.id desc limit 1
  ) last_period on true;
$$;
revoke all on function private.current_completed_paid_streak(uuid)
  from public, anon, authenticated, service_role;

-- This trusted processor handles referral/loyalty credits only after the
-- billing verifier wrote production paid entitlement rows. Account-trial
-- eligibility is exposed separately above; this function never creates or
-- extends any Premium entitlement. The account-trial processor owns the
-- approved 14/21-day policy and its single-claim enforcement.
create or replace function public.process_subscription_rewards()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_cfg public.subscription_reward_program_config%rowtype;
  v_claim public.subscription_reward_claims%rowtype;
  v_referral record;
  v_loyalty record;
  v_market public.subscription_reward_user_markets%rowtype;
  v_reward public.subscription_reward_market_config%rowtype;
  v_milestone integer;
  v_amount bigint;
  v_currency text;
  v_created integer := 0;
  v_issued integer := 0;
  v_reversed integer := 0;
begin
  select * into v_cfg from public.subscription_reward_program_config
    where singleton for update;
  if not found or not v_cfg.enabled or v_cfg.settlement_days is null then
    return jsonb_build_object('processed', false, 'reason', 'configuration_pending');
  end if;

  -- Create a single referral claim from the first production paid transaction.
  for v_referral in
    select a.id as referral_attribution_id,
      a.referrer_user_id as recipient_user_id, a.referred_user_id,
      e.store as source_store, e.store_transaction_id as source_transaction_id,
      e.id as source_entitlement_id, e.created_at as purchase_recorded_at
    from public.referral_attributions a
    join lateral (
      select e.* from public.premium_subscription_entitlements e
      where e.user_id = a.referred_user_id
        and e.store_environment = 'production'
        and e.state in ('active', 'expired')
        and e.trial_started_at is null
      order by e.created_at, e.id limit 1
    ) e on true
    where not exists (
      select 1 from public.subscription_reward_claims c
      where c.referral_attribution_id = a.id and c.reward_type = 'referral'
    )
  loop
    select * into v_market from public.subscription_reward_user_markets m
      where m.user_id = v_referral.recipient_user_id;
    if found then
      select * into v_reward from public.subscription_reward_market_config r
        where r.market_code = v_market.market_code and r.enabled;
      v_currency := v_reward.currency_code;
      v_amount := v_reward.referral_reward_minor;
    else
      v_currency := null;
      v_amount := null;
    end if;
    insert into public.subscription_reward_claims(
      recipient_user_id, reward_type, referral_attribution_id,
      source_store, source_transaction_id, source_entitlement_ids,
      currency_code, amount_minor, settlement_due_at, status, idempotency_key
    ) values (
      v_referral.recipient_user_id, 'referral', v_referral.referral_attribution_id,
      v_referral.source_store, v_referral.source_transaction_id,
      array[v_referral.source_entitlement_id], v_currency, v_amount,
      case when v_amount is null then null else
        v_referral.purchase_recorded_at + make_interval(days => v_cfg.settlement_days)
      end,
      case when v_amount is null then 'pending_configuration' else 'pending' end,
      'referral:' || v_referral.referral_attribution_id::text
    ) on conflict do nothing;
    if found then v_created := v_created + 1; end if;
  end loop;

  -- Pending referrals acquire a reward amount only after a trusted market is
  -- assigned. No device locale or client-supplied currency is consulted.
  update public.subscription_reward_claims c set
    currency_code = r.currency_code,
    amount_minor = r.referral_reward_minor,
    settlement_due_at = e.created_at + make_interval(days => v_cfg.settlement_days),
    status = 'pending', updated_at = now()
  from public.referral_attributions a,
       public.subscription_reward_user_markets m,
       public.subscription_reward_market_config r,
       public.premium_subscription_entitlements e
  where c.reward_type = 'referral' and c.status = 'pending_configuration'
    and c.referral_attribution_id = a.id
    and m.user_id = c.recipient_user_id
    and r.market_code = m.market_code and r.enabled
    and e.user_id = a.referred_user_id
    and e.store = c.source_store
    and e.store_transaction_id = c.source_transaction_id
    and e.store_environment = 'production'
    and e.state in ('active', 'expired') and e.trial_started_at is null;

  -- Compute completed, consecutive paid months from trusted, non-refunded
  -- production periods. Monthly counts one; annual counts 12 only after expiry.
  -- If the current streak includes weekly billing, defer loyalty until the
  -- month-equivalence rule is approved rather than inventing a conversion.
  for v_market in select * from public.subscription_reward_user_markets loop
    select * into v_loyalty
      from private.current_completed_paid_streak(v_market.user_id);
    if not found or v_loyalty.contains_weekly then continue; end if;
    for v_milestone in select unnest(array[3, 6, 12, 24]) loop
      if coalesce(v_loyalty.completed_months, 0) < v_milestone then continue; end if;
      select * into v_reward from public.subscription_reward_market_config r
        where r.market_code = v_market.market_code and r.enabled;
      v_amount := case v_milestone
        when 3 then v_reward.loyalty_3_month_minor
        when 6 then v_reward.loyalty_6_month_minor
        when 12 then v_reward.loyalty_12_month_minor
        when 24 then v_reward.loyalty_24_month_minor
      end;
      v_currency := v_reward.currency_code;
      insert into public.subscription_reward_claims(
        recipient_user_id, reward_type, milestone_months,
        source_store, source_transaction_id,
        source_entitlement_ids, currency_code, amount_minor,
        settlement_due_at, status, idempotency_key
      )
      select v_market.user_id, 'loyalty', v_milestone,
        v_loyalty.source_store, v_loyalty.source_transaction_id,
        v_loyalty.source_entitlement_ids,
        v_currency, v_amount,
        case when v_amount is null then null else
          v_loyalty.latest_period_end + make_interval(days => v_cfg.settlement_days)
        end,
        case when v_amount is null then 'pending_configuration' else 'pending' end,
        'loyalty:' || v_market.user_id::text || ':' || v_milestone::text
      from public.premium_subscription_entitlements e
      where e.user_id = v_market.user_id
        and e.store = v_loyalty.source_store
        and e.store_transaction_id = v_loyalty.source_transaction_id
      limit 1
      on conflict do nothing;
      if found then v_created := v_created + 1; end if;
    end loop;
  end loop;

  -- Resolve unconfigured claims after market/reward configuration is supplied.
  update public.subscription_reward_claims c set
    currency_code = r.currency_code,
    amount_minor = case c.reward_type
      when 'referral' then r.referral_reward_minor
      when 'loyalty' then case c.milestone_months
        when 3 then r.loyalty_3_month_minor when 6 then r.loyalty_6_month_minor
        when 12 then r.loyalty_12_month_minor when 24 then r.loyalty_24_month_minor
      end end,
    settlement_due_at = coalesce(c.settlement_due_at,
      c.created_at + make_interval(days => v_cfg.settlement_days)),
    status = case when case c.reward_type
      when 'referral' then r.referral_reward_minor
      when 'loyalty' then case c.milestone_months
        when 3 then r.loyalty_3_month_minor when 6 then r.loyalty_6_month_minor
        when 12 then r.loyalty_12_month_minor when 24 then r.loyalty_24_month_minor
      end end is null then 'pending_configuration' else 'pending' end,
    updated_at = now()
  from public.subscription_reward_user_markets m,
       public.subscription_reward_market_config r
  where c.status = 'pending_configuration'
    and m.user_id = c.recipient_user_id
    and r.market_code = m.market_code and r.enabled;

  -- A paid transaction refunded/revoked during settlement is ineligible.
  update public.subscription_reward_claims c set
    status = 'ineligible', updated_at = now()
  where c.status in ('pending', 'pending_configuration')
    and exists (
      select 1 from public.premium_subscription_entitlements e
      where e.id = any(c.source_entitlement_ids)
        and e.state in ('refunded', 'revoked')
    );

  -- Release only after the configured settlement window and re-check the
  -- source transaction immediately before append-only credit issuance.
  for v_claim in
    select c.* from public.subscription_reward_claims c
    where c.status = 'pending' and c.amount_minor > 0
      and c.currency_code is not null
      and c.settlement_due_at <= now()
    for update
  loop
    if exists (
      select 1 from public.premium_subscription_entitlements e
      where e.store = v_claim.source_store
        and e.store_transaction_id = v_claim.source_transaction_id
        and e.store_environment = 'production'
        and e.state in ('active', 'expired')
        and e.trial_started_at is null
    ) then
      insert into public.subscription_credit_ledger(
        user_id, currency_code, amount_minor, entry_type,
        reward_claim_id, idempotency_key, description
      ) values (
        v_claim.recipient_user_id, v_claim.currency_code, v_claim.amount_minor,
        case v_claim.reward_type when 'referral' then 'referral_credit'
          else 'loyalty_credit' end,
        v_claim.id, v_claim.idempotency_key,
        case v_claim.reward_type when 'referral' then 'Verified paid referral reward'
          else 'Completed paid subscription loyalty milestone' end
      ) on conflict (idempotency_key) do nothing;
      if found then v_issued := v_issued + 1; end if;
      update public.subscription_reward_claims set status = 'available', updated_at = now()
        where id = v_claim.id and status = 'pending';
      if v_claim.reward_type = 'referral' then
        update public.referral_attributions set status = 'reward_available', updated_at = now()
          where id = v_claim.referral_attribution_id;
      end if;
    else
      update public.subscription_reward_claims set status = 'ineligible', updated_at = now()
        where id = v_claim.id;
    end if;
  end loop;

  -- Reverse previously issued referral credit when the qualifying transaction
  -- is later refunded/revoked. A reversal is a new immutable ledger event.
  for v_claim in
    select c.* from public.subscription_reward_claims c
    where c.status = 'available'
      and exists (
        select 1 from public.premium_subscription_entitlements e
        where e.id = any(c.source_entitlement_ids)
          and e.state in ('refunded', 'revoked')
      )
    for update
  loop
    insert into public.subscription_credit_ledger(
      user_id, currency_code, amount_minor, entry_type,
      reward_claim_id, idempotency_key, description
    ) values (
      v_claim.recipient_user_id, v_claim.currency_code, -v_claim.amount_minor,
      'reversal', v_claim.id, 'reward-reversal:' || v_claim.id::text,
      'Reversal of refunded or revoked subscription reward'
    ) on conflict (idempotency_key) do nothing;
    update public.subscription_reward_claims set status = 'reversed', updated_at = now()
      where id = v_claim.id;
    if v_claim.reward_type = 'referral' then
      update public.referral_attributions set status = 'reversed', updated_at = now()
        where id = v_claim.referral_attribution_id;
    end if;
    if found then v_reversed := v_reversed + 1; end if;
  end loop;

  update public.referral_attributions a set status = case
    when exists (select 1 from public.subscription_reward_claims c
      where c.referral_attribution_id = a.id and c.status = 'available')
      then 'reward_available'
    when exists (select 1 from public.subscription_reward_claims c
      where c.referral_attribution_id = a.id and c.status = 'pending')
      then 'reward_pending'
    when exists (select 1 from public.premium_subscription_entitlements e
      where e.user_id = a.referred_user_id and e.store_environment = 'production'
        and e.state = 'active' and e.trial_started_at is null)
      then 'subscribed'
    when exists (select 1 from public.premium_subscription_entitlements e
      where e.user_id = a.referred_user_id and e.store_environment = 'production'
        and e.state = 'trialing') then 'trial_active'
    else a.status end,
    updated_at = now()
  where a.status not in ('reversed', 'ineligible');

  return jsonb_build_object(
    'processed', true, 'claims_created', v_created,
    'credits_issued', v_issued, 'credits_reversed', v_reversed
  );
end;
$$;
revoke all on function public.process_subscription_rewards()
  from public, anon, authenticated;
grant execute on function public.process_subscription_rewards() to service_role;

create or replace function public.set_subscription_reward_market(
  p_user_id uuid, p_market_code text, p_configuration_source text
) returns void language plpgsql security definer set search_path = '' as $$
begin
  if p_user_id is null or p_market_code not in ('UAE', 'PAKISTAN')
     or char_length(btrim(coalesce(p_configuration_source, ''))) not between 1 and 80
     or not exists (select 1 from public.subscription_reward_market_config r
       where r.market_code = p_market_code and r.enabled) then
    raise exception 'A valid trusted market configuration is required.' using errcode = '22023';
  end if;
  insert into public.subscription_reward_user_markets(user_id, market_code, configuration_source)
    values (p_user_id, p_market_code, p_configuration_source)
  on conflict (user_id) do update set market_code = excluded.market_code,
    configured_at = now(), configuration_source = excluded.configuration_source;
end;
$$;
revoke all on function public.set_subscription_reward_market(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.set_subscription_reward_market(uuid, text, text)
  to service_role;

create or replace function private.track_reward_eligibility()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.store_environment = 'production' and new.state = 'trialing' then
    update public.referral_attributions set status = 'trial_active', updated_at = now()
      where referred_user_id = new.user_id and status = 'registered';
  elsif new.store_environment = 'production' and new.state = 'active'
        and new.trial_started_at is null then
    update public.referral_attributions set status = 'subscribed', updated_at = now()
      where referred_user_id = new.user_id and status in ('registered', 'trial_active');
  elsif new.state in ('refunded', 'revoked') then
    update public.referral_attributions set status = 'ineligible', updated_at = now()
      where referred_user_id = new.user_id and status not in ('reversed', 'reward_available');
  end if;
  return new;
end;
$$;
revoke all on function private.track_reward_eligibility()
  from public, anon, authenticated, service_role;
create trigger subscription_reward_eligibility
  after insert or update of state, store_environment, trial_started_at
  on public.premium_subscription_entitlements
  for each row execute function private.track_reward_eligibility();

comment on table public.subscription_credit_ledger is
  'Append-only, integer-minor-unit subscription benefit credits. Never cash, transferable value, Points Mode balance, or Table Bank/T.';
comment on table public.subscription_credit_redemption_reservations is
  'Schema reserved for verified store-compliant offers. No current offer is enabled; credits must not be consumed until confirmation.';
comment on function public.process_subscription_rewards() is
  'Service-role-only processor. Requires explicit market mapping, program enablement, and settlement-day configuration; never grants Premium trial access.';

