-- Keep the complimentary PotIQ trial and native introductory offers distinct
-- so they cannot grant overlapping trial access on the same account. The two
-- offers remain independently eligible after the other active trial expires.

create or replace function private.enforce_premium_trial_claim()
returns trigger
language plpgsql
security definer
set search_path = public, private, pg_temp
as $$
declare
  prior_claim public.premium_trial_claims%rowtype;
begin
  if new.state <> 'trialing' then return new; end if;

  -- Serialize native store trial writes with the authenticated complimentary
  -- claim RPC, which uses the same account-scoped advisory lock. This closes
  -- the race where both independent trial systems could start concurrently.
  perform private.lock_account_premium_trial(new.user_id);

  if exists (
    select 1
    from public.account_premium_trial_ledger account_trial
    where account_trial.user_id = new.user_id
      and account_trial.started_at <= clock_timestamp()
      and account_trial.expires_at > clock_timestamp()
  ) then
    raise exception 'A native introductory trial cannot start during an active complimentary PotIQ trial.'
      using errcode = '23514';
  end if;

  select * into prior_claim
    from public.premium_trial_claims c
    where c.user_id = new.user_id for update;
  if found then
    if prior_claim.entitlement_id <> new.id or prior_claim.store <> new.store then
      raise exception 'A Premium trial has already been claimed for this account.'
        using errcode = '23505';
    end if;
    return new;
  end if;

  insert into public.premium_trial_claims(
    user_id, entitlement_id, store
  ) values (
    new.user_id, new.id, new.store
  );
  return new;
end;
$$;
revoke all on function private.enforce_premium_trial_claim()
  from public, anon, authenticated, service_role;

comment on function private.enforce_premium_trial_claim() is
  'Records one native introductory trial per PotIQ account and rejects a store trial while a complimentary PotIQ account trial is active. Both offers are serialized by the account-trial lock.';
