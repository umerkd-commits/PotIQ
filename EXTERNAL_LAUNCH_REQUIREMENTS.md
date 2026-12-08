# PotIQ External Launch Requirements

Updated: 2026-12-08

## Current owner decisions superseding older trial notes (2026-12-08)

- The internal PotIQ complimentary Premium trial is 10 days. Earlier 14/21-day references in historical sections are superseded. Server/migration implementation must be aligned and verified before hosted rollout; do not claim 10 days is active until server-authoritative verification passes.
- Quick Scoring is Free-tier functionality, including after Premium expiry. No Premium entitlement should be required for this scoring method.
- 8-Ball and 9-Ball Pool are deferred from initial release and must remain hidden.

## 2026-12-08 launch update — signing, splash, and beta isolation

- **Apple signing:** Owner-confirmed successful release IPA export with Team ID `4252M7VHJ4`, bundle ID `com.cueiq.cueiqMobile`, version `1.0.0 (1)`, archive 212.2 MB, and IPA 30.6 MB. The signing blocker is resolved. The artifact was not uploaded or submitted; this status supersedes earlier entries claiming there was no signing identity/archive.
- **Native splash:** PotIQ eye branding now replaces the default iOS/Android launch placeholder. Local iOS simulator and Android debug builds pass with the native resources. Physical-device appearance remains to be checked.
- **Hosted beta target:** Read-only Supabase Dashboard inspection still shows `potiq-beta` with selected branch `main PRODUCTION`; isolation is unconfirmed. No hosted changes may be made until the owner confirms the intended isolated beta project/branch or identifies a separate project.
- **Client build config:** `beta_env.json` is not present. Existing local configuration files point to local/emulator Supabase. They are for development only. Create a distinct ignored beta config containing the isolated hosted HTTPS URL, public anon/publishable key, and existing iOS/Android RevenueCat public SDK keys; never include a service-role or webhook secret. Build external beta artifacts with only that file.
- **Google Play:** Play Console setup remains deferred until the owner confirms account activation and does not block iOS TestFlight.

## 2026-12-08 verified configuration checkpoint

- **Apple catalog:** Existing Apple app and three subscription products were verified. Approved weekly/monthly/annual prices are now configured for the 11 approved markets and read back through App Store Connect; details are in PRODUCT_REQUIREMENTS.md. Apple products still report MISSING_METADATA. The previous monthly product’s broader territory configuration was preserved, including EU and China; it must be restricted by an Account Holder before distribution.
- **Territory restriction:** Weekly and annual Apple products are configured only for the 11 approved markets, with automatic new-territory availability disabled. The pre-existing monthly product remains available in its previous broader territory set, including EU and China. The available App Store Connect API key is App Manager; Apple requires the Account Holder to remove subscription countries/regions. Do not distribute until the Account Holder restricts and verifies monthly availability. Mainland China remains deferred for compliance review and must also be removed from monthly availability.
- **Agreements:** Paid Apps Agreement/banking status could not be read with the current App Manager API key. Apple documents Account Holder/Admin/Finance access for agreement status, and the Account Holder must accept the Paid Apps Agreement. Treat agreement and banking as unverified until a qualified role reads them in App Store Connect.
- **RevenueCat:** The owner re-authorized the CLI for all projects. The authenticated existing PotIQ project, entitlement, current offering, weekly/monthly/annual package mappings, and Apple catalog state were verified. The approved Apple price plan was applied and read back. The Flutter app uses a custom paywall; the RevenueCat offering intentionally has no hosted paywall. Webhook secrets, Apple/Google sandbox purchase lifecycle, and Google Play app/product setup remain unverified.
- **Hosted Supabase:** The local Supabase CLI has no hosted access token. A dashboard tab was later inspected read-only: it identifies a project named `potiq-beta` but shows the selected branch as `main PRODUCTION`. No data or configuration was changed. Confirm that this is the isolated beta environment before any hosted setup or migration work.
- **Rewards verification:** Local authenticated `my_subscription_rewards()` returned HTTP 200 and the current response contract. The empty-state UI was visibly verified on simulator for an existing local QA account. The account has no reward ledger data; populated and error states remain supported by automated tests. No hosted Rewards migration was applied.

## 2026-12-08 beta-preparation closeout

