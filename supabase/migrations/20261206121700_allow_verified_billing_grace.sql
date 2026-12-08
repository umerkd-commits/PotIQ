-- Preserve Premium access only while a trusted store verifier confirms an
-- active billing grace period with a future server-provided expiry. Billing
-- retry without a verified grace period remains Free.

create or replace function private.premium_user_is_active(target_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select target_user is not null and exists (
    select 1
    from public.premium_subscription_entitlements e
    where e.user_id = target_user
      and e.state in ('trialing', 'active', 'grace_period')
      and e.verified_at <= now()
      and e.expires_at > now()
  );
$$;
revoke all on function private.premium_user_is_active(uuid)
  from public, anon, authenticated, service_role;

create or replace function public.my_premium_entitlement()
returns jsonb
language sql
stable
security definer
set search_path = public, private, pg_temp
as $$
  select case
    when auth.uid() is null then jsonb_build_object('state', 'unauthenticated', 'active', false)
    else coalesce(
      (
        select jsonb_build_object(
          'state', e.state,
          'plan', e.plan_key,
          'store', e.store,
          'expires_at', e.expires_at,
          'will_renew', e.will_renew,
          'active', e.state in ('trialing', 'active', 'grace_period')
            and e.verified_at <= now() and e.expires_at > now()
        )
        from public.premium_subscription_entitlements e
        where e.user_id = auth.uid()
        order by
          (e.state in ('trialing', 'active', 'grace_period')
            and e.verified_at <= now() and e.expires_at > now()) desc,
          e.expires_at desc,
          e.updated_at desc
        limit 1
      ),
      jsonb_build_object('state', 'none', 'active', false)
    )
  end;
$$;
revoke all on function public.my_premium_entitlement() from public, anon;
grant execute on function public.my_premium_entitlement() to authenticated;
