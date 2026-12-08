-- The existing native store trial guard inserts a child claim row. It must run
-- after the referenced entitlement row exists, otherwise the immediate FK
-- check fails for every first native introductory purchase.
drop trigger if exists premium_trial_claim_guard
  on public.premium_subscription_entitlements;

create trigger premium_trial_claim_guard
  after insert or update of state, store, user_id
  on public.premium_subscription_entitlements
  for each row execute function private.enforce_premium_trial_claim();