- **Apple agreements and payouts:** Read-only App Store Connect UI verification showed the Paid Apps Agreement active, the configured bank account active, and both listed tax forms active. This corrects the earlier API-only status above, which was limited by the App Manager key. Do not include account or banking details in project files.
- **Apple monthly territory action (Account Holder required):** In App Store Connect, open **Apps → PotIQ → Monetization → Subscriptions → PotIQ Premium group → Monthly → Availability → Edit**. Deselect every country/region except the approved 11: UAE, Pakistan, United Kingdom, India, Thailand, Malaysia, Hong Kong, Saudi Arabia, Qatar, Oman, and Singapore; keep future-territory auto-availability off, choose **Done**, then **Save**. Verify the resulting list before distribution. Apple says removing regions can affect existing subscribers, so review current subscriber impact first. The existing China and EU exposure remains until this owner action is completed.
- **Google Play:** Developer account activation is pending owner confirmation. No Play Console configuration is to be started before that confirmation. It does not block the iOS TestFlight track.
- **Local artifacts:** `cueiq_mobile/build/app/outputs/flutter-apk/app-debug.apk` is a locally installable debug APK built with the ignored Android emulator config; it is not a release-signed or Play-ready artifact. An iOS simulator run succeeded and an unsigned `Runner.xcarchive` exists. No valid Apple signing identities are installed, so this is not a TestFlight-uploadable archive. No build was uploaded.
- **RevenueCat/store verification:** Existing PotIQ product mappings/prices and INR 249 weekly, INR 599 monthly, INR 3,499 annual were read back. The iOS app loaded the real monthly App Store offer in the current simulator storefront. No purchase, restore transaction, renewal, cancellation, expiry, refund, entitlement-webhook round trip, or sandbox cross-device test occurred. Weekly/annual did not appear in the current storefront. The current screenshot state showed an already-active, non-renewing local/test entitlement and only the monthly offer; it is not suitable as a clean review screenshot. Review readiness has not been re-read since the localization/review-note update; the missing screenshots remain a known gap.
- **Review metadata/screenshots:** English (U.S.) display names, descriptions, and reviewer navigation notes have been saved for all three existing Apple products. The review screenshot fields remain empty. Genuine screenshots require the paywall displayed with the real StoreKit catalog in an approved storefront (weekly/monthly/annual), then uploaded to each existing Apple product. Do not submit until this and the territory restriction are complete.
- **Hosted beta:** Local Supabase containers are healthy. The hosted dashboard was viewed read-only to inspect project identity and Data API status; no database data, configuration changes, migrations, or service credentials were accessed. Hosted URL/public anon key, isolation confirmation, reviewed migration deployment, Edge Function secrets/deployment and hosted QA identities remain external beta setup.
- **Hosted project identity:** The signed-in dashboard has a project named `potiq-beta`, but its selected branch is labeled `main PRODUCTION`. I made no changes there because the label conflicts with the requirement to restrict work to an isolated beta target. The owner must confirm whether this is a genuinely separate non-production project or provide the intended beta project. No database contents, users, histories, entitlements, or credentials were inspected or modified.
- **Points Mode:** Its club-bill algorithm allocates only actual expenses from negative monetary balances; positive and zero balances and Table Bank are excluded, and no automated payment or transfer exists. Departing-player balances are retained for ledger zero-sum accounting only. UI wording now states these are closed accounting balances and no payment is processed.

## Private beta preparation checkpoint — 2026-12-07

- The isolated local database contains 41 repository migrations through `20261207101300_restore_subscription_credit_history.sql`. No hosted Supabase project was contacted. See [`PRIVATE_BETA_RUNBOOK.md`](PRIVATE_BETA_RUNBOOK.md) for the ordered migration list and approval-gated beta deployment procedure.
- A second local QA account was authenticated and given the local server-claimed complimentary trial. Credentials are stored only in ignored `cueiq_mobile/local_test_accounts.json`; no credential value is documented here. The previously existing local Premium entitlement remains unchanged.
- A placeholder beta client config is available at `cueiq_mobile/beta_env.example.json`. It contains no real project values or credentials.
- Android camera permission is declared, and release signing has been prepared to require the ignored upload-key properties rather than falling back to a debug key. No store artifact was uploaded.
- Simulator window automation remained unavailable. UI checks for shared-history navigation and stale-snapshot protection remain manual; exact steps are in the beta runbook.

This inventory separates implementation work from access or configuration outside this repository. Status distinguishes owner-reported arrangements from configuration verified in code or external dashboards. The owner has confirmed existing UAE company/trade registration, solo ownership, business banking and tax arrangements, Apple Developer and Google Play arrangements, and the `www.potiq.ae` domain, website and email. This does not establish that app records, products, signing, callbacks, webhooks, legal pages or test tracks are configured. No credentials or secret files were opened.

## Status key

- **Not verified**: no safe evidence in this checkout establishes that it exists or is configured.
- **Not present**: the corresponding client/backend implementation or configuration was not found locally.
- **Needed before external testing**: local development can continue, but a real account/device integration test cannot be completed without it.
- **Needed before submission**: implementation and local tests can continue; store submission/review cannot.

## Supabase, authentication and live services

### 1. Supabase development and production projects

