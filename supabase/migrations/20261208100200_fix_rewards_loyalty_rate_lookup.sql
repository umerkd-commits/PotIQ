-- Forward-only repair for loyalty progress reading a nonexistent generic
-- amount column instead of the configured per-milestone reward amount.
-- This replaces only the account-scoped read function; it does not alter
-- reward ledger data, balances, or eligibility.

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
            and (
              market.market_code is null
              or case milestone.months
                when 3 then reward.loyalty_3_month_minor
                when 6 then reward.loyalty_6_month_minor
                when 12 then reward.loyalty_12_month_minor
                when 24 then reward.loyalty_24_month_minor
              end is null
            )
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
