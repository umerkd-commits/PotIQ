# Premium subscriptions: implementation and setup

PotIQ uses RevenueCat as the single native billing integration for Apple
StoreKit and Google Play Billing. The Flutter SDK handles store catalog,
localized pricing, purchase, restore, and subscription management. Premium is
granted only by the Supabase entitlement service after a webhook has been
verified and recorded.

## Implemented locally

- Weekly, monthly, and annual offers are read from the current RevenueCat
  offering. The app displays store-provided localized prices and terms.
- No Apple, Google Play, or RevenueCat introductory trial is configured or
  offered by the client. The sole free trial is PotIQ's server-issued
  complimentary account entitlement.
- PotIQ's complimentary account entitlement is a separate server-issued offer:
  10 days for an eligible account per the latest owner decision (supersedes
  older 14/21-day notes; server/migration alignment remains required before
  rollout).
  It does not collect payment details or initiate a store transaction. A
  account can claim this once; no native introductory trial follows it.
- The app binds RevenueCat to the authenticated PotIQ UUID. After a purchase or
  restore, it asks the `premium_billing` Edge Function to verify the active
  RevenueCat subscriber against the transaction previously received by the
  authenticated webhook. That client sync endpoint is read-only.
- The RevenueCat webhook validates product allowlists, store, transaction,
  lifecycle state and environment, and explicitly rejects native introductory
  trials. It writes
  through the service-role-only `apply_revenuecat_premium_event` RPC. Duplicate
  events are idempotent, and stale event timestamps cannot replace newer
  entitlement state.
- App access remains based on `my_premium_entitlement()` and backend Premium
  gates. A native purchase callback or local SDK entitlement cannot grant
  access. Restore follows the same server verification path.
- Migrations `20261206121900_premium_store_verification.sql`,
  `20261207100300_store_specific_premium_trial_windows.sql`, and
  `20261208100000_disable_native_introductory_trials.sql` extend the
  entitlement ledger, with the latest migration disabling native introductory
  entitlements. They are source changes until applied; no hosted migration was
  applied.

## Required configuration before store testing

1. In RevenueCat, connect the existing App Store Connect and Google Play apps.
   Create weekly, monthly, and annual store products, map them into an offering,
   and map the products to one Premium entitlement.
2. Do not configure native introductory trials. Paid billing starts only after
   an explicit Apple/Google store purchase.
3. Configure the RevenueCat webhook to call the `premium_billing` Supabase Edge
   Function with its shared authorization value. Configure the Apple and
   Google server notifications through RevenueCat as required by its dashboard.
4. Supply client public keys as build defines (public SDK keys only):
   `POTIQ_REVENUECAT_IOS_PUBLIC_KEY` and
   `POTIQ_REVENUECAT_ANDROID_PUBLIC_KEY`.
5. Store the following only in the Supabase Edge Function secret store:
   `REVENUECAT_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`,
   `REVENUECAT_PREMIUM_ENTITLEMENT_ID`, `REVENUECAT_WEEKLY_PRODUCT_IDS`,
   `REVENUECAT_MONTHLY_PRODUCT_IDS`, `REVENUECAT_ANNUAL_PRODUCT_IDS`, and
   `POTIQ_ALLOW_SANDBOX_ENTITLEMENTS`. Keep the RevenueCat API key and webhook
   authorization secret out of the client, Git, and chat. Sandbox entitlements
   must remain disabled outside isolated testing.
6. The `premium_billing` Edge Function has Supabase gateway JWT verification
   disabled so RevenueCat can reach the webhook. The function authenticates
   webhook calls with the configured shared secret; client sync authenticates
   the bearer session by resolving it through Supabase Auth. Do not weaken those
   checks or expose the service-role key.

No production keys, products, prices, successful purchases, or store status are
assumed configured. Local Flutter tests and iOS simulator/Android debug builds
pass. Real trial, purchase, renewal, cancellation, expiry, restore, refund,
revocation, and cross-device entitlement behavior still require Apple/Google
sandbox testing after the external setup above.