- **Required:** Separate non-production and production Supabase projects, with Auth, Postgres, Realtime, and Edge Functions available for the launch architecture.
- **Why:** Hosted use requires the shared canonical match/event services, social/privacy operations, subscription verification, and authoritative entitlement checks.
- **When:** A development project is needed before backend integration tests; production configuration is needed before external testing and store release. Client/domain implementation can continue without access.
- **Where:** Supabase Dashboard project settings; SQL editor or the approved migration workflow; Auth, Realtime, and Edge Functions settings.
- **Exact access/configuration:** Project URL and public anon/publishable key for a private local `cueiq_mobile/env.json` or equivalent build configuration; developer access to inspect schema, configure Auth/Realtime, deploy approved functions, and test RLS. Never place a service-role key in Flutter or Git. Server-only keys belong in the Supabase function secret store.
- **Development without it:** Yes for local game engines, UI, unit tests, and offline persistence; no for hosted RLS, Realtime, QR joining, store verification, or cross-device tests.
- **Current status:** **Local integration verified; hosted setup not verified.** All 41 repository migrations through `20261207101300` are applied to the isolated local database only. Authenticated Edge Function and app Realtime paths have local multi-account coverage across all six supported live modes. Friends/privacy, Premium entitlement boundaries, multimode activity, verified rankings, and account-deletion processing are also present locally. No hosted project was contacted; its migration state, Realtime, secrets, and functions remain unverified.

### 2. Supabase migration application and Realtime publication

- **Required:** Review and apply approved additive schema changes to a development project, enable Realtime for the relevant match/event tables, then promote reviewed changes to production.
- **Why:** Match membership, roles, events, idempotency, ordering, social relationships, privacy, entitlements, and server-enforced scoring need database structures and policies. Merely checking in SQL does not configure the hosted project.
- **When:** Development application is needed before hosted integration tests; production application is needed before external testing against production and launch.
- **Where:** Supabase migration tooling/SQL editor and Realtime publication settings for the selected project.
- **Exact access/configuration:** Confirmed target project/environment, migration operator access, current schema/version state, and permission to apply each reviewed migration. No production migration should be first-run or applied destructively.
- **Development without it:** Yes for writing and locally testing migrations; no for hosted feature verification.
- **Current status:** **Local-only application verified; hosted status unknown.** Migrations `20261202180000` through `20261207101300` (41 files) are applied to the isolated local database. No hosted migration or backend setting was touched. Hosted changes still require review and explicit approval.

### 3. Auth email delivery, recovery and callback configuration

- **Required:** Production email delivery (custom SMTP or an approved provider), verified sender domain, confirmation/recovery templates, and correct redirect allow-list.
- **Why:** The app supports email/password registration, sign-in, confirmation callbacks, and client-side password recovery. Reliable registration and recovery require production delivery and verified redirects.
- **When:** Recovery code can be developed locally; verified delivery is needed before external user testing and submission.
- **Where:** Supabase Auth > SMTP/email templates and URL configuration; DNS at the `potiq.ae` domain provider; app callback configuration in iOS/Android and Flutter.
- **Exact access/configuration:** SMTP host, port, username, password/API credential, sender name/address; SPF/DKIM (and DMARC policy) DNS records from the email provider; approved Site URL and redirect URI list including the existing `potiq://login-callback` callback, plus any HTTPS callback selected for production. Keep SMTP credentials in Supabase settings, not source control.
- **Development without it:** Yes, using local auth fakes and existing callback tests; hosted confirmation/recovery delivery cannot be verified.
- **Current status:** **Client flow implemented; delivery not verified.** Recovery request, verified recovery callback state, and password update are implemented and widget-tested. A custom callback is implemented locally; no SMTP provider or hosted Auth settings were inspected.

### 4. Public domain and HTTPS links

- **Required:** Control of `potiq.ae`, working HTTPS hosting for support/legal pages, and verified app links if HTTPS links or QR invitations are used.
- **Why:** Store listings need public support/privacy destinations; secure QR joining and account confirmation links should be recognizable and associated with PotIQ.
- **When:** Basic development can continue; domain configuration is needed before external invitations, production email callbacks, and store submission.
- **Where:** Domain registrar/DNS and HTTPS hosting; iOS Associated Domains and Apple App Site Association; Android App Links and `assetlinks.json`; Supabase Auth redirect settings.
- **Exact access/configuration:** DNS edit access, hosting/release access for `potiq.ae`, HTTPS origin/path decisions, Apple Team ID and iOS bundle ID association, Android application ID and signing certificate SHA-256 fingerprints. Do not publish match tokens in domain configuration.
- **Development without it:** Yes with the current custom URI scheme and local QR/deep-link tests; production verified links cannot be completed.
- **Current status:** **Owner-confirmed domain/site/email; production association not verified.** The owner confirmed `www.potiq.ae`, website and email arrangements. DNS, HTTPS support/legal paths, iOS/Android verified-link association files and callback allow-lists have not been checked.

### 5. Server-side secret management

- **Required:** A secure, owner-controlled process for Supabase function secrets and store-verification credentials.
- **Why:** Scoring authority, QR token hashing, manager handover, privacy, and subscription verification cannot safely rely on client-supplied authority. The service-role key bypasses RLS and must never enter the app.
- **When:** Needed when deploying backend functions and before hosted security/payment verification; local implementation can continue using test doubles/local Supabase.
- **Where:** Supabase Edge Function secrets or a dedicated server secret manager; never `pubspec`, Flutter defines, app assets, GitHub, or `env.json`.
- **Exact access/configuration:** Project owner/developer access to set and rotate function secrets; only the specific provider credentials needed by the chosen integration. Never paste secret values into chat or commit them.
- **Development without it:** Yes for server code and local tests; no for production verification.
- **Current status:** **Not configured/verified.** No service secret was accessed or printed.

