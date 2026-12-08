-- The owner-approved UAE loyalty milestones are AED 5/10/15/25 at
-- 3/6/12/24 eligible paid months. Populate only the still-unconfigured seed
-- row; preserve any non-null operational configuration.
update public.subscription_reward_market_config
set loyalty_3_month_minor = 500,
    loyalty_6_month_minor = 1000,
    loyalty_12_month_minor = 1500,
    loyalty_24_month_minor = 2500,
    updated_at = now()
where market_code = 'UAE'
  and currency_code = 'AED'
  and loyalty_3_month_minor is null
  and loyalty_6_month_minor is null
  and loyalty_12_month_minor is null
  and loyalty_24_month_minor is null;