## Apple App Store and iOS

### 6. Apple Developer and App Store Connect access

- **Required:** Active Apple Developer Program membership and an App Store Connect app record associated with the existing iOS bundle identifier.
- **Why:** Signing, device distribution/TestFlight, in-app purchases, store metadata and review depend on Apple-owned app configuration.
- **When:** iOS code/build work can continue; needed for signed device distribution, sandbox purchase validation, and submission.
- **Where:** Apple Developer account and App Store Connect.
- **Exact access/configuration:** Account holder/admin access or a least-privilege App Manager/Developer role; app record for the existing bundle ID `com.cueiq.cueiqMobile` (inspect before changing); signing team, certificates/profiles or automatic signing; TestFlight groups and tester invitations.
- **Development without it:** Yes for simulator/build-independent Flutter tests; no for TestFlight and store transaction verification.
- **Current status:** **Apple signing/build resolved by owner report; TestFlight distribution still pending.** The owner reports a successful signed release archive and IPA export for the existing Team ID/bundle/version. No upload or TestFlight processing was performed. App Store Connect build state, tester groups, invitations, subscription review screenshots, sandbox lifecycle, monthly territory restriction, and hosted beta configuration remain outstanding.

### 7. Apple subscription products and commercial agreements

- **Required:** Weekly, monthly and annual auto-renewable subscription products, localized prices, and accepted Apple paid-app agreements with banking/tax information. Do not configure native introductory trials. PotIQ's separate server-authoritative complimentary trial is 14 days (or 21 days with trusted referral eligibility), without payment authorization or automatic billing.
- **Why:** Premium is a launch requirement. Store purchase begins only when the user explicitly confirms a paid plan. The store supplies actual localized prices and billing terms; PotIQ's non-renewing complimentary entitlement is separate.
- **When:** Paywall and purchase code can be developed with product fakes; real sandbox tests need products and sandbox configuration; public release needs complete agreements and product review.
- **Where:** App Store Connect > Agreements, Tax and Banking; In-App Purchases/Subscriptions; StoreKit configuration for local tests.
- **Exact access/configuration:** Product identifiers, subscription group, weekly/monthly/annual periods, localization, regional price tiers, review metadata, paid-app agreement, bank/tax details, and sandbox tester accounts. Approved pricing targets and allowed price-tier tolerance are in `PRODUCT_REQUIREMENTS.md`; no native introductory offers should be configured. Store-returned prices must be displayed in-app.
- **Development without it:** Yes for UI and entitlement interfaces; no for a real trial/purchase/restore lifecycle test.
- **Current status:** **Native purchase code implemented; Apple catalog prices and RevenueCat product/entitlement mappings configured, but store verification remains pending.** Flutter uses RevenueCat native StoreKit/Play Billing packages for localized weekly/monthly/annual offers, purchase, restore, and management, without native trial eligibility. The separate complimentary 14/21-day account trial is implemented through an authenticated server RPC and has been verified only against local Supabase. Read-only App Store Connect UI showed the Paid Apps Agreement, bank setup, and listed tax forms active. Apple subscription descriptions and reviewer guidance are saved, but screenshots are still absent; real Apple sandbox purchase/lifecycle tests, Google Play product configuration (deferred until activation), webhook secrets, and isolated hosted beta verification remain pending.

### 8. Apple server purchase verification and notifications

- **Required:** Server-side App Store transaction verification and verified subscription lifecycle notifications.
- **Why:** Supabase must be authoritative for Premium; client booleans and device time are not proof of purchase or trial eligibility.
- **When:** Backend and client work can be implemented with fixtures; sandbox end-to-end testing needs the Apple integration; launch needs production notifications and credentials.
- **Where:** App Store Connect subscription products and server-notification configuration; RevenueCat project webhook integration; Supabase `premium_billing` Edge Function.
- **Exact access/configuration:** The existing App Store app, subscription group, products, and RevenueCat entitlement/package mappings are connected. Configure Apple server notifications to RevenueCat as instructed by its dashboard, and set the RevenueCat webhook URL/auth value. Do not configure Apple introductory offers. RevenueCat server API and webhook credentials belong only in Supabase function secrets; no App Store private API key is currently required by the app's chosen RevenueCat verification path.
- **Development without it:** Yes for signature-verification test fixtures and webhook handlers; no for verified Apple entitlement tests.
- **Current status:** **RevenueCat-backed verification code implemented; external configuration pending.** Migration `20261206121900` adds an idempotent event ledger; `20261208100000` blocks native introductory trial entitlements while preserving account trials. A shared-secret RevenueCat webhook validates allowlisted products, store state and lifecycle transitions; authenticated sync independently checks the RevenueCat subscriber against the transaction recorded by the webhook. The client can never write entitlement status. Paid store transactions have local Deno coverage but have not been tested with Apple/Google purchases or deployed secrets.

## Google Play and Android

### 9. Google Play developer account and Android signing

- **Required:** Active Google Play Console developer account, app listing, application signing setup, and test/release tracks.
- **Why:** Play Billing, internal/closed testing, store metadata, policy disclosures and publication require Play Console configuration.
- **When:** Android code/build work can continue; needed for licensed billing tests, Play-distributed external testing and submission.
- **Where:** Google Play Console and Android signing/build configuration.
- **Exact access/configuration:** Owner/admin or least-privilege release/testing access; app record for the existing application ID `com.cueiq.cueiq_mobile` (inspect before changing); Play App Signing choice/upload key, internal/closed test tracks and tester emails.
- **Development without it:** Yes for Flutter tests and local APK builds; no for Play Billing and Play-track tests.
- **Current status:** **Owner-confirmed Google Play arrangements; project readiness not verified.** No Play Console app record, signing ownership or test track was inspected. The Android debug APK now builds locally; release signing, Play App Signing, tracks and billing remain unverified.

### 10. Google Play subscription products and billing profile

- **Required:** Weekly/monthly/annual subscription products, regional prices and a configured billing/payment profile. Do not create a Google Play introductory trial.
- **Why:** Play must report the offer, localized price, eligibility and transaction state used by the paywall and entitlement verifier.
- **When:** UI and billing interfaces can be built with fakes; real sandbox-like purchase testing and launch require Play products and license testers.
- **Where:** Google Play Console > Monetize > Products/Subscriptions, payments profile and license testing.
- **Exact access/configuration:** Product/base-plan identifiers, weekly/monthly/annual billing periods, regional prices, payments profile and license tester accounts. Approved targets are in `PRODUCT_REQUIREMENTS.md`; store prices must be set in Play Console and localized values must come from the store.
- **Development without it:** Yes for local client and server tests; no for actual Play purchase/restore/expiry tests.
- **Current status:** **RevenueCat Android purchase adapter implemented; Play products and test account configuration pending.** The adapter consumes store-localized prices and selects only paid base plans. Store products, base plans, regional prices, license testers, and Play Console setup remain unverified.

### 11. Google Play server verification and notifications

- **Required:** Connect Google Play to the chosen RevenueCat verification service and configure its subscription lifecycle delivery.
- **Why:** Prevent client-forged entitlements and synchronize renewals, cancellation, expiry, refunds and revocation across devices.
- **When:** Integration code can be developed with fixtures; external sandbox verification and launch need the Google-side service configuration.
- **Where:** Google Play Console subscription products, RevenueCat's Google Play app integration, and the Supabase `premium_billing` webhook.
- **Exact access/configuration:** Link the existing Play app to RevenueCat using its documented Play Console integration, configure Google-managed subscription base plans/offers and license testers, map product IDs, and direct RevenueCat lifecycle events to the Supabase webhook. RevenueCat is the only server verification path; do not add parallel Android Publisher credentials or RTDN processing.
- **Development without it:** Yes for mocked signature/event tests; no for production-verification tests.
- **Current status:** **RevenueCat is the single server-verification path for both stores.** Do not add a parallel Android Publisher/RTDN implementation unless RevenueCat is formally replaced. Google Play must be connected in RevenueCat, with the products configured and lifecycle webhooks delivered to the Supabase function.

### 12. Native billing integration architecture

- **Required:** Native Apple App Store and Google Play subscription flows with one authoritative server entitlement path and verified store lifecycle events.
- **Why:** PotIQ must display store-localized offers and preserve one cross-device entitlement through trial activation, renewal, cancellation, expiry, refund and revocation.
- **When:** The app's purchase/entitlement interfaces and deterministic local tests can proceed now; sandbox end-to-end tests require store products and server credentials.
- **Where:** RevenueCat project and Apple/Google store consoles; RevenueCat webhook endpoint is the Supabase `premium_billing` Edge Function.
- **Exact access/configuration:** RevenueCat iOS and Android public SDK keys as build defines `POTIQ_REVENUECAT_IOS_PUBLIC_KEY` and `POTIQ_REVENUECAT_ANDROID_PUBLIC_KEY`; store product identifiers for weekly/monthly/annual plans; an offering and Premium entitlement mapping; RevenueCat server API key, webhook authorization secret, entitlement ID, per-period product ID lists, and explicit sandbox-entitlement setting in Supabase Edge Function secrets. Keep the server API key and webhook secret out of the app, Git, and chat. Configure no native introductory offers.
- **Development without it:** Yes for fail-closed UI, product abstractions and tests; no for real purchase, trial, restore, refund/revocation or cross-device sandbox verification.
- **Current status:** **Native billing code is implemented and fails closed; store/project setup is not verified.** RevenueCat purchase/restore, localized product catalog, trial eligibility, verified webhook lifecycle and server sync are implemented and locally tested. No real purchases or store transactions were made. RevenueCat account/products, platform keys, webhook secrets and hosted function deployment remain external dependencies. Local iOS simulator and Android debug builds pass.

## Legal, support and listing materials

### 13. Privacy policy, terms and data-retention decisions

- **Required:** Owner-approved privacy policy, terms/subscription terms, data retention and deletion disclosures, and jurisdictionally appropriate review.
- **Why:** PotIQ processes account identity, match/event history, financial game balances, friendships and potentially visibility preferences; stores require accurate disclosures and users need clear deletion/retention terms.
- **When:** Development can continue with safe defaults and tests; policy pages must be available before external user onboarding/store submission.
- **Where:** Public HTTPS pages on the PotIQ domain; linked in app and App Store/Play listing. Legal review is outside the repository.
- **Exact access/configuration:** Owner-provided business/legal entity and contact details, data collected/retained/shared, deletion/backup retention process, subscription cancellation/refund terms, privacy-policy URL and terms URL; legal review/approval. Do not fabricate policy approvals or publish legal text as approved.
- **Development without it:** Yes; store submission and production-facing privacy commitments cannot be finalized.
- **Current status:** **Not found locally; legal approval not asserted.** No privacy-policy or terms document/URL was identified in the local project tree. The owner has deferred trademark work; trademark registration is not treated as a development blocker or launch requirement here.

### 14. Support contact and account deletion operations

- **Required:** Monitored support email/contact URL and a functioning account/data deletion process with documented retention exceptions.
- **Why:** Users need support for authentication, match data, friendships, billing and privacy requests; stores expect a support destination and account lifecycle handling.
- **When:** Deletion implementation can proceed locally; published contact and deletion behavior are needed before public release.
- **Where:** `potiq.ae` support page/email and in-app account settings; operational request inbox and Supabase deletion workflow.
- **Exact access/configuration:** Owner-selected support address, mail/domain access, deletion policy, identity-verification procedure and retention/legal exceptions; approval of the user-facing workflow.
- **Development without it:** Yes for implementing a request flow and deletion backend; no for closing real support/deletion requests.
- **Current status:** **Local purge implemented; irreversible server processing held pending approved retention policy.** The app can remove recognized account-scoped match snapshots, backups, temporary files, and account-prefixed preferences from the current device after explicit confirmation. The server processor holds records with personal archives or retained match/subscription references as `policy_hold`; it does not delete or anonymize them. Forward-only migrations through `20261207101300` are applied only locally, and deletion preflight is covered by pgTAP. A secure `ACCOUNT_DELETION_PROCESSOR_TOKEN`, trusted schedule, and owner-approved retention/anonymization decision are required before any server processing. No hosted account was accessed or deleted. Device-local data on other devices is outside a current-device purge and must be separately removed there. Support contact remains unverified.

### 15. Store listing and external-test materials

- **Required:** Accurate description, screenshots, keywords/categories, age-rating responses, privacy/data-safety disclosures, review notes and test instructions.
- **Why:** External testing and submission require human-reviewed store metadata and honest feature disclosures.
- **When:** Can be prepared while engineering continues; final assets and declarations are needed before TestFlight/Play release tracks and submission.
- **Where:** App Store Connect and Play Console; screenshots captured from verified app builds.
- **Exact access/configuration:** Store listing editor access, approved brand copy/translations, screenshots for supported device sizes, feature availability, support/privacy/terms URLs, rating questionnaire answers and review/test account plan.
- **Development without it:** Yes; store review submission cannot be completed.
- **Current status:** **Not prepared/verified.** No store listing materials were found or accessed.

## External testing and device access

### 16. Physical iOS and Android devices and test accounts

- **Required:** At least one current iPhone and one Android device, separate authenticated test accounts, and enough devices/accounts to test shared matches, roles and handover.
- **Why:** Widget tests cannot verify audible playback, platform lifecycle, store billing, deep links, realtime delivery or multi-scorer concurrency across devices.
- **When:** Local code can continue; physical and cross-device validation is required before external testing and release claims.
- **Where:** Owner/tester devices; TestFlight and Play internal/closed tracks for distributed builds; dedicated non-production Supabase test users.
- **Exact access/configuration:** Devices on supported OS versions; at least two accounts for a live match, four for Doubles, up to 12 for Points Mode acceptance, multiple scorer accounts, one view-only account, and a creator/scorer disconnect scenario. Use test identities and never share passwords in project documents.
- **Development without it:** Yes for unit/widget tests; no for physical audio and real cross-device/network/security acceptance.
- **Current status:** **Not performed/verified.** No physical-device or multi-device test result is recorded for this phase.

### 17. Physical audio verification

- **Required:** A physical iPhone and Android device with the test build installed and audio output available.
- **Why:** Automated tests verify asset packaging and preferences, not that cues are audible, correctly mixed, non-duplicated or correctly stopped by the OS lifecycle.
- **When:** Needed before claiming Shootout audio complete; development continues without it.
- **Where:** iOS and Android devices using a debug or internal-test build.
- **Exact access/configuration:** Installable build, device volume/audio route, test match, and checklist for music/effects/mute/volume/countdown/background/resume/end/disposal.
- **Development without it:** Yes; actual audible behavior remains unverified.
- **Current status:** **Pending.**

## Local build and release environment

### 18. Android and iOS build toolchains and signing

- **Required:** Stable Flutter/Dart, Android SDK/NDK/JDK/Gradle-compatible environment, macOS/Xcode for iOS, and store signing configuration.
- **Why:** CI/tests do not produce a signed release artifact; the prior Android debug Gradle task stalled, and no iOS/release build is verified.
- **When:** Code and unit tests can continue; debug builds are needed for device tests and signed release builds are needed for store tracks.
- **Where:** Developer/CI host toolchain, Android Studio/SDK manager, Xcode and Apple signing settings; secrets in the CI secret manager.
- **Exact access/configuration:** Compatible Flutter SDK and Android build tools, a protected Android upload key and release signing config (the current Gradle `release` build type signs with the debug key), Xcode version and Apple team/provisioning, store app identifiers, CI signing credentials if CI is used. Preserve existing app IDs unless a reviewed migration plan says otherwise.
- **Development without it:** Yes for pure Dart/UI work and tests; no for validating store-ready artifacts.
- **Current status:** **iOS release signing/export owner-verified; local native builds verified.** The owner reports a successful iOS release IPA export. This checkpoint independently passed an iOS simulator no-code-sign build and Android debug APK build after the PotIQ launch branding change. The Android debug build is locally installable, not Play-ready; Play Console remains intentionally deferred. No beta build was produced because the hosted beta endpoint/key file is absent and the currently visible Supabase branch is labeled `main PRODUCTION`.

## Consolidated readiness checklist

### Development completed

- [x] Existing Flutter/Supabase project and modes retained; no new repository or replacement architecture.
- [x] Shootout audio adapter, original synthesized WAV assets, persisted controls and focused tests added in the current worktree.
- [x] Client-side password recovery request and verified recovery callback flow implemented and covered by widget tests; hosted email delivery remains unverified.
- [x] Pre-launch plan/progress/decision documents created and current baseline recorded.
- [x] Forty-one Supabase migrations applied and validated against an isolated Docker database only; no hosted backend was contacted or changed. PostgreSQL/RLS/function smoke test is rollback-only; schema lint is clean.
- [x] Latest prior verification (2026-12-07): full Flutter suite 396 passed, 2 skipped (credential-gated hosted Supabase round-trips); analyzer clean; latest live-match Deno suite 72 passed; 90 pgTAP assertions passed; rollback-only PostgreSQL smoke passed. iOS simulator and Android debug builds passed before this beta-preparation round. Local validation does not substitute for hosted/device/store verification.

### Development blocked by external access

- [ ] Hosted Supabase RLS, Realtime, migration state, Edge Functions, server-side roles/handover, privacy and subscription verification cannot be tested until a non-production project and scoped admin/developer access are available.
- [x] Local trusted reducers, event persistence, gameplay screens, QR joining, roles, concurrency, handover, timers, undo/reconnect and completed history are integrated and passed authenticated local HTTP/Flutter Realtime smokes. Physical multi-device and hosted project behavior remain unverified.
- [ ] RevenueCat store verification/webhooks cannot be verified until the RevenueCat project, Apple/Google products, keys and webhook secrets are configured.

### User configuration required

- [ ] Provide/confirm private local Supabase development configuration (project URL and public client key) without putting it in chat or Git.
- [ ] Select the development/production Supabase projects and authorized migration/deployment operator.
- [ ] Configure SMTP sender and `potiq.ae` DNS records for auth email; select the production callback/link URLs.
- [ ] Configure the chosen RevenueCat project, App Store/Google Play store connections, weekly/monthly/annual product mapping, Premium entitlement, and required store notifications.
- [ ] Add RevenueCat public SDK keys as local/CI build defines. Add RevenueCat API key, webhook authorization secret, entitlement ID, per-period product ID lists, and sandbox policy to Supabase function secrets; never commit or send these values.
- [ ] Configure a scheduled trusted caller for the account-deletion processor with `ACCOUNT_DELETION_PROCESSOR_TOKEN`; complete any policy-held requests only after approving match-data retention/anonymization behavior.
- [ ] Configure weekly, monthly and annual store product IDs and regional prices from the approved targets in `PRODUCT_REQUIREMENTS.md`; do not configure native introductory offers. Confirm paid-plan mappings and localized prices in each store.
- [ ] Supply approved privacy/terms/data-deletion policy, support contact, and public HTTPS URLs.
- [x] Owner reports existing UAE company/trade registration, solo ownership, business banking/tax arrangements, and Apple Developer/Google Play arrangements. [ ] Verify the required app records, agreements, product configuration, signing, and store readiness inside each console.
- [ ] Supply listing text, localizations, screenshots, age-rating and privacy/data-safety declarations.

### External testing required

- [ ] iOS and Android physical playback/lifecycle test for Shootout audio.
- [ ] Same-QR multi-device tests across all modes, including 2–12 Points participants, multiple scorers, view-only denial, late approval, handover, concurrency, undo and reconnection.
- [ ] Apple and Google sandbox trial, purchase, cancellation, expiry, restore, refund/revocation and cross-device entitlement tests.
- [ ] Supabase RLS/API negative tests that attempt unauthorized reads, scoring, role changes, privacy access and social actions directly.

### Local-only backend development status

- [x] Supabase CLI, Deno, PostgreSQL client and Docker are installed; isolated local Supabase containers are running.
- [x] Homebrew PostgreSQL 19 client verified using `/opt/homebrew/opt/libpq/bin` on a command-scoped PATH; no shell startup files changed.
- [x] Local configuration lives in `supabase/config.jsonc`; local database has all 29 repository migrations applied. `cueiq_mobile/env.json` was not opened, replaced, or printed.
- [x] Added a separate Flutter local-config template; ignored `cueiq_mobile/local_env.json` is populated with the loopback endpoint and local anon-role key. `env.json` was not read or changed, and the service-role key is not in the client config.
- [x] Latest local database checks pass: schema lint, 90 pgTAP assertions and the rollback-only RLS/function smoke script at `supabase/local-tests/local_backend_smoke.psql`. Authenticated HTTP/Flutter Realtime smokes verify trusted scoring, permissions, joining, handover and cleanup across supported modes. Hosted Supabase is not linked or contacted by this setup.
- [x] The Flutter app launches against local Supabase using `flutter run --dart-define-from-file=local_env.json`; the local file remains Git-ignored. Android emulators require the host gateway `10.0.2.2`, and physical devices require a reachable host-network URL.
- [x] Client-projected scores are rejected. Authenticated event appends pass through trusted reducers and canonical reconstruction before transactional persistence.
- [x] Live scoring is integrated locally for Standard/Doubles, Points, Century/Team Century, and unified Shootout. Local smoke verifies replay, idempotency, concurrency, role restrictions and 12-player Points settlement; hosted and physical multi-device verification remain pending.

### App Store submission requirements

- [ ] Apple Developer membership, App Store Connect app record and signing/TestFlight setup for the existing iOS bundle ID.
- [ ] Approved subscription products/offers, regional prices, agreements, banking/tax, server verification and notification configuration.
- [ ] Privacy policy, terms, support URL, deletion process, screenshots, metadata, age rating, privacy disclosures, review notes and tested iOS release build.

### Google Play submission requirements

- [ ] Play developer account, Play Console app record and signing/Play App Signing for existing Android application ID.
- [ ] Subscription products/offers, regional prices, billing profile, license testers, server verification and notification configuration.
- [ ] Privacy policy, terms, support URL, deletion process, screenshots, metadata, content/data-safety declarations, review notes and tested Android release build.

## Beta checkpoint update — 2026-12-08

This dated status supersedes earlier statements that no hosted beta was selected or configured.

- **Selected beta target:** owner-authorized `potiq-beta` project ref `cpklabvgvfhhvbpdlkmb`, currently the project’s production branch. Pre-change verification found no Auth users, public tables, or migration ledger. The owner explicitly approved this empty target for beta. Only this project has been touched.
- **Database:** 46 reviewed migrations applied and read-back matched; remote `public,private` schema lint passed. No reset or seed push occurred. The beta Rewards RPC forward fix is included; local pgTAP has 165 passing assertions.
- **Edge Functions:** `free_trial`, `live_match`, and `rankings` are deployed with JWT verification. `premium_billing`, `account_deletion`, `rewards`, and `commercial_analytics` are not deployed because their custom authorization/API/processor secrets are not configured. Configure genuine values through Supabase project secrets; never put them in the client config.
- **Client builds:** ignored `cueiq_mobile/beta_env.json` is populated with the beta HTTPS URL, public anon key and iOS RevenueCat public SDK key. Android RevenueCat key is blank pending Google Play activation. A signed iOS beta IPA and locally installable Android debug APK were built; neither was uploaded.
- **RevenueCat:** OAuth CLI access is authenticated to the existing PotIQ project. Existing App Store products/packages were read without creating products. The webhook list is empty and sandbox purchase lifecycle remains unverified; set the RevenueCat server API key, webhook auth value, entitlement/product allowlists as Supabase secrets, deploy `premium_billing`, then configure the webhook to its beta function URL.
- **Apple:** weekly, monthly and annual products remain Prepare for Submission. Localized text, review notes and image attachments are visible for all three. The UI preview did not render screenshot content clearly enough to attest provenance. Monthly is selected in 14 regions while the other two show 11. The Account Holder must restrict monthly to the previously approved 11 markets.
- **Deferred:** Google Play Console and product setup stay deferred until the owner confirms account activation. No public App Store submission, TestFlight upload, production deployment, purchase or data deletion occurred.
- **Final local verification:** both compiled beta artifacts embed the hosted beta project reference and not either local Supabase endpoint. The full Flutter suite passed 415 tests with 2 credential-gated skips; `flutter analyze` and `git diff --check` passed. Deno (127) and local pgTAP (165) checks were previously verified after the Rewards migration correction.
