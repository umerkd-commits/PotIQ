# PotIQ Pre-Launch Progress

## 2026-12-08 — Pre-restart backup and Git checkpoint

See [`RESUME_AFTER_MACOS_UPGRADE.md`](RESUME_AFTER_MACOS_UPGRADE.md) first after restart. It is the concise authoritative continuation sequence; this progress log retains the detailed history below.

- Apple Silicon Mac upgrade is pending. Owner reports macOS Sequoia 15.8.3 downloading and Xcode 26.3 downloaded/extracted. Current pre-restart environment remains Xcode 16.4 / iOS SDK 18.5; do not retry the rejected IPA with that toolchain.
- Existing worktree contained extensive saved implementation, migration, test, asset, and documentation changes. The checkpoint process preserves the complete project and local Supabase state. Credentials and ignored local configs remain excluded from Git.
- Latest reported verification remains Flutter **427 passed / 2 credential-gated skipped**, `flutter analyze` clean, and local Deno **14/14 passed**. Do not represent these as full external, sandbox purchase, or physical-device verification.
- Hosted beta state last observed: approved `potiq-beta` has `premium_billing` deployed; RevenueCat Sandbox webhook TEST returned 202 and invalid authorization returned 401. The synthetic TEST event is not purchase verification. Real sandbox purchase/restore and entitlement lifecycle remain outstanding.
- Existing weekly/monthly/annual store mappings were present, but weekly and annual metadata were reported missing in RevenueCat and weekly review screenshot was blank; simulator last showed only monthly. Verify/fix metadata and genuine review screenshots after the upgrade.
- Administrative owner-reported updates: Apple Developer Individual membership active; Apple Small Business Program application submitted; SkillTech LLC D-U-N-S pending; future conversion to Organization planned; updated `potiq.ae` site deployed. The owner reports Paid Apps Agreement/tax/banking setup completed; read-only checks previously showed active status. Genuine screenshots will replace temporary illustrative website previews.
- Public App Store submission is not authorized. Google Play console remains deferred. Pool modes are out of launch scope. No full gameplay QA or Points Mode audit should be repeated without a change/regression.

Backup locations and verification:

- Full timestamped project copy: `/Users/umerkhan/Documents/PotIQ-pre-restart-backup-20261208-1452Z/CueIQ` (outside the repository; includes `.git`, ignored local configuration, untracked files and generated files; directory permissions are owner-only).
- Local Supabase custom-format database dump: `/Users/umerkhan/Documents/PotIQ-pre-restart-backup-20261208-1452Z/local-supabase/CueIQ-local-20261208-1452Z.dump` (888,500 bytes; `pg_restore --list` parsed 936 archive entries; no restore was performed; this is local DB data, not hosted production data).
- Copy verification: source and backup each contained 12,935 files; measured size differed only by 4 KiB of filesystem allocation rounding. Backup root mode is `drwx------`; dump mode is `-rw-------`.
- A backup is considered verified only after directory/file count and size checks and successful `pg_restore --list` validation of the database archive.

Git checkpoint: this entry is included in the named pre-restart checkpoint commit; its exact hash and remote verification are recorded in the chat handoff.

Updated: 2026-12-08

## 2026-12-08 — Physical gameplay regression fixes

### Implemented and locally verified

- The shared custom-foul sheet has a pinned confirmation action above keyboard insets, an accessible Done control, outside-tap and submit keyboard dismissal, and a one-submit guard. A widget regression simulates a keyboard inset, edits a custom penalty, dismisses focus, and confirms once.
- Doubles live scoring and undo now disable while an event is saving/synchronizing. Before the correction, a gated repository regression reproduced that the Yellow control remained enabled while its event was pending; the guard prevents a second action from using the old snapshot.
- First-tap clearance regressions now cover Yellow → Green → Brown → Blue → Pink → Black, exactly-once point increments and immediate ball-on updates in Standard Snooker, Doubles V1/V2, Points Mode, and Shootout. A Standard live-screen test and a delayed-save Doubles live-screen test verify saved state and control availability.
- The underlying Standard Snooker and Doubles state machines already increment `nextColourIndex` on the first accepted legal pot. The final red plus its nominated colour correctly enters clearance at Yellow; no scoring rule or event format was changed.

### Still requires physical-device verification

- Run a custom 5/6/7 foul entry on an iPhone and Android device; confirm Done/outside dismissal and the fixed confirmation action with each native keyboard visible.
- In a physical Standard Snooker and Doubles match, pot the final red, nominate/pot its colour, then pot Yellow once and verify Green becomes active immediately. Repeat after undo, a foul/turn change, and a live multiplayer reconnect. Automated tests pass, but those device and network scenarios are not claimed as physically verified.

## 2026-12-08 — Native launch branding and signed-iOS update

### Completed and verified

- **Apple signing:** The owner reports that a release `flutter build ipa --release` succeeded with the existing Team ID `4252M7VHJ4`, bundle ID `com.cueiq.cueiqMobile`, app name PotIQ, version `1.0.0`, build `1`, producing `Runner.xcarchive` (212.2 MB) and an App Store IPA (30.6 MB). Treat signing as resolved; this build was not repeated. Nothing was uploaded or submitted.
- **Launch image:** Replaced the white/blank iOS launch storyboard asset with the existing approved PotIQ eye icon on the near-black brand canvas. Replaced Android's default launch background with the same icon and canvas, including Android 12+ splash theme values. The original master logo and app icon assets were not modified.
- **Native build verification:** `flutter build ios --simulator --no-codesign --dart-define-from-file=local_env.json` passed. `flutter build apk --debug --dart-define-from-file=local_env_android.json` passed after fixing an Android drawable color-resource error. These are local-config validation builds, not beta builds.
- **Regression verification:** Full `flutter test` passed: **415 passed, 2 credential-gated skips**. `flutter analyze` reports no issues. `git diff --check` passes; no staged changes are present.
- **Hosted beta identity, read-only:** Supabase Dashboard still displays project `potiq-beta` with the selected branch named `main PRODUCTION`. This does not establish that it is isolated. No hosted settings, records, migrations, secrets, or functions were changed.
- **Build configuration safety:** `beta_env.json` is absent. Both present Android/Supabase local config files were classified as local/emulator configurations without printing their values. They must not be used for TestFlight or tester APKs.
- **Google Play:** Console work remains deferred until the owner confirms account activation. Android build validation and future local APK delivery do not require Play Console setup.

### Still outstanding

- A hosted beta target must be confirmed as isolated, and a dedicated `beta_env.json` must be created locally with that target's HTTPS URL, public anon/publishable key, and platform RevenueCat public SDK keys. Never use service-role credentials in the client. Only then build beta artifacts with that file; do not use local/emulator configs.
- The iOS simulator and Android debug builds validate compilation, not the visible launch transition on physical devices. Review the branded splash on at least one physical iPhone and Android device.
- The three Apple subscription review screenshots remain missing. Genuine PotIQ screenshots with the real store offer context are still required. Sandbox purchase, restore, cancellation, expiry, entitlement synchronization, and webhook delivery remain unverified.
- The full master-spec audit and full regression suite are not complete in this checkpoint. Google Play configuration, hosted migrations/functions and production changes remain untouched.

Updated: 2026-12-08

## 2026-12-08 — Release checkpoint before macOS / Xcode upgrade

This is the continuation point for the next session. The owner is downloading
macOS Sequoia 15.8.3 and has downloaded/extracted Xcode 26.3 for Apple silicon.
The owner will restart the Mac after the OS download completes. Do not attempt
another IPA upload with Xcode 16.4 or its iOS 18.5 SDK. Resume with Xcode 26.3
and verify its selected developer directory and iOS SDK before building.

### Worktree preservation

- The existing checkout has extensive modified and untracked PotIQ work. No
  project implementation, configuration, credentials, database data, Git
  staging, or history was changed in this checkpoint. This section was appended
  to this already-untracked progress document; no other file was edited.
- Preserve the complete current working tree as-is after restart. Do not clean,
  reset, stash, stage, commit, push, or deploy while resuming this checkpoint.

### Latest verified release evidence

- The existing IPA upload was attempted through the already-authorized App
  Store Connect API. Apple rejected it because it was built with the iOS 18.5
  SDK; a new binary must use iOS 26 SDK or later. No TestFlight build was
  uploaded. Do not retry that IPA.
- App Store Connect currently lists PotIQ iOS 1.0 as **Prepare for Submission**.
  Read-only Business page showed the Paid Apps Agreement active, both displayed
  US tax forms active, and the UAE bank account active.
- RevenueCat project `PotIQ` has the active `PotIQ Beta Webhook` pointed at the
  approved `potiq-beta` `premium_billing` endpoint. The webhook is limited to
  the PotIQ App Store integration and Sandbox environment, has the 16
  Recommended event types selected, and HMAC signing is off. Its authorization
  header is configured; do not reveal or copy the secret. The deployed handler
  accepts the configured value with or without a `Bearer ` prefix and compares
  it to the private Supabase function secret.
- A fresh RevenueCat **TEST** delivery received HTTP **202**. Supabase function
  logs show the matching POST returned **202**, an earlier invalid/unauthorized
  request returned **401**, and no **5xx** responses were present in the checked
  window. The TEST event is intentionally ignored (`applied: false`); this does
  not prove purchase entitlement activation or any subscription lifecycle.
- The deployed `premium_billing` function is present on `potiq-beta` (one
  deployment, last updated during this session). Supabase settings show gateway
  JWT verification off, as intended: the handler authenticates RevenueCat
  webhook requests itself and validates signed-in users in the `sync` route.
  The local Deno suite passed **14/14** tests. No secrets were read into output.
- RevenueCat's active `default` offering contains all three existing App Store
  products and package mappings: weekly, monthly, and annual; each is attached
  to `potiq_pro`. However, RevenueCat reports weekly and annual Store Status as
  **Missing Metadata**. App Store Connect shows all three products in the
  `PotIQ Premium` group with **Prepare for Submission** status and localized
  names/descriptions/prices. Weekly availability showed 11 territories and
  configured prices. The weekly App Store review screenshot area was visibly
  blank. The simulator Premium screen currently returns/displays only the
  monthly offer, so weekly and annual are not yet verified end-to-end.
- The owner has now created a dedicated Apple Sandbox tester with the UAE
  storefront. No sandbox credentials were shared with or entered by Codex. No
  real or sandbox purchase has been made in this checkpoint. After the Mac
  upgrade, open Apple's sandbox sign-in screen and hand browser control to the
  owner so they can enter the tester credentials privately.
- The iPhone 16 Pro simulator currently shows only the monthly `$7.99` offer.
  Its trial copy and the current Flutter UI still say 14 days / 21 days for a
  referred account, while the latest `PRODUCT_REQUIREMENTS.md` decision says the
  internal complimentary trial is 10 days. Treat that as an unresolved release
  mismatch; do not claim trial policy consistency or silently choose a duration.

### Exact remaining release-critical tasks

1. **After macOS restart:** confirm macOS 15.8.3 is installed; select Xcode 26.3
   (do not assume its extracted path); run `xcodebuild -version`,
   `xcrun --sdk iphoneos --show-sdk-version`, and `flutter doctor -v`. Confirm
   the SDK is iOS 26 or later and signing still resolves to the existing PotIQ
   bundle ID/team. Preserve the Xcode 16.4 installation unless the owner asks
   otherwise.
2. **Rebuild hosted beta IPA:** use the already-reviewed `beta_env.json`
   configuration and existing signing setup; verify the exported IPA's bundle
   ID, version/build, signature, hosted Supabase project reference, RevenueCat
   public SDK configuration, and absence of localhost/emulator URLs. Then upload
   this new supported-SDK IPA to internal TestFlight (previous upload approval
   remains in force). Verify processing and internal tester availability. Do
   not submit for public App Store review.
3. **Apple subscription metadata/offers:** finish review metadata and provide
   genuine screenshots captured from PotIQ for weekly, monthly, and annual.
   Resolve the Apple/RevenueCat **Missing Metadata** status for weekly and
   annual, refresh/pull those existing products in RevenueCat (do not create
   duplicate products), and confirm the app receives localized weekly/monthly/
   annual packages. The first subscription group must be submitted alongside an
   app version for Apple's review; do not submit publicly without the owner's
   final approval.
4. **Sandbox identity and purchases:** after the Mac upgrade, open the
   simulator/device sandbox sign-in screen and return control to the owner for
   private credential entry. Then perform actual sandbox weekly/monthly/annual
   purchase and restore checks, and verify
   cancellation, sandbox expiry/renewal behavior, webhook lifecycle event
   delivery, and server entitlement activation/deactivation. Never use a real
   purchase. Record exact outcomes and preserve any existing QA entitlements.
5. **Trial policy reconciliation:** reconcile the 10-day latest product
   requirement with current 14/21-day Flutter copy and server/migration
   behavior. Update the implementation and tests only under the already
   approved 10-day policy; do not alter hosted production or apply migrations
   without explicit approval. Confirm the complimentary trial remains separate
   from store purchases and no store introductory trial is configured.
6. **Hosted multiplayer and rankings:** use two independent authenticated beta
   accounts to verify lobby join, real-time scoring, permissions, manager
   handover, disconnect/reconnect, and history for both players. Validate
   Rankings with genuine eligible QA results and privacy settings. The
   rankings migration/function are already deployed; do not repeat deployment
   or add sample leaderboard data.
7. **Remaining App Store metadata:** complete genuine subscription review
   screenshots, app screenshots, privacy details, age-rating/compliance and
   review notes/account access; verify account deletion and all App Store
   required fields. Confirm the intended storefront availability and the
   already-approved market restrictions. Keep public review submission pending
   the owner's explicit final authorization.

### Resume boundary

Resume at task 1 after the owner reports the Mac restart and Xcode 26.3
selection. Before sandbox purchases, hand the simulator's sandbox sign-in UI
to the owner for private credential entry. Do not repeat previously accepted gameplay audits, signing setup,
local Deno tests, webhook TEST delivery, Supabase migrations, or hosted
configuration review unless a fresh build or a new failure requires it.

## Deferred — official website and marketing screenshot capture

Resume only after macOS Sequoia 15.8.3 is installed, Xcode 26.3 is selected,
and the updated application build is available. The currently installed iPhone
16 Pro simulator app is a debug build with a visible DEBUG ribbon, test-account
content, outdated complimentary-trial copy, and only the monthly store offer;
do not capture or use it for official marketing. Release-critical work remains
the priority.

Capture genuine, high-resolution PNGs from the latest working PotIQ build,
without the DEBUG ribbon, and save them to `~/Desktop/PotIQ-Marketing-Screenshots/`.
Create `~/Desktop/PotIQ-Marketing-Screenshots.zip` from that folder. Use
meaningful QA data, avoid empty screens when possible, do not fabricate features
or expose private information, and skip unfinished or broken screens while
recording which were skipped. Do not change working app functionality just to
stage a screenshot.

Requested captures, with matching filenames:

1. `home.png` — Home dashboard.
2. `standard-snooker.png` — Standard Snooker live scoring.
3. `statistics.png` — Player statistics.
4. `rankings.png` — Rankings and leaderboards.
5. `multiplayer.png` — Multiplayer lobby and QR joining.
6. `points.png` — Points Mode live scoreboard.
7. `points-settlement.png` — Points Mode financial settlement dashboard.
8. `doubles.png` — Doubles gameplay.
9. `shootout.png` — Shootout gameplay with visible shot clock.
10. `play.png` — Play screen and game mode selection.
11. `rewards-referrals.png` — Rewards and referrals.
12. `achievements.png` — Achievements.
13. `quick-scoring.png` — Quick Scoring.
14. `match-history.png` — Match history.
15. `premium-subscription.png` — Premium subscription screen.
16. `profile.png` — Player profile.
17. `friends-discovery.png` — Friends and player discovery.
18. `community-feed.png` — Community feed.
19. `century.png` — Century gameplay.

## App Store release-critical follow-up — 2026-12-08

### Completed and verified

- Previously completed gameplay testing remains accepted and was not repeated. This focused pass addressed Quick Scoring access, a simulator layout defect, and release-critical verification.
- Quick Scoring access no longer depends on Premium for Standard Snooker or Doubles. Free, trial, active Premium, and expired entitlement cases are covered by focused tests; no other Premium mode was unlocked.
- Fixed the root cause of the iPhone Quick Scoring layout failure: `PotiqTheme` supplied an infinite minimum width to filled buttons in the keypad `GridView`. Changed it to a finite zero minimum width with the same 52-point minimum height. Added a regression path using the production PotIQ theme at phone dimensions.
- iPhone 16 Pro interactive Quick Scoring smoke: Free account, Standard match, numerical entries of 25 and 10, live lead of 15, 5-point foul then undo, manual choice of the lower-scoring frame winner, successful completion, and reopened history showing the completion and event log.
- Focused Quick Scoring tests passed (10 tests across Standard and Doubles). The final full Flutter suite passed **435 tests with 2 credential-gated skips and 0 failures**. `flutter analyze` reported no issues; `git diff --check` passed.
- Read-only hosted Auth health returned HTTP 200 for the existing beta project. The ignored `beta_env.json` points to the approved hosted Supabase project. The simulator itself uses `local_env.json` (`127.0.0.1`), so its interactive match does not constitute hosted-backend gameplay verification.
- Read-only Supabase CLI inventory shows the `free_trial`, `live_match`, and `rankings` Edge Functions are active. The CLI labels the `potiq-beta` target environment `production`. No hosted changes were made; isolation from live customer data has not been proven, so do not run multiplayer writes, migrations, or deployment against this target until its data/environment isolation is confirmed.
- Built a fresh `1.0.0 (1)` iOS IPA from `beta_env.json` (30.8 MB). The exported IPA signature verifies as Apple Distribution for the existing Team ID. Binary inspection confirmed the hosted beta endpoint is embedded and the local endpoint is not. No upload or submission occurred.
- Read-only App Store Connect inspection shows **No Builds** for PotIQ in TestFlight. The IPA is local only; TestFlight processing, external testing, and App Store review have not started.

### Not yet verified / launch blockers

- **Hosted multiplayer:** Edge Function is deployed, but still requires a confirmed isolated target and two independent beta-authenticated sessions to verify lobby create/join, QR/backup code, live events, role denial, manager handover, reconnect, and both-account history. Auth health alone is not proof. Do not bypass email verification or use local QA credentials against the hosted project.
- **Rankings:** The authenticated hosted leaderboard path has not been exercised with genuine QA results. The current backend requires a configured/approved Elo policy and authenticated Premium access. No seed policy, invented results, or privacy relaxation was applied. The service error is differentiated by status, but ranking publication remains unverified.
- **Subscriptions:** No Apple sandbox purchase/restore/cancel/expiry lifecycle was run in this checkpoint. Subscription review screenshots and App Store Connect metadata were not validated or uploaded.
- **Submission:** The IPA is prepared locally, but mandatory App Store metadata, subscription review content, privacy disclosures, account-deletion review path, and reviewer credentials still need App Store Connect owner verification. No final submission action was performed.

### Current working-tree safety

- All existing uncommitted work remains preserved. No staging, commit, push, hosted deployment, migration, or production-data change occurred in this follow-up.

## 2026-12-08 — Commercial configuration and beta build checkpoint

### Completed and externally verified

- Existing Apple products retained; the approved India prices (INR 249 weekly, INR 599 monthly, INR 3,499 annual) were applied to those products and verified by read-back. The existing RevenueCat offering/package mappings remain in use; no duplicate active product was created.
- Read-only App Store Connect UI showed the Paid Apps Agreement, bank setup, and listed tax forms as active. This supersedes the earlier API-role-limited note that those states were unverified.
- The iOS simulator loaded the current Apple monthly offer after the public RevenueCat iOS SDK key was added only to ignored local configuration. No purchase was made; the existing local Premium QA entitlement was preserved.
- Local Android debug APK built successfully at `cueiq_mobile/build/app/outputs/flutter-apk/app-debug.apk`. iOS simulator app launch/build succeeded and an unsigned `Runner.xcarchive` exists.
- Points Mode code review confirmed the final bill is an expense-allocation calculation: only negative player monetary balances enter the bill allocation; positive/zero players and T are excluded; no payment processor or player-to-player money transfer is called. Departing balances remain in an accounting-only zero-sum ledger; history wording now makes clear that closing a balance does not process payment.

### Still blocked or outstanding

- English (U.S.) display names, concise descriptions, and reviewer navigation notes have now been saved for all three existing Apple subscription records. Apple review screenshots remain empty on all three. The current simulator showed only monthly and an already-active/non-renewing local entitlement, so that screen was not used as a review asset. A sandbox storefront/account where all three real plans are available is needed to capture valid screenshots. See `PRODUCT_REQUIREMENTS.md` for the saved copy.
- The existing monthly subscription remains available in territories beyond the approved 11, including EU and China. Apple requires the Account Holder to remove countries/regions because existing subscribers may be affected. Exact steps and target list are in `EXTERNAL_LAUNCH_REQUIREMENTS.md`.
- RevenueCat/Apple purchase, restore, cancellation, renewal, expiry, refund/revocation, server entitlement synchronization and webhook handling have not been exercised end to end with sandbox transactions. The simulator's monthly offer visibility alone does not verify purchase flow.
- TestFlight distribution is not ready: `security find-identity -v -p codesigning` reported zero valid signing identities. The archive is unsigned and not uploadable. App Store metadata/review screenshots and the monthly territory action also remain pending.
- Google Play Console configuration is explicitly deferred until the owner confirms account activation. Android code and subscription integration remain present; the debug APK is for local manual testing only and requires the existing hosted/test configuration plus signed release credentials for external distribution.
- Hosted beta Supabase remains unconfigured. The local stack remains isolated and healthy; no hosted project, data, or credentials were accessed.
- The signed-in Supabase dashboard exposed a project named `potiq-beta` whose selected branch is labeled `main PRODUCTION`. No settings or data were changed. Confirm that this is an isolated beta target or identify the intended separate beta project before continuing hosted setup.

### Current safety and verification

- No staged, committed, pushed, deployed, or public-review action was performed. Existing working-tree changes, local test accounts, match histories, local Premium entitlements, and ignored configurations were preserved. `env.json` was not opened. The hosted Supabase dashboard was inspected read-only for project identity/Data API status; no hosted database data or settings were changed.
- The user-requested broad master-spec audit remains incomplete. This checkpoint closes only the commercial/beta tasks above; it does not mark the full PotIQ release candidate complete.

Updated: 2026-12-08

## 2026-12-08 — Final commercial decisions, catalog read-back, and Rewards verification

### Complete and verified locally

- Fixed the Rewards referral-link gap: when the authenticated wallet snapshot does not yet contain a referral code/link, the Flutter repository now calls the existing idempotent `ensure_my_referral_code()` RPC and merges its server-generated response without blocking wallet rendering if referral issuance is unavailable. Added coverage for the successful PostgREST row response and graceful failure. Focused repository and screen tests pass (**23 passed**).
- Re-ran the full Flutter suite: **413 passed, 2 credential-gated Supabase skips**. `flutter analyze` is clean. The full Supabase Edge Function suite reports **127 passed**; local pgTAP reports **13 files / 164 tests passed**. `git diff --check` passes.
- Verified the authenticated local `my_subscription_rewards()` RPC against the first existing local QA account without printing or storing its credentials: HTTP 200 and the complete response contract (`referral_code`, `share_url`, `wallet`, `referrals`, `history`, `history_has_more`, `loyalty_progress`, `redemption_available`, and `redemption_message`). The account has no reward balances, referrals, transaction history, or completed paid months, so those empty values are expected.
- Opened Subscription Rewards on the iPhone 16 Pro simulator using that local account. The wallet, pending rewards, referral activity, all four loyalty milestones, redemption-unavailable state, and empty credit-history sections render visibly; the previously reported blank state is not reproducible with the current local build and authenticated response. Populated account data and timeout/error retry remain covered by automated tests; no reward or referral data was seeded to either QA account.

### RevenueCat authorization and Apple catalog configuration

- The owner approved a fresh RevenueCat OAuth authorization for all projects. CLI status verified an authenticated, refreshable session and access to the existing PotIQ project. No credentials or token values were written to the repository.
- Reused the existing RevenueCat entitlement, current offering, Test Store products, Apple app, and Apple subscription products. The existing weekly/monthly/annual packages now each map the corresponding Test Store and Apple products to the existing PotIQ Premium entitlement. No duplicate active products were created; one malformed intermediate RevenueCat draft product was archived before any package attachment.
- Applied RevenueCat store-state plan 4010ef03-0c9d-4ce2-9db9-c2fee86782dd to the existing Apple products. Apple read-back confirmed all three periods and approved price targets in UAE, Pakistan, UK, India, Thailand, Malaysia, Hong Kong, Saudi Arabia, Qatar, Oman, and Singapore. Oman’s App Store currency is USD; USD 3.39 / 7.79 / 70.00 are the nearest Apple price points to the approved OMR targets using the Central Bank of Oman’s USD 2.6008 peg, each within 1.1%. Malaysia annual is MYR 129.90 vs the MYR 129.99 target.
- The owner subsequently revised India’s targets to INR 249 weekly, INR 599 monthly, and INR 3,499 annual. Exact Apple price points were confirmed, an India-only RevenueCat plan changed only those three India prices, and App Store Connect read-back verified all three new values.
- China remains deferred. The existing monthly product’s CNY 45 price and broader legacy territory configuration were preserved. Weekly and annual availability is limited to the 11 configured markets; future territories are disabled. The old monthly product remains available in its previous broader territory set, including EU and China. Apple requires an Account Holder to remove those territories; the current API key has App Manager access only.
- RevenueCat and Apple still report the products incomplete/MISSING_METADATA. The store plan added a blank fallback review screenshot that must be replaced with a genuine screenshot. Apple’s existing en-US subscription localization/group is present, but each subscription’s reviewNote is null and the products still report MISSING_METADATA. No Apple sandbox purchase, TestFlight build, paid agreement/banking verification, Google Play product setup, or hosted billing webhook verification was performed.
- The custom PotIQ paywall remains in Flutter; the RevenueCat offering intentionally has no RevenueCat-hosted paywall. No native Apple, Google Play, or RevenueCat introductory trials are configured. The 14-day (21-day referred) PotIQ complimentary trial remains separate and has only been verified against local Supabase.

### Current boundary

- The definitive complimentary trial remains 14 days, or 21 days for eligible referrals, with no store introductory trials and no automatic charge. Apple price points for the approved target markets are configured and read back as recorded in PRODUCT_REQUIREMENTS.md; store metadata, purchase verification, EU/China monthly availability restriction, Google Play configuration, and release approval remain outstanding.
- Existing local Premium entitlements, both QA accounts, all 12 conflicted match histories, and all repository changes are preserved. Nothing was staged, committed, pushed, deployed, uploaded, submitted, purchased, reset, or deleted.

## 2026-12-08 — Owner-approved commercial policy and native-trial correction

- The final owner-approved policy supersedes older historical entries below: one server-authoritative, non-renewing PotIQ complimentary trial (14 days, or 21 days for trusted eligible referrals), no payment method, no store subscription to begin, no automatic charges, and **no Apple, Google Play, or RevenueCat introductory trials**. The trial lifecycle remains distinct from paid store subscriptions.
- Added `20261208100000_disable_native_introductory_trials.sql`: native `trialing` store entitlements are blocked at the table boundary, excluded from active entitlement reads, and rejected by the trusted billing RPC. The RevenueCat webhook rejects trial/intro events before writing; sync accepts only active paid/grace records. This migration is local source only until reviewed/applied to the verified beta target.
- Updated the Flutter billing adapter to disclose no native free period and select only a paid Google Play base plan. Focused tests are being run; no store offer was configured or removed in this pass.
- Final approved price targets (weekly/monthly/annual), approximately 5% maximum tier deviation, annual default, no EU launch and compliance-based market deferral are recorded in `PRODUCT_REQUIREMENTS.md`. These are targets, not verified prices. Store read-back is still required before declaring a plan or market configured.
- External inspection established a mapping gap: RevenueCat currently has monthly/yearly Test Store products/packages, but no products attached to its Apple App Store app; App Store Connect currently shows only the monthly PotIQ subscription. No weekly or annual Apple product, product localization, price configuration, RevenueCat catalog write, hosted migration, webhook deployment, build upload, TestFlight submission, purchase, commit or push has occurred.
- The isolated local UAE rewards configuration is already the approved AED 5/10/15/25 loyalty schedule for months 3/6/12/24, plus the AED 15 referral reward. The remaining pgTAP failure is a stale assertion expecting all UAE loyalty values to be null; the source seed migration also needs a forward-only repair for clean deployments. Added `20261208100100_confirm_uae_loyalty_rewards.sql`, which fills only an entirely unconfigured UAE loyalty schedule and preserves any non-null operational settings, and corrected the assertion. Pakistan referral reward remains PKR 1,000; Pakistan loyalty rewards remain unapproved/unconfigured.
- Simulator browser automation failed with “Debugger unattached”; App Store Connect configuration was not changed through the browser. Existing QA entitlements and the 12 conflicted histories were not changed.

## 2026-12-08 — Commercial/TestFlight execution checkpoint

- Installed the official RevenueCat CLI (`rc` 1.0.1) and completed the user-approved browser OAuth flow. The CLI session is local; no credential material was written to the repository.
- Read-only inspection of the existing PotIQ RevenueCat project found one active entitlement (`potiq_pro`), one current offering, and only monthly/yearly subscription products and packages. A weekly plan is absent. No products, packages, prices, offerings, entitlements, store credentials, or webhooks were changed.
- Read-only App Store Connect inspection found the existing PotIQ app record and one monthly auto-renewable subscription (`potiq_premium_monthly`) in **Prepare for Submission**, available in all regions. Apple states the first auto-renewable subscription must be submitted with a new app version. No current build, TestFlight group, or external-test invitation was visible in the TestFlight view.
- The Flutter RevenueCat gateway and Supabase entitlement verification path are implemented locally, but external products, actual localized prices, store transactions, webhook delivery, hosted entitlement reconciliation, and TestFlight purchases remain unverified.
- Store pricing is not ready for catalog changes: UAE monthly and Pakistan monthly are documented targets, while weekly and annual prices require owner approval. Do not create the missing weekly product or alter pricing until those values and product identifiers are approved.
- The current server rules allow sequential complimentary and native introductory trials after the first expires. The latest commercial prompt prohibits overlap but does not conclusively state whether sequential use is prohibited. Do not configure native store offers until the one-trial-per-account policy is confirmed against the earlier anti-stacking requirement.
- Local iOS simulator build success does not establish a signed device archive, App Store Connect upload, TestFlight processing, or invitation link. App Store record, agreements/banking, signing, subscription metadata, external review, and groups remain externally unverified. EU storefront distribution remains excluded pending the owner’s trader verification.
- No hosted Supabase environment, App Store Connect configuration, RevenueCat catalog, or user entitlement was changed. No purchase, upload, beta submission, commit, or push was performed.

## 2026-12-08 — Manual six-issue follow-up

### Complete and verified

- **Successful snooker escape:** Existing engine and event reducers already end the visit for an escape without a pot, continue the visit for a legal pot, and use the ordinary foul path for a failed escape. Undo/replay and Standard, Doubles, and Shootout coverage passed in the current Deno suite; no scoring rules were changed in this follow-up.
- **Friends search:** The input, keyboard submission, case-insensitive username/display-name search, exact PotIQ ID search, privacy filtering, and direct request action are present. On the iPhone simulator, partial username and lowercase exact-ID searches found the separate local QA profile. I did not send a request or change either QA account.
- **Achievements and avatars:** The existing seven-tier, evidence-derived achievement system and profile badge showcase remain in place; the full Flutter suite passed its catalog, correction, undo, and supported-mode tests. The built-in avatar chooser exposes 32 bundled avatars; I opened it on the simulator and cancelled without changing the profile. Avatar selection, authenticated persistence, and catalog coverage are tested.
- **Home recovery presentation:** The simulator now shows a neutral review notice that says local copies are safe, with Review and Retry actions, instead of the earlier technical warning. History remains accessible and no saved match was removed or overwritten.
- **Rewards RPC contract:** Local inspection found that the already-migrated `my_subscription_rewards()` function returned the older response shape and omitted `history_has_more` and `loyalty_progress`, which the Flutter model requires. Added forward-only migration `20261207101500_rewards_snapshot_contract.sql`, applied only to isolated local Supabase, and added a SQL contract assertion. The authenticated RPC now returns the required fields in the local database; reward ledgers, balances, eligibility, and owner configuration were not changed.

### Still unresolved or not verified

- **Home sync conflicts:** The review count is 12. The records contain divergent ordered event streams rather than safe prefix extensions, so the repository correctly refuses automatic overwrite/merge. The per-record cause (for example, legitimate offline edits versus a prior serialization/revision defect) is not established. Both copies remain preserved; use History and Retry for review. Do not clear these conflicts without a record-level comparison and replay validation.
- **Rewards UI:** The Profile entry opens the Rewards route. On iPhone 16 Plus, the accessibility tree exposed the loading label while the screenshot showed an empty body. A later timeout-state check was inconclusive because Simulator switched to a separate iPhone 16 Pro window. The widget timeout/retry path passes tests, but simulator rendering and timeout recovery remain unverified. Before a hosted build can use the repaired response, review and apply the additive migration to the intended hosted project; no hosted project was contacted.
- **Reward campaigns (superseded 2026-12-08):** The UAE reward assertion was stale; the local configuration matches the approved UAE milestone schedule. A forward-only correction now preserves configured values and fills only the seed's null schedule. Coupon and campaign awards remain unimplemented/deferred.
- **Notifications:** The achievements screen includes a recently-unlocked section; a transient unlock notification/push flow was not verified or added here.

### Verification

- Full Flutter suite: **413 passed, 2 credential-gated Supabase skips**.
- `flutter analyze`: **no issues found**.
- Live-match Deno suite: **73 passed, 0 failed**.
- Rewards security/contract pgTAP: **20 passed, 1 existing local market-configuration assertion failed**; the new authenticated RPC-shape assertion passed.
- Android debug APK built with the ignored Android local configuration. The iOS simulator build had passed for the same Flutter sources; no Dart code changed after that build.
- Manual simulator checks covered the Home notice, Friends search, Profile avatar picker, and opening the Rewards route. Its loading text was present in accessibility, but its loading card was not visible in the screenshot; timeout recovery could not be confirmed after the active simulator window changed. Both local Premium QA accounts and the current profile/avatar were preserved.
- `git diff --check` is run again after this documentation update. No files were staged, committed, pushed, or deployed; no hosted Supabase or credentials were accessed.

## Previous verified state — 2026-12-07

- The implementation work in this checkout remains uncommitted and unstaged on `main` at `75a345c`; existing modified and untracked files are preserved. `env.json` was not read. The isolated local Supabase stack was used only through loopback; hosted Supabase was not contacted.
- Latest comprehensive verification before this beta-preparation round: 41 migrations through `20261207101300`, 90 pgTAP assertions, 396 Flutter tests passed with 2 hosted-credential skips, `flutter analyze` clean, and 72 live-match Deno tests passed. Android build/analyzer verification for this round is recorded below; historical milestone counts below are unchanged.
- Local authenticated multiplayer, realtime and Edge Function smoke checks cover the six live modes; the latest reported Points case covers 12 participants and historical frame rates. Physical devices and public QR camera flow still need hands-on testing.
- Remaining external or owner-dependent work includes configuring real store products/RevenueCat secrets and verifying sandbox purchases; reviewing and approving hosted migrations before deployment; approving rating parameters and detailed statistics policy; deciding retention/anonymization and device-local/offline deletion handling; configuring secure account-deletion scheduling; and completing signed release, store metadata, legal/support and physical-device checks. These dependencies do not block further local engineering.

## 2026-12-07 — Premium trial onboarding and local test access

- Updated onboarding to show a Free/Premium comparison after first mobile sign-in, retain a clear Continue Free path, and keep registration free of payment collection. The prompt is account-scoped and only appears once on iOS/Android; Profile remains a way back to Premium options.
- Confirmed the approved platform policy: Apple 14 days and Google Play 10 days. Flutter catalog selection, first-payment disclosure and purchase CTA enforce the exact store-specific duration. No unsupported duration is silently substituted.
- Added trial countdowns to Home and Profile from the server-returned expiry, and a contextual trial summary based on completed local history timestamped after the trusted trial start. No data means no contextual achievement claim.
- Added migration `20261207100300_store_specific_premium_trial_windows.sql` and applied it only to the isolated local Supabase stack. The RPC returns the trusted trial start, and the backend validates exact Apple/Google production trial windows while allowing sandbox-compressed windows.
- The ignored `cueiq_mobile/local_env.json` now contains only the loopback Supabase URL and public anon key. `git check-ignore` confirms it remains ignored. `env.json` was not opened. An existing sandbox monthly Premium entitlement for the local test profile was confirmed active through the entitlement RPC; it is synthetic local test data, not a real purchase or hosted grant.
- Added an ignored Android emulator config using the host gateway `10.0.2.2`; `cueiq_mobile/README.md` documents simulator, Android emulator, and physical-device URL differences. Both local configs are ignored; never use `127.0.0.1` from a physical phone.
- Verification: Premium Flutter tests pass (19 focused tests), full Flutter suite passes (266 passed; 2 credential-gated Supabase tests skipped), `flutter analyze` reports no issues, all 101 Deno tests pass, all 90 pgTAP assertions pass, and `git diff --check` passes. Deno formatting, lint and type checks pass for the Premium billing files. The iOS simulator app and Android debug APK both build with their corresponding ignored local configs; no physical-device network connection or real store transaction was tested.
- No hosted Supabase project was contacted, no real purchase was made, and no files were staged, committed or pushed.

## Checkout safety

- Branch: `main`.
- HEAD: `75a345c` (`Redesign PotIQ mobile UI and branding`), tracking `origin/main` at the time checked.
- The working tree already contains user changes in product documentation, the shell/UI, Standard Snooker and Doubles files, plus untracked Points, Century, Team Century, Shootout, and tests. Preserve all of them. No reset, stash, stage, commit, push or cleanup has been performed for this work.
- Local `env.json` was not opened or printed.

## Verified baseline

- Flutter app is `cueiq_mobile/`; composition root is `lib/main.dart`.
- App currently creates Supabase Auth, Standard Snooker and Doubles repositories. Points, Century, Team Century and Shootout stores are device-local.
- The repository contains eighteen migrations, including Standard Snooker, Doubles, Friends/privacy, shared live matches, account deletion requests, and additive follow-ups. All eighteen appear in the isolated local migration ledger. No hosted Supabase project has been contacted.
- Play currently exposes the six requested launch modes plus deferred pool entries. Bottom navigation still has a separate Rankings tab rather than a Statistics destination containing Rankings.
- Friends now has a Supabase repository/UI boundary for search, requests, accepted friendships, blocking, and privacy visibility settings. The migration scopes profile and completed-match result reads; activity feed and cross-mode public ranking service remain unimplemented.
- Statistics replaced the bottom Rankings tab; it shows account-local mode statistics and eligibility counts. A pure Elo calculation library exists but is not yet sourced from canonical shared results or exposed as global rankings.
- Shootout previously defaulted to a silent audio adapter; this was corrected during the current work by adding bundled original cues and a device playback adapter. Physical-device verification remains.
- Current Standard history performs authenticated reads through `SupabaseMatchRepository.listMatches` and merges device snapshots through `LocalFirstMatchRepository`. The local history screen reports remote errors if no local visible match can be loaded. The previously reported live Supabase failure is not confirmed from repository code alone; no credentials or live logs were accessed. The committed migration constrains the standard mode to `snooker_standard`, matching the query filter.
- Existing root instructions describe the current per-mode capabilities and remaining product decisions. See `AGENTS.md`, `SCORING_RULES.md` and migration files for details.

## Verification

- The prior task reported 142 passing tests and 1 credential-gated skip; it was rerun at the beginning of this work and returned 142 passed, 1 skipped.
- After the current work, the full suite passed: 144 passed and 1 credential-gated Supabase round-trip skipped. The focused Shootout suite passed: 15 tests.
- `flutter analyze` passed with no issues after allowing Flutter SDK cache access.
- The Android debug APK build started Gradle assembly but produced no output/result for about four minutes; the local build process was then interrupted. Android/iOS debug/release builds remain unverified.
- Git history has 14 commits from the initial scaffold through `75a345c`; the recent implementation milestones are documented in `CHANGELOG.md` and root `AGENTS.md`.

## Work started

- Added `audioplayers` 6.8.1 for Shootout playback and moved the existing `shared_preferences` dependency to runtime for saved audio controls. The lockfile is resolved.
- Added original synthesized WAV assets for ambient music, countdown/final warning, timeout, transition, start/end, pot and foul cues. `DeviceShootoutAudioService` uses separate looping-music and serialized-effect players. Music/effects/mute, volume and lifecycle behavior are wired into the live screen.
- Added preference and audio-asset tests. See Verification for exact results.
- No database migration was applied and no backend was contacted.

## Current change boundary

- Added the three pre-launch tracking documents, Shootout audio service/preferences, original WAV assets, a focused test file, and narrow Shootout audio lifecycle/settings wiring.
- Existing working changes listed in the initial status remain untouched apart from factual updates to `AGENTS.md`, `CHANGELOG.md`, `DEVELOPMENT_ROADMAP.md`, and `SCORING_RULES.md` describing the audio work.
- No migration was applied. No external database, store, account, or service was contacted.

## External launch requirements

- Created `EXTERNAL_LAUNCH_REQUIREMENTS.md` with per-dependency purpose, timing, setup location, exact access/configuration, ability to continue without it, and current status.
- Read-only checks confirmed no secrets were read and no external dashboard/backend was contacted. Local backend work is now recorded below; authenticated Realtime subscriptions are implemented in the app but require multi-device verification. Billing remains absent.
- Added a concrete Android release blocker: `android/app/build.gradle.kts` currently signs the release build with the debug signing config. A protected release/upload key is required before distributable Android builds.
- External project/store/device status remains unverified; absence of evidence is marked as such rather than presumed available.

## Independent account recovery implementation

- Added email-based password recovery request and new-password screens, connected to Supabase Auth's reset email and password update APIs. A verified `passwordRecovery` auth event switches the signed-in app to the password update screen; successful update returns the user to the app.
- Added anti-enumeration success messaging and widget coverage for requesting a reset and completing the verified recovery flow.
- Verification after this change: all 8 auth-flow widget tests passed, `flutter analyze` reported no issues, and `git diff --check` passed. SMTP delivery and redirect allow-list still require hosted configuration and external verification.
- Re-ran the full Flutter suite after recovery work: 146 passed and 1 credential-gated Supabase round-trip skipped. `flutter analyze` reported no issues, and `git diff --check` passed.

## Master prompt audit and implementation continuation

- Re-read the complete 2,012-line master execution prompt and compared its requirements against current source, tests, migrations, and platform configuration. Three read-only reviews covered backend/multiplayer/security, modes/events, and subscriptions/social/statistics/release.
- Added Standard Snooker “snooker laid”, successful escape, and failed escape events. One snooker remains active across repeated failed attempts; a successful escape clears it without scoring or changing the turn. Event encoding, replay, undo, and event-derived counts are covered. Points snapshots preserve the state field with backward-compatible defaults; Doubles explicitly rejects these Standard-only tracking actions.
- Added the Statistics bottom destination, local account-scoped Standard/Doubles metrics, locally identifiable completion counts for all six modes, and 20-match eligibility progress. Home shows progress toward Standard Snooker eligibility. Rankings remains unavailable pending real ranking data; no sample rankings are shown.
- At that checkpoint: full Flutter suite passed (147 passed, 1 credential-gated Supabase round-trip skipped); `flutter analyze` reported no issues; `git diff --check` passed.
- Hosted RLS/Realtime, shared matches, store verification, email delivery, physical-device audio, and signed platform release builds remain unverified. No migration was applied, no secret was read, and no external service was contacted.
- Current complete-suite verification: 156 passed, 1 credential-gated Supabase round-trip skipped. `flutter analyze` reported no issues; `git diff --check` passed.
- Added additive Friends/privacy SQL and Dart integration for search, friend requests, remove/block/unblock, and independent profile/results/statistics/rankings/activity visibility. RLS now gates profile and completed-match result/event reads. Repository/model and navigation tests pass. Migration remains source-only and must not be applied without approval.
- Added pure Elo domain/tests with category-specific and overall ratings (Points excluded), configurable K/start rating, ties/team entrants and 20-match provisional threshold. It is not yet connected to authoritative shared match results, so no rating is displayed or claimed active.
- Added a shared live-match backend foundation: expiring hashed QR tokens and backup codes, pending join approval, participant roles, invite rotation/revoke, serialized idempotent event append, stale-sequence rejection, lifecycle, heartbeat, and manager handover. Edge Function forwards caller JWT and uses public anon configuration. Deno/Postgres tests were initially unavailable, then run against the newly installed local toolchain as recorded in the latest update below.
- Added an authenticated Dart live-match repository, Realtime refresh stream, and a Play-screen shared lobby entry with QR display/scanning, backup-code join, join approval, role control, start, and management handover. The repository now lists RLS-visible shared matches, and the lobby displays completed matches' ordered audit events. This is lobby/history functionality only; scoring remains unavailable until trusted server reducers cover and integrate each mode.
- Added a Premium entitlement boundary that grants access only from verified, current store evidence, and models store-returned product prices/trial descriptions. No purchase SDK, receipt verifier, store products or Premium UI are wired yet.
- Added a Profile entry point for a typed account-deletion request. It calls only an abstract server request contract, reports pending status, and never deletes Auth directly or claims completion. The service is not configured yet.
- Added Standard Snooker Quick Scoring as one aggregate, replayable visit event. It records only the total and scorer-confirmed table state, rejects referee-dependent states that require Detailed Scoring, and does not create invented pot sequences. Doubles explicitly rejects this Standard-only action pending its own safe contribution model.
- Added a reusable read-only landscape scoreboard widget with a supplied view model for scores, frame scores, current player, remaining points, maximum remaining, break and clock. It has responsive compact/wide layouts; live subscriptions and keep-awake remain to be integrated.
- Added basic privacy-aware player profile viewing from Friends cards, using only the profile fields already returned by the repository.
- Added an additive account-deletion request queue migration and caller-JWT Edge Function for idempotent submit/status reads. RLS prevents client mutation of request rows. This records intent only; it does not delete accounts or data. The policy-aware trusted deletion processor/retention workflow remains outstanding.
- At the previous checkpoint, the complete Flutter suite passed (174 passed, 1 credential-gated Supabase round-trip skipped); `flutter analyze` reported no issues; `git diff --check` passed.
- No cross-device scoring is claimed complete. Keep local game engines independent; live server reducers still need full rules coverage, reconstruction from immutable events, and trusted Edge Function integration.

## Local backend tooling and current continuation (2026-12-06)

- Owner installed Supabase CLI 3.5.0, Deno 2.9.8, PostgreSQL client 19.0, and Docker 29.10.1. Docker Desktop is running. Flutter commands require permission to update the installed SDK cache outside the repository; no project files outside the checkout were changed for that.
- Homebrew installs `libpq` 19.0 under `/opt/homebrew/opt/libpq`; `psql` was not on the default shell PATH. Verified PostgreSQL 19.0 with a command-scoped PATH prefix; no shell profile was modified.
- Started an isolated Supabase Docker stack from `supabase/config.jsonc`; no `supabase link` was used. The current local migration ledger contains all eighteen checked-in migrations. `supabase db lint` reports no schema errors. No hosted database was contacted and `cueiq_mobile/env.json` was not opened. The local Flutter configuration was populated separately from the loopback endpoint and anon-role key and is Git-ignored; the service-role key was not written to the app.
- Added rollback-only `supabase/local-tests/local_backend_smoke.psql`; PostgreSQL/RLS/function checks pass for privacy gating, live lobby create/join/approval, pending-member visibility, scorer authorization, event idempotency and stale sequencing, handover, deletion request visibility, and Realtime publication membership. Test transaction rolls back. Added a separate nine-assertion pgTAP suite in `supabase/tests/local_backend_invariants.sql`; `supabase test db --local` passes.
- Deno `fmt`, `lint`, and `check` pass. Deno tests pass: 38 total across live-match envelope, Standard/Doubles, Points ledger, Century/Team Century, unified Shootout reducers, and account-deletion request validation.
- Added Points reducer tests for circular zero-sum settlement and T, historical per-frame currency rates, boundary roster changes and foul/replay ledger adjustments. Added Standard/Doubles reducer tests for legal scoring/ball-on, turn behavior, doubles attribution, and fail-closed client projections/referee actions. Added Century/Team Century reducers for target, visit, penalty and colour-respot rules. These reducers are not integrated into the Edge Function and are not full coverage of the game engines.
- Added database-enforced lobby capacity by mode and minimum approved-roster checks before start. Local SQL tests verify mode capacities, reject over-capacity joining, reject early start, and allow start after approval.
- Added Team Century start-roster validation for equal teams (2/4/6/8); SQL helper tests reject odd rosters while permitting the supported count.
- Added a unified Shootout server reducer for the approved 15-second clock, zero-point timeout and three-second transition, overall expiry, standard best-of flow, and immutable event history. V1/V2 draft commands are rejected. It delegates scoring to the constrained Standard reducer and is not yet connected to live event persistence.
- Revoked authenticated access to the generic event-append RPC and disabled append requests in the Edge Function until trusted reducers can reconstruct and validate server state. A localhost HTTP check confirms synthetic append requests receive 503; lifecycle/roster audit events remain written by their permission-checked database functions.
- A localhost Edge Function check also confirms client-supplied initial score snapshots receive 400. PostgreSQL enforces an empty initial snapshot until server-owned mode initialization exists.
- Added RLS-authorized shared-match list/history retrieval and a one-item-per-ordered-event audit display; the query returns only rows allowed by live-match SELECT policies.
- Wired authenticated live-match repository and Realtime refresh into app composition and the Play tab. Lobby supports QR and backup-code joining, manager approval, participant role changes, match start, and scorer handover. UI explicitly says shared scoring is not enabled yet.
- Added periodic authenticated lobby heartbeats while an active shared match is open, allowing the existing database lease policy to promote an available scorer after manager timeout. The lobby restores RLS-visible shared matches and reads ordered audit history.
- Added `cueiq_mobile/local_env.example.json` with the loopback URL and anon-key placeholder. The separate ignored `cueiq_mobile/local_env.json` now contains the actual loopback endpoint and local anon-role key; no hosted URL/key or service-role key is in the Flutter config.
- Added `supabase/local-tests/live_match_http_smoke.py`; authenticated temporary accounts exercised lobby creation for Standard Snooker, Doubles V1/V2, Century, Team Century, Shootout, and Points, Points late-joining to 12, concurrent approvals, scorer/viewer/outsider authorization, automatic manager handover, and completed match history. Temporary users and matches were confirmed cleaned up. This verifies lobby/authentication infrastructure only; scoring, undo, shared timers, and Points settlement are still not integrated.
- Launched the Flutter app on the iPhone 16 Plus simulator with `--dart-define-from-file=local_env.json`; Supabase initialization completed. iOS simulator build and Android debug APK build both pass. No signed release or store build is verified.
- Wired the read-only Dedicated Scoreboard to Standard Snooker and Doubles live gameplay, with mapper and widget coverage. Standard Snooker Quick Scoring was already present in its live screen. Remaining modes still need scoreboard routes, and shared server score state is not yet integrated.
- Statistics now avoid cross-mode totals and unapproved Elo eligibility thresholds. Friends privacy-save failure now rolls back the optimistic UI. The focused Elo (8) and Friends (3) tests pass; rankings still are not connected to a persisted competitive rating service, and there is no activity-feed schema.
- Latest full Flutter run before the newest scoreboard/subscription work: 176 passed, 1 credential-gated hosted Supabase round-trip skipped. New focused scoreboard gameplay tests pass (7); subscription tests (4), Elo tests (8), and Friends tests (3) pass. Re-run the complete suite after reducer work finishes. `flutter analyze`, local DB smoke, nine pgTAP assertions, all twelve migration records, schema lint, Deno reducer checks, and `git diff --check` pass at their recorded checkpoints.
- A local `supabase status` diagnostic inadvertently emitted the local stack's default development key block in tool output. It was not a hosted credential and no hosted project was connected; avoid printing status output because it includes local keys. The local stack remains loopback-only, and only the anon-role key is in the ignored Flutter config.
- Next backend work must define a trusted event-rebuild and command authorization boundary before exposing scoring. Points currently has ledger logic only; Standard/Doubles covers a constrained pot/miss/safety subset; Century/Team Century cover core scoring actions; Shootout delegates to that same constrained snooker subset. No live scoring, cross-device score sync, or production deployment is claimed.

## Major remaining work / external verification

- Mode-specific shared scoring is not yet integrated into the Edge Function. Lobby/roster, RLS-visible list/history, and Realtime snapshot refresh are implemented and locally validated; shared score sync across authenticated devices remains unverified.
- Points, Century, Team Century and Shootout remote persistence/history are absent.
- Canonical cross-mode event/statistics and Elo integration, activity feed, Premium/store purchase verification/webhooks, and secure account deletion are not implemented.
- Live Supabase history error remains unconfirmed without a safe, non-secret reproduction/log from the intended project; the known query-mode filter matches the checked-in migration constraint.
- App Store/Play configuration, sandbox transaction tests, physical multi-device multiplayer, and audio playback need external account/device setup and remain unverified.

## Next action

Establish the shared live-match backend design and security boundary, then implement/test additive backend artifacts and client repository integration mode by mode. Do not claim multiplayer until migrations are approved/applied and multiple authenticated devices pass permissions, concurrency, handover and recovery tests. Preserve all existing dirty work.

## Continued integration — 2026-12-06

- Wired the read-only Dedicated Scoreboard into Points, Century, Team Century, and Shootout gameplay. Points displays player and T balances with sign-based colours, and shows the selected frame count as a target. The Standard Snooker Quick Scoring control remains its existing local feature; shared server scoring is still disabled.
- Added read-only mapper/rendering and gameplay-route coverage for all local modes. The previously run full Flutter suite passed 191 tests with 1 hosted-Supabase test skipped; Flutter analysis was clean. A stale navigation assertion was updated to match the implemented Statistics page heading; no app behavior was changed for that test. Lobby configuration and approval-role UI have since changed and need a fresh full run.
- Trusted Deno reducers now pass 63 tests across Standard/Doubles, Century/Team Century, Shootout, Points, account deletion, and live-match core. Points now delegates foul, referee, replay and multiple-red outcomes through canonical Snooker state, with event replay/undo coverage.
- Applied additive migrations 20261206121000 through 20261206121200 to the isolated local database only. The changes add server-owned match start/event boundaries, Points frame-boundary player join/depart transactions, live roster guards, and restore the database check that client match creation cannot supply an opening score projection. That last guard was found when the rollback-only SQL smoke failed against migration 210; it is now fixed in migration 212.
- Local Supabase schema lint passes; 17 pgTAP authorization/RLS assertions pass; the rollback-only PostgreSQL smoke passes. No hosted Supabase project was contacted.
- Edge reads now include a server-replayed canonical state, and strict start-time settings are defined for all six modes. The Edge file still contains a Points scoring fail-closed branch despite the reducer and RPC support; this discrepancy is being corrected before Points HTTP appends are tested.
- The existing multi-account lobby smoke passed earlier but predates scoring. A stronger authenticated HTTP suite is being prepared for legal scoring/idempotency, stale concurrency, undo/replay, view-only restrictions, manager handover, completed history, and a 12-player Points frame with historical rates and boundary roster changes.
- The latest iOS simulator and Android debug builds passed before the newest lobby settings edits; rebuilds and a fresh full Flutter test/analyze run are pending. Shared gameplay routing and realtime score controls are in progress.
- Never print CLI status output or local config contents; prior local-only CLI output included generated development credentials. The Flutter config remains the ignored local endpoint/anon-role credential only; `env.json` remains untouched.

## Verified local multiplayer integration — 2026-12-06

- Corrected the stale status above: trusted event reconstruction and server-side reducers are now connected to the authenticated live-match append path for Standard Snooker, Doubles V1/V2, Century, Team Century, Shootout, and Points. Match creation and append remain server-owned; each accepted action is persisted transactionally with event identity/order, idempotent retry, sequence locking, and canonical replay validation.
- Fixed a Points replay failure found by the 12-player HTTP scenario. Each Points frame embeds an isolated Snooker table, so the Snooker snapshot validator now permits later logical frame numbers with no prior embedded frame history. Trusted replay also avoids rescanning the nested Snooker event prefix at every step, while normal client/untrusted reducer paths retain full deterministic replay validation. Added a regression test that plays, settles, starts frame two, records another pot, and replays the complete Points history.
- Added local auth profile bootstrap and live roster capacity handling migrations `20261206121300`–`20261206121500`; all are applied only to the isolated local Supabase database. Pending requests do not consume active slots, viewers do not count as players, and Points can queue a 13th historical participant and approve that replacement at a freed frame boundary.
- The authenticated local HTTP smoke now passes across all supported live game modes: QR-token joining/approval, authorized scorer append, participant/viewer/outsider denial, idempotent retry, canonical read/replay, undo, completed history, stale concurrent writes, and authorized automatic manager handover. The Points case ran a 12-player match through two 147-point frames, preserved per-frame point/T rates and currency, queued a late player, settled a departure and boundary join, and verified final zero-sum balances. Test-created accounts/matches are deleted in a `finally` cleanup path; no hosted service is used.
- A local iPhone 16 Plus simulator run launched PotIQ with the ignored `local_env.json` and logged successful Supabase initialization. The simulator UI bridge timed out, so visual interaction was not verified; no physical-device run is claimed. Latest iOS simulator and Android debug builds both pass.
- Backend verification after these changes: Deno formatting, lint and type checks pass; 69 Deno tests pass. Local schema lint reports no errors, all 18 pgTAP assertions pass, and the rollback-only PostgreSQL authorization smoke passes. No production migration, database, credential, or hosted project was accessed.
- The full Flutter suite after Friends/Premium/account-deletion UI, Points boundary controls, bill input, and the Points frame-two regression passed 224 tests with 1 hosted-Supabase credential-gated test skipped; `flutter analyze` reported no issues.
- The Profile account-deletion request now uses an authenticated Supabase Functions repository for submit and status refresh. It requires explicit `DELETE` confirmation, records a pending request only, and never deletes the Auth account. Five focused repository/widget tests passed. The trusted deletion processor, retention workflow, and external legal policy remain unimplemented.
- Friends was already connected through the app composition root and existing repository; activity feed/challenges remain unavailable. New Friends screen interaction tests were added. Premium now has a Profile entry and honest unavailable state; no purchase SDK, product, price, receipt verifier, or entitlement verification service is configured. Statistics remain account-local and separated by mode; Elo/public rankings remain unavailable until an authoritative privacy-filtered result source and approved rating parameters exist.
- The live shared gameplay screen connects all six supported modes and has role-aware command controls plus a separate read-only scoreboard. Points exposes manager-only frame-boundary controls for next-frame point/T rates, next frame, manual end, queued join approval, and departure through existing atomic server APIs; currency is not client-changeable. Manual end collects the actual bill in an exact decimal amount dialog and sends only integer minor units. The trusted server derives currency/allocation, persists an auditable allocation, keeps T outside the bill, and rejects a positive bill with no eligible debtor. Local authenticated HTTP E2E verifies the final bill and invariant. The 22 focused shared-screen/repository tests pass. Local E2E also verifies a Shootout timeout from the server-owned deadline and that a second authorized scorer reads the same transition/striker after reconnect. Actual Realtime delivery latency, Flutter client scoring against a second running app, app background/reconnect behavior, and shared clock display across physical devices remain unverified.
- Remaining external/release work includes hosted Supabase migration review/application, real Apple/Google purchase verification and products, email delivery/redirect setup, physical multi-device and QR camera testing, privacy/legal review, account-deletion processor and retention policy, activity feeds, public rankings/Elo source, signed release keystores/profiles, store metadata and store submissions. Do not infer these are complete from local tests/builds.

## Follow-up verification — 2026-12-06

- Fixed the shared gameplay command envelope so scoring commands are sent in the format expected by the trusted Edge Function reducer. The shared gameplay screen/repository tests now assert the persisted raw command payload.
- Reworked the local multiplayer smoke to run the opt-in integration under `flutter test` (rather than standalone Dart, which cannot load Flutter's `dart:ui`). Two authenticated local Supabase accounts now exercise actual Flutter `LiveMatchRealtime`: the observer receives the manager's committed, higher-sequence canonical scoring event. The complete authenticated HTTP smoke passed across six modes, concurrency and manager handover, Shootout timeout/reconnect, and the 12-player Points settlement scenario.
- After the envelope fix, the full Flutter suite passed 224 tests with two skips: one hosted-Supabase credential-gated test and the opt-in local Realtime test (also executed separately and passed by the integration harness). `flutter analyze` reported no issues.
- Rebuilt both local targets after the client fix: iOS simulator (`flutter build ios --simulator --no-codesign`) and Android debug APK (`flutter build apk --debug`) passed.
- Local-only verification remains confined to the Docker Supabase stack. No hosted database, migration, credential file, Git index, commit, or remote was changed by this follow-up.

## Current verification summary (latest detailed continuation below)

- Latest local HTTP plus Flutter Realtime integration: passed (all supported game modes, concurrency/manager checks, actual two-account Flutter Realtime delivery, synchronized Shootout timeout/reconnect read, and two-frame 12-player Points settlement).
- Latest Deno: 95 passed; format, lint and type check passed.
- Latest database: schema lint clean; 76 pgTAP assertions passed; rollback-only SQL smoke passed.
- Latest Flutter: 245 passed, 2 hosted credential-gated tests skipped; analyzer clean. Local HTTP/Realtime integration was run separately and passed.
- Latest platform builds after native billing integration: iOS simulator and Android debug APK builds passed. Release signing remains unverified.
- Git changes remain uncommitted and unstaged. No reset, stash, commit, push, deploy, or hosted database action has occurred. `cueiq_mobile/local_env.json` remains ignored; `cueiq_mobile/env.json` has not been opened.

## Integrated billing, rankings, community and deletion continuation — 2026-12-06

- Implemented the native subscription path with RevenueCat for iOS/Android. The app loads localized weekly/monthly/annual store products, supports purchase/restore/subscription management, and surfaces the exact eligible 14-day store offer. Purchases do not grant Premium locally: the authenticated Supabase verifier checks the RevenueCat subscriber against the transaction recorded by its shared-secret webhook. Renewal, cancellation, expiry, refund, revocation and grace lifecycle states are mapped to the server entitlement ledger. No store products, keys, webhook secrets or real purchases are configured or claimed.
- Added migration `20261206121900_premium_store_verification.sql`; it is applied only to the isolated local Supabase database. It adds RevenueCat event idempotency, product/plan allowlisting through the function, and production 14-day trial validation. Added local function JWT-gateway exceptions only for `premium_billing` (which verifies caller JWT through Auth and webhooks through the configured shared secret) and `account_deletion` (which forwards user JWTs to protected Postgres RPCs and requires a processor token for its destructive action).
- Implemented privacy- and Premium-filtered rankings over completed shared canonical histories for Standard, Doubles V1/V2, Century, Team Century and Shootout. Points Mode is excluded from Elo. Twenty-match eligibility counts are server-derived. Initial rating/K values are deliberately not seeded because the owner has not approved them; ratings/history remain unpublished. The verified rankings repository is wired through the app composition into Statistics, and Home's eligibility indicator now uses only the verified service response, never local match counts.
- Extended Friends activity to trusted completed shared matches in all remotely supported modes, including Points join/depart attribution. The feed filters on Premium, current friendship, activity visibility, and every result participant's privacy settings. Existing Friends search, requests, accepted relationships, blocking and visibility controls remain connected. Local-only match activity and unapproved personal-record/rating-milestone definitions are not presented as public community data.
- Implemented the trusted account-deletion processor. It uses Auth Admin only after server-side preflight; accounts linked to match history, shared live matches or active subscriptions receive an idempotent audited `policy_hold` without data deletion. Added the new request status to Flutter parsing/display and explicit `DELETE` confirmation in the SQL and HTTP smoke paths. The migration protects match history from deletion races. The processor can safely delete only accounts with no blocked references; actual scheduling needs a secure processor token/caller, and owner-approved retention/anonymization policy is still needed for policy-held requests.
- Applied migrations `20261206121900`–`20261206122200` to the local Docker database only. `supabase db lint --local` is clean; `supabase test db` passes **76 pgTAP assertions**; the rollback-only PostgreSQL/RLS smoke passes. Deno has **95 passing tests**, with formatting, lint and type checks passing after fixing fake-fetch test lint warnings.
- Authenticated local multiplayer HTTP/Flutter Realtime smoke passes for six supported mode routes, authorization, canonical replay, undo, concurrency/handover, Shootout clock/reconnect, and 12-player Points history/rates/T/settlement. Account-deletion HTTP smoke passes unauthenticated denial, exact confirmation, idempotent submission, owner-only status, row-mutation denial and exact cleanup. No production account was accessed.
- Full Flutter suite: **245 passed, 2 skipped** (credential-gated hosted Supabase round-trip tests); `flutter analyze` clean. iOS simulator build (`--no-codesign`) and Android debug APK build pass. `git diff --check` passes; all work remains unstaged and uncommitted, with no push/deploy.
- Remaining owner/external dependencies: configure RevenueCat and real store products/keys/webhook secrets; deploy approved migrations/functions only after hosted review; approve initial rating/K if ratings are to publish; approve account-data retention/anonymization policy and configure secure processor scheduling; configure store/legal/support/signing metadata; perform real sandbox purchases and physical multi-device/QR/device lifecycle checks. Local mode match results still do not feed global rankings or the Friends activity service unless they are recorded in the shared canonical service.

## Product-integration continuation — 2026-12-06

- The Play screen now presents exactly the six launch modes. Live multiplayer is reached from a QR/live action on each mode card instead of a seventh “Shared Multiplayer” mode; the live lobby opens with that mode selected. Doubles offers Alternate Visit (existing V1 engine) and Alternate Shot (existing V2 engine) for both local and live play. The existing engines remain unchanged. Home’s “Start a Match” continues to open this selector.
- The Free-tier live actions are shown only when the shared-live repositories are configured and open the contextual verified-Premium flow. Local Standard/Doubles remain available. A Free user’s match-detail screen now skips loading head-to-head data it cannot access in the UI.
- Profile identity editing is now connected from Profile through the authenticated repository. The owner may change display name and username; the existing 2–40 display-name and 3–20 alphanumeric/underscore username rules are validated in the app and at the server boundary. An additive migration enforces case-insensitive username uniqueness and updates the public profile and Auth metadata in one transaction. It was applied only to the isolated local DB.
- Premium purchase disclosures now explicitly show the store-localized amount, billing frequency, no charge during eligible trial, expected first billing date, automatic renewal amount/frequency, store terms and cancellation information. Status-fetch and purchase failures remain fail-closed; restore and manage remain available. Focused subscription tests passed.
- Account deletion returns the actual `policy_hold` result and holds accounts with any subscription-entitlement history, not only currently active subscriptions, until retention/cancellation handling is approved. Forward-only migration `20261206122400` replaced the corrected preflight functions in the isolated local DB without resetting data. The updated subscription-history hold is covered by pgTAP.
- Verification after profile editing and deletion-preflight correction: Flutter **253 passed, 2 skipped** (hosted-Supabase credential-gated round trips); `flutter analyze` clean; iOS simulator and Android debug builds passed. Deno **99 passed** with formatting/lint checks clean. Local Supabase migrations `20261206122300` and `20261206122400` applied successfully; `supabase db lint --local` is clean and **82 pgTAP assertions passed**. Rollback-only PostgreSQL smoke previously verified profile/Auth metadata stay in sync and case-insensitive duplicate usernames are rejected. These checks did not deploy or contact hosted Supabase.
- Remaining non-local decisions/dependencies are unchanged: rating initial/K parameters and detailed metrics are not invented; local-only mode results do not become public canonical rankings/activity; policy-held account data needs an approved retention/anonymization rule. The deletion processor cannot see or purge device-local and offline-pending match snapshots, so this must be resolved before claiming all local match data is erased across devices. Store accounts/products/secrets, hosted deployment, support/legal/store materials, signed releases and physical-device verification remain external.

## Continuation verification and subscription/social integration — 2026-12-06

- Refreshed the Premium UI and entitlement integration: weekly/monthly/annual offers are store-catalog driven; the 14-day trial appears only when the repository reports exact duration and account eligibility; purchase requires acceptance of store terms and never grants access without trusted status. Profile subscription access and contextual paywalls are wired. Native StoreKit/Play Billing, products, receipt verification and lifecycle notifications are still absent, so Premium remains unavailable until server verification is configured.
- Added the server-side Premium ledger/status RPC and Free-tier enforcement in migration `20261206121600`; added verified billing grace-period status in `20261206121700`. The activity-feed migration `20261206121800` records idempotent completion events and exposes a privacy-filtered feed for completed Standard/Doubles matches. All three were applied only to the isolated local database; hosted Supabase was not contacted.
- Updated Play to show six launch modes with a single Doubles card and explicit Alternate Visit (V1)/Alternate Shot (V2) choice. Home “Start a Match” now opens the mode selector. Premium-only modes, shared multiplayer, advanced history/scoring, Statistics/Rankings and Friends are gated; essential privacy and account controls remain accessible.
- Friends activity now uses the Supabase repository and filters by current friendship, Premium access, activity visibility and match-result visibility. No fake activity, rankings, or challenges are shown. The feed currently covers completed Standard/Doubles matches only.
- Full Flutter suite: **232 passed, 2 skipped** (hosted Supabase credential-gated round-trip and opt-in local Realtime test; the latter passed separately during the authenticated local smoke). `flutter analyze` passed with no issues. Deno Edge Function suite: **69 passed**. Local database: **46 pgTAP assertions passed**, schema lint clean, and rollback-only PostgreSQL/RLS smoke passed.
- Authenticated local HTTP smoke passed after migrations 216–218: QR/participant/scorer permissions, all six live modes, idempotency, canonical replay, undo, stale concurrency, manager handover, completed history, Shootout deadline/reconnect, Points 12-player historical-rate settlement, and Flutter Realtime delivery to a second authenticated participant. Test accounts/records were cleaned up by the harness.
- The two initial Flutter-suite failures were outdated test assumptions: the Standard flow expected the old direct Home-to-match route and Premium multiplayer was tapped without an active test entitlement. Tests now follow the Play selector, navigate back to Home for basic history, and provide a verified-Premium fixture for the shared lobby.
- Flutter analyzer and `git diff --check` pass. No files were staged, committed, pushed, reset, stashed, or deleted. Existing `env.json` was not opened; no credentials were printed; no hosted Supabase action occurred.
- Final platform compile checks after these changes passed: `flutter build ios --simulator --no-codesign` and `flutter build apk --debug`. Release signing is still unverified.
- Remaining external work: native billing SDK decision/approval, store products and sandbox configuration, Apple/Google transaction verification and notifications, hosted migration review/application, physical multi-device/QR camera testing, privacy/legal review, account-deletion processor/retention policy, canonical public ranking/Elo service, and release signing/submission.
# Latest completion work — 2026-12-07

- Added account-scoped personal match archive synchronization for Standard Snooker, Doubles V1/V2, Points, Century, Team Century, and Shootout. Uploads use stable match IDs, revision checks, event-prefix reconciliation, deduplication, and explicit conflict preservation. These personal archives are deliberately separate from verified competitive results and cannot feed Elo.
- Added an explicit local account-data purge for recognized per-mode files, backups, temporary snapshots, and account-prefixed preferences. Remote deletion remains held by the unapproved retention policy; a migration marks personal archives as a deletion preflight hold.
- Elo supports separate provisional/established K factors and configurable thresholds. Proposed values (1000 start, K 40/20, 20 eligible matches) remain unapproved and unpublished; public ratings remain disabled until policy/publication verification is configured. Points Mode remains excluded.
- Added linked-player, event-derived Century and Team Century personal statistics; Points Mode settlement-event statistics; and Shootout Snooker/time-out statistics. Statistics exclude undone actions and do not count local results as verified rankings.
- Latest local verification: Flutter **260 passed, 2 credential-gated hosted Supabase tests skipped**; `flutter analyze` clean; Deno **100 passed** with format/lint clean; local schema lint clean; **90 pgTAP assertions passed**; rollback-only local backend smoke passed; Android debug APK and iOS simulator builds passed; `git diff --check` passed. No hosted service, migration, production data, store purchase, commit, push, or deployment was touched during these checks.
- Remaining owner/external decisions: approve rating constants and publication policy; approve retention/anonymization policy before server deletion processing; configure Apple/Google/RevenueCat and hosted Supabase; perform external device/store testing; approve legal and store listing drafts. See `EXTERNAL_LAUNCH_REQUIREMENTS.md` and `PRE_LAUNCH_DECISIONS.md`.

## Integrated continuation — 2026-12-07

- Personal archive reconciliation now compares canonical event contents as well as ordered event IDs. Same-ID payload divergence is preserved as a conflict; local upload/device bookkeeping does not create false conflicts. Remote listing pages in stable match-ID order so large owner archives are not limited to one API response. Added regression coverage for divergent shared events and safe retry prefixes.
- Added Doubles V1 Alternate Visit Quick Scoring as a Premium-gated setup choice. It stores one visit event with scorer-reported total/table state and supports undo, replay and local recovery. Alternate Shot V2 remains Detailed because per-pot teammate attribution changes; Quick sessions can switch to Detailed for fouls, referee decisions and final-black clearance. These limitations are disclosed in the flow.
- A previously drafted card-free account-trial path was disabled after reconciling it against the latest owner-approved store-backed trial policy. The UI and app composition expose no account-trial claim, the retained Edge endpoint and repository fail closed, and its migration is a no-op draft. Only eligible Apple 14-day or Google Play 10-day offers can start a trial after the customer selects a plan and authorizes it in the native store. No migration was applied.
- Added an achievements collection from effective recorded evidence and wired it into Profile behind the verified Premium gate. Mappers cover Standard Snooker, Doubles V1/V2, Century, Team Century, Shootout, and Points with account participant checks, undo/replay correction, and self-recorded provenance for local modes. Points completion is participation-only and does not produce a winner badge; manual Century end does not infer a winner. If local history fails to load, the collection discloses incomplete progress.
- Flutter verification after store-only trial and achievements Premium gates: **300 passed, 2 skipped** (credential-gated hosted Supabase round trips); `flutter analyze` reports no issues. Deno Edge Function suite: **106 passed**. iOS simulator build (`--no-codesign`) and Android debug APK builds pass after these final corrections. `git diff --check` and `git diff --cached --check` pass; the index is empty.
- Remaining: the account-trial migration is intentionally a no-op; the private-ranking-default migration remains unapplied. Referral trial extensions are disabled until they can be reconciled with the supported store-offer durations. Doubles V1 Quick remains visit-level and cannot provide per-shot stats; V2 stays Detailed. Realtime/device delivery, real store transactions, hosted migrations, rating-policy publication, retention-policy processing, and physical multi-device testing still require their listed external configuration or approval.

## Current implementation checklist — 2026-12-07

This checklist supersedes the earlier 2026-12-07 account-trial and achievements status above. It classifies the current implementation by evidence; a passing test suite does not mean every PotIQ launch requirement is complete.

### Fully implemented and verified

- **Complimentary account trial:** authenticated, zero-argument server claim; one claim per PotIQ account; server timestamp and expiry; 14 days normally and 21 days only from trusted persisted referral attribution. The client receives no Premium access from the claim response and refreshes the trusted entitlement. No payment method or store authorization is requested. A currently active verified store entitlement prevents a simultaneous account claim; an expired store trial does not consume the separate PotIQ account trial. A native introductory offer remains governed by Apple/Google.
- **Premium authorization and expiry:** the account-trial ledger is private and has no client table grants; `has_active_premium_access()` and `my_premium_entitlement()` include only a current, unexpired account grant. Duplicate claims and client-supplied duration/referral/expiry are rejected. The local rollback-only trial security test passed all 20 assertions, including 14/21-day selection and native/account offer separation.
- **Earned achievements for Free accounts:** the Profile entry remains available after Premium expires. Free sees only evidence-backed earned badges, without locked catalog, progress or category analytics; Premium retains the full collection. Focused widget and navigation tests passed.
- **Profile badge showcase:** Profile displays the selected earned badge, lets the player choose through the achievements collection, and revalidates evidence so an undone/corrected achievement is not displayed as earned. The selection is account-scoped on-device; public-profile synchronization still depends on the privacy/schema decision. Profile and selection-store regressions pass.
- **Mode-adapted quick pot entry across the eight snooker variants:** Standard Snooker and Doubles Alternate Visit retain visit-level Quick Scoring; Doubles Alternate Shot records one acknowledged ball per event, attributes it to the striker, and rotates to the teammate; Points, Century, Team Century, and timed/unlimited Shootout already record individual rule-validated pot actions. This retains ball-on, rotation, event attribution and mode-specific rules rather than collapsing those modes into an unsafe aggregate visit. Focused Doubles tests and Points engine/flow/presentation tests passed; the full Flutter suite passed.
- **Native introductory-trial claim persistence:** moved the existing trial-claim trigger to `AFTER INSERT/UPDATE` so the claim row's immediate foreign key points to an already-created subscription entitlement. The account-trial SQL test verifies a native intro entitlement can be recorded after the separate PotIQ account trial.

### Implemented but not fully verified

- **Account trial deployment path:** migrations `20261207100500`–`20261207100800` have been applied only to the isolated local Supabase stack. The hosted project was not contacted. The local manual pgTAP trial suite passes 20/20; physical-device sign-up, referral attribution and cross-device entitlement refresh still need testing after a reviewed hosted deployment.
- **Rewards ledger:** migration `20261207100700`, trusted referral eligibility, service-only reward processing, and append-only ledger code are implemented. Deno tests and the local rollback-only SQL security test pass (5 and 16 assertions respectively). Market-specific loyalty values and real reward issuance remain unconfigured or unverified.
- **Existing app/store billing:** weekly/monthly/annual RevenueCat purchase, restore, and trusted verification paths remain code-complete from prior work, but Apple/Google products, RevenueCat credentials, real sandbox purchases and store lifecycle events have not been verified.

### Partially implemented

- **Quick Scoring controls:** the mode-adapted input path is present across all eight snooker variants, but aggregate visit scoring is intentionally limited to formats where a visit can be represented without losing required attribution or referee decisions. Doubles Alternate Shot records one acknowledged ball per event and rotates to the teammate; referee decisions and final-black clearance continue through their explicit controls. A `matches.scoring_method` field and row mapping were added for empty Doubles matches in migration `20261207100900`; the migration and repository contract were verified on the isolated local stack. The intended hosted Supabase project has not been checked or migrated, so remote persistence remains deployment-unverified.
- **Account-trial onboarding discovery:** the claim action is reachable from Premium-gated feature screens. The account trial is not silently auto-claimed at registration; initial signup and cross-device UX still need real-device verification.

### Not started

- The broader PotIQ release candidate remains incomplete beyond the focused work recorded in this checkpoint. Club features remain deferred; public ranking publication remains disabled pending approval; Points Mode remote event sync, physical-device multiplayer flows, and complete store/release verification remain outstanding as recorded in the sections above and external requirements checklist.

### Blocked by external dependencies

- Hosted Supabase deployment and verification require migration review and explicit hosted-environment authorization. No hosted changes were made.
- Native store products, RevenueCat public/server configuration, Apple/Google sandbox accounts, signed distribution builds, and physical iOS/Android testing require the owner's store and device setup. No credentials were accessed and no real purchase was made.
- Country-specific Pakistan loyalty amounts, final privacy/retention policy, rating publication policy, and store/legal approvals still require owner or external review; code does not claim those approvals.

### Verification for this update

- Full Flutter suite: **309 passed, 2 skipped** (credential-gated hosted Supabase checks); `flutter analyze`: clean.
- Deno Edge Function suite: **115 passed**; Deno format, lint and type checks for Free Trial and Rewards passed.
- Local rollback-only SQL: **20 account-trial assertions** and **16 rewards security assertions** passed. Only local migrations `20261207100500`–`20261207100800` were applied; existing local data was not reset, and hosted Supabase was not contacted.
- The local database still reports **one active native Premium test entitlement**; the four additive migrations and rolled-back SQL fixtures preserved it.
- `supabase db lint --local` exited successfully but reports two non-blocking unused local-variable warnings in the already-applied local `process_subscription_rewards()` definition. The source migration draft has those unused declarations removed; the local database would need a later additive refresh if zero-warning schema lint is required.
- `git diff --check` passed. No files were staged, committed or pushed.

## Continued execution checkpoint — 2026-12-07

This checkpoint adds evidence from the current continuation. It does not replace the outstanding items above or declare the release candidate complete.

### Fully implemented and verified in this checkpoint

- **Profile badge showcase integration:** the PlayerShell now supplies account-scoped evidence to the Profile preview and collection route. Navigation coverage confirms the actual Profile tab renders earned badges. Focused navigation and scoped analysis pass; the earlier badge collection suite passed 8 tests.
- **Doubles event timing:** effective physical-action events now persist optional elapsed milliseconds in local snapshots; Supabase row mapping uses the existing `scoring_events.shot_duration_ms` column. Doubles V1 aggregate visit events intentionally do not invent individual shot timings; Doubles V2 records its acknowledged one-pot actions. Undo/replay retains the same source event evidence. Focused Doubles persistence/recovery and row-mapping tests pass; a credential-backed remote round-trip was not run in this checkpoint.
- **Doubles timing analytics:** the Premium Statistics dashboard derives attributed average, median, fastest and longest recorded-action time from effective Doubles events, discloses that this measures event-entry elapsed time rather than precision physical-shot duration, and handles the no-data state. Fourteen scoped Statistics tests and scoped analysis pass.
- **Read-only subscription rewards UI:** the new wallet/history screen is wired from the Supabase composition root through PotiqApp, PlayerShell and Profile. It displays only server-supplied balances, pending configuration, referrals, loyalty progress, redemption status and cursor-paginated history; it cannot issue or redeem rewards. Navigation, screen and repository verification passed **17 tests** together. Actual reward values, real issuance and store-compliant redemption remain unconfigured.
- **Dedicated scoreboard and referee controls:** the separate scoreboard shows the effective last-five event list, recorded durations for Standard and Doubles, and signed Points player/T balances; shared Standard, Points and Shootout controls expose audited Snookered/Escape observations. A review found Doubles timing had not been copied into the scoreboard view model; the mapper now preserves it and has an undo-filtering regression. Points green/red/neutral score colors now also have direct widget assertions. The focused combined Flutter regression group passed **81 tests** and the updated dedicated scoreboard suite passed **9/9**.
- **Native/account trial overlap protection:** migration `20261207101000` serializes native and complimentary trial claims and rejects overlapping active access while preserving separate future eligibility after expiry. Local rollback-only pgTAP coverage passed **22/22**. The local entitlement table still contains exactly **one active or trialing Premium test entitlement**.
- **Doubles setup persistence:** migration `20261207100900` persists the selected scoring method independently of first-event inference. Its rollback-only local pgTAP contract passed **3/3**.
- **Trusted snooker reducer:** Deno reducer tests for Fluke, marker clearing, multiple-red annotations, Break-off, escape/replay and related Standard/Doubles cases passed **19/19**.
- **Product rule documentation:** `SCORING_RULES.md` and the in-app Points/Shootout rulebooks reflect the approved per-physical-shot Shootout clock reset, Points seat ordering, and final-bill allocation decisions. Focused rulebook tests pass.
- **Points final settlement dashboard and history:** local and shared completed-match flows now open the separate final settlement view after the actual bill is entered. The view shows negative-player payables after capped equal surplus redistribution, separately preserves original balances, discloses an uncovered shortfall without charging positive players, and can reopen from saved match history. Points frame rates, T history, departures, full match detail navigation, and one prospective T change remain in gameplay history. T guidance and the optional estimate calculator are included in setup/rulebook content. Focused Flutter and server reducer/index tests pass; real authenticated multiplayer/database execution remains unverified.
- **Points randomized opening and fixed visual seats:** local match creation shuffles once with secure randomness; shared match creation shuffles in the server-owned canonical opening snapshot. Persisted opening order is reused through event replay/reopen. Fixed seat numbers are independent from frame ranking and turn order; the prior frame leader opens the next frame, score ties retain prior ranking order, and a boundary join reuses a vacant seat without changing other players' positions or exceeding 01–12. Legacy snapshots recover seat numbers without reshuffling. Scoreboard and live player bars use the stable seat assignments and independently highlight the current striker. Local and server tests cover 2–12 players, one-time shuffle, scores/balances, departure/join, history, replay and rotation.
- Migrations `20261207100900` and `20261207101000` were applied only to the isolated local Supabase database. No hosted database was contacted or modified; no reset was run.

### Partially implemented / in progress

- **Count-up timing coverage:** Standard, Shootout and Doubles retain their existing event-based timing paths. Local Points shows a count-up timer and persists elapsed time on eligible physical-shot events through restore, undo and replay. Shared Points derives the timer anchor from canonical server event timestamps, recalculates after app resume, and keeps that anchor through refresh/reconnect. Century and Team Century persist physical-action elapsed time through replay/recovery and show event-entry timing in live history, match details, and their Premium statistics dashboards. Shared Standard, Doubles, Century and Team Century now derive a `Since last scoring event` display from persisted server `created_at` timestamps, excluding undone actions and retaining corrected event anchors. These are scorer-entry/event-entry timings, not precision physical-shot measurements; authenticated multi-device clock-skew verification remains outstanding. Aggregate Quick visits do not claim per-shot data.
- **Shootout self-scoring allowance:** the approved rulebook defines clock/timeout behavior and role-based scorer authorization, but contains no special self-scoring allowance, numeric allowance or distinct self-scoring permission rule. No extra allowance has been invented; this exact behavior remains an owner decision while ordinary authorized scorer controls continue to work.

### Verification for this checkpoint

- Focused Flutter regression group: **81 passed**; Doubles recovery/persistence rerun: **11 passed**.
- Rewards Profile integration, wallet UI and repository tests: **17 passed**.
- Updated dedicated scoreboard suite: **9 passed**.
- Deno snooker reducer regression: **19 passed**.
- Local rollback-only pgTAP: Doubles scoring method **3/3**; trial overlap/security **22/22**.
- Local Supabase schema lint exited successfully after migrations 009/010. It reports only the two previously recorded unused-variable warnings in the already-applied local `process_subscription_rewards()` definition; no new lint issue was reported.
- Final verification after this checkpoint's integrations: full Flutter suite **373 passed, 2 skipped** (credential-gated remote Supabase tests); `flutter analyze` reported no issues; the complete Deno Edge Function suite passed **117/117**. The two skips do not verify hosted Supabase.
- No files were staged, committed, pushed, deployed, or applied to hosted Supabase. The local Premium test entitlement was preserved.

### Latest regression verification — Points seat and settlement correction

- Points-focused Flutter regression group: **56 passed**. Coverage includes one-time randomization over 2–12 participants, persisted order through reload/replay, fixed bars under intentionally different score/bank ordering, active-player highlighting, frame leader/tie rotation, departure seat reuse, and saved settlement navigation.
- Points reducer plus live Edge Function index tests: **25 passed**. Deno’s full Edge Function suite: **117 passed**. `deno fmt --check functions` and `deno check functions/live_match/index.ts` passed.
- Full Flutter suite: **356 passed, 2 skipped**. The two skips are credential-gated external Supabase round trips. Full `flutter analyze` completed with **no issues** after the shared scoreboard ordering helper correction.
- Shared-mode tests use fake/local repositories; this checkpoint does not claim a genuine multi-account authenticated multiplayer session or a hosted Supabase round trip. `git diff --check` passes.

### Continuation verification — Points ordering and timing across modes — 2026-12-07

- Points opening order is randomized once and persisted locally or in the server-owned shared snapshot. Fixed seat numbers remain separate from frame rank/turn order; seat ordering is tested through score/bank changes, frame rotation, departures/rejoins, replay/recovery, and a restored shared snapshot. The active seat highlight transitions without moving the bars.
- Local Points, Century and Team Century now display count-up event-entry timing and persist durations through local snapshots, undo/replay and recovery. Their statistics dashboards consume only recorded durations. Shared Points uses canonical `events[].atMs`; shared Standard, Doubles V1/V2, Century and Team Century use existing server-owned match/event timestamps and exclude undone scoring events. Shootout's countdown was not changed.
- Focused regression batches passed: Points/order/presentation/statistics **92 passed**, Century/Team Century plus scoreboard **38 passed**, and shared timer/gameplay/repository suites **36 passed**. A separate Statistics widget regression passed; these focused counts overlap and are not additive.
- Final full Flutter suite: **373 passed, 2 skipped** (credential-gated Supabase round trips). `flutter analyze` reported no issues. Full Deno suite: **117 passed**. `git diff --check` was rerun after the final implementation.
- The tests use local/fake repositories; genuine authenticated multi-device behavior, clock-skew alignment between devices, physical-device verification, and hosted Supabase behavior remain unverified. No Supabase schema or migration changed in this continuation; no hosted database was contacted.

### Continuation verification — local multiplayer simulators and beta readiness — 2026-12-07

#### Completed and verified in this continuation

- Ran the Flutter app on two iOS simulators against the isolated local Supabase project with two separate authenticated Free accounts. A Standard Snooker lobby was created, joined with its backup code, approved as a second scorer, and started by the manager. The lobby displayed its QR invitation; camera-based scanning was not available between simulator windows.
- From the actual gameplay screens, a legal red/colour sequence synchronized between devices. A ball-on violation was rejected by the server, a legal scoring action synchronized to both devices, and undo restored the same score on both. The current manager handed management to the approved scorer; the handover event appeared in shared history, the second device showed manager controls, and that new manager successfully submitted another action which synchronized to the original device.
- Simulator testing exposed stale lobby content after returning from gameplay. Refresh and route-return now perform a canonical read and replace the old realtime subscription. The simulator showed the current `live` status and event sequence after refresh. Added widget regressions for stale-snapshot refresh, manager-initiated handover, and absence of the unusable non-manager take-over action.
- Premium Statistics simulator review exposed a Shootout identity mismatch: result charts and break milestones used `user:<id>` where the match slot lookup expects the raw account ID. Corrected all three lookups and added a completed-result attribution widget test. The existing dashboard uses saved player records and displays a no-trend state when there is insufficient history.
- Shootout's per-legal-pot 15-second reset and Standard's extended best-of/custom selector remain covered by focused engine/widget tests. Free-tier tests cover Standard and both Doubles lobby entry points, Free mode restrictions, and basic statistics; actual simulator review previously confirmed the preset selector and Free mode gates.
- Final full Flutter suite: **395 passed, 2 skipped** (credential-gated hosted Supabase repository checks). Final `flutter analyze`: **no issues**. `git diff --check`: **passed**.

#### Still outstanding / not verified by this run

- The two-device run used the backup code, not a camera scan of the displayed QR. It exercised Free-to-Free Standard only. Camera QR joining, Free-to-Premium and Free Doubles live play, Premium-only live gameplay in Century/Team Century/Shootout/Points, viewer denial, network interruption/reconnect, automatic stale-manager failover, and authenticated multi-device timer behavior still require dedicated simulator/device runs.
- The Standard test match remains live and was not completed. Completed-match history was therefore not inspected from both participants' actual history screens in this run. Local simulator test matches and their events were left intact; no local data was deleted or reset.
- The dashboard attribution correction passed widget tests after the simulator observation; the Premium simulator was not restarted/hot-reloaded after that final code edit.
- No physical device, hosted Supabase, RevenueCat, Apple/Google sandbox purchase, release-signed build, TestFlight, or Play internal track was exercised here. The existing active local Premium test entitlement was not changed. No migration, schema, hosted setting, commit, push, or deployment occurred.

#### Private beta preparation — remaining concrete steps

1. Review and explicitly authorize a non-production hosted Supabase target and the additive migration/function deployment; verify its schema, RLS, Auth callbacks, Realtime publication and Edge Function secrets before testing. Do not point a test build at the local Docker endpoint.
2. Create a separate protected beta build configuration with the hosted HTTPS `SUPABASE_URL` and public anon/publishable `SUPABASE_ANON_KEY`; configure RevenueCat iOS/Android public SDK keys through protected build settings. Keep service/webhook/API secrets only in Supabase function secrets. `local_env.json` is for local development and `local_env.example.json` is a placeholder template.
3. Configure Apple App Store Connect and Google Play subscription products/offers, RevenueCat product/entitlement mapping, sandbox testers and lifecycle webhooks; confirm the store-returned localized prices and supported 14-day Apple / 10-day Google trial offers. No real purchase should be used for verification.
4. Configure existing app records, release signing, provisioning/Play App Signing, TestFlight and Play internal-testing tracks. Confirm callback/deep-link, email delivery and public HTTPS policy/support URLs using the external requirements checklist.
5. On physical iOS and Android devices, repeat camera QR joining and the full permissions/scoring/undo/reconnect/handover flow. Cover Free-to-Free, Free-to-Premium, both Doubles formats, all Premium live modes, completed participant history, and real store sandbox lifecycle. Check audio and background/resume behavior.
6. Resolve the owner/legal decisions recorded in `PRE_LAUNCH_DECISIONS.md` and `STORE_LISTING_AND_LEGAL_DRAFTS.md`: Elo formula/calibration and publication approval, privacy/retention and deletion treatment, incomplete snooker/Shootout rule choices (including self-scoring allowance), trial eligibility edge cases, and legal/support/store listing approval. Apple price targets have been configured as documented; review actual store-returned localized values before sale. Do not represent draft terms as approved.

The existing uncommitted and untracked worktree remains unstaged and preserved. This checkpoint is not a private-beta release approval.

## Multiplayer verification follow-up — 2026-12-07

This section updates only the multiplayer and beta verification status above. Backend/API evidence is kept separate from actual gameplay-screen verification.

### Verified in this continuation

- **Mixed-tier Standard Snooker UI:** on two iOS simulators with separate authenticated accounts, a Premium host created a best-of-one shared match and a Free account joined using the backup code. The host approved the Free participant as scorer and started the match. Pots synchronized in both directions; the match was completed at 46–0 after 13 events.
- **Completed Standard history:** the Free participant could reopen the completed shared gameplay and its full event history; the host's “Your shared matches” list also showed the completed match. The Free participant's ordinary local Standard History page still showed no local match. To make the existing shared record discoverable from History without copying or rewriting data, Standard History now has a “Shared match history” entry that opens the existing shared archive. A widget regression verifies the empty-local-history path. The new navigation change has not yet been rechecked on a rebuilt simulator.
- **Local authenticated multiplayer backend:** the loopback-only HTTP smoke passed across Standard, Doubles V1, Doubles V2, Century, Team Century, Shootout, and Points. It verifies QR-token request/approval/start, authorized scoring, participant and viewer scoring denial, outsider denial, idempotent append, canonical read/replay, undo, and completed status/history. For Points it verifies 12 active players plus a separate viewer, randomized opening-order persistence, two complete 147 breaks, historical point/T rates, one frame-boundary departure and replacement, final club-bill allocation, and zero-sum settlement.
- **Concurrency and reconnect at backend/client integration level:** the harness passed same-sequence append serialization (one commit and one stale rejection), undo after the race, concurrent heartbeat manager election after a stale heartbeat, completion/history under the elected manager, Shootout timeout at its canonical deadline followed by a second scorer read, and the Flutter Supabase Realtime client receiving a higher event sequence from another authenticated account.
- **Lobby snapshot protection:** a stale lobby snapshot regression is fixed by retaining the same-match snapshot with the greater event sequence/status. The focused regression verifies a canonical refresh is not replaced by an older stream emission.
- Focused Flutter history/lobby/shared-gameplay tests: **40 passed**. The full Flutter suite after the History navigation addition passed **396 tests with 2 credential-gated skips**. `flutter analyze`: **no issues**. Latest Deno live-match suite: **72 passed**. `git diff --check` is rerun after this documentation update.
- The local smoke harness uses short-lived generated accounts and cleans only those accounts and their test matches; the existing local Premium test entitlement was not modified. It uses synthetic entitlement rows only for its generated Premium test identities. No hosted Supabase, migrations, production data, purchases, credentials, or external services were touched.

### Still outstanding before private beta

- **UI gameplay by mode:** full multi-device gameplay-screen verification for both Doubles formats and Century, Team Century, Shootout, and Points remains outstanding. The local HTTP smoke verifies reducers/repositories and the live endpoint, but it is not proof that each actual UI flow is correct. The existing Standard mixed Free/Premium UI run is the only completed cross-device gameplay run in this checkpoint.
- **Free-to-Premium Doubles UI:** backend mixed-roster tests passed for both Doubles formats; the simulator-created Doubles V1 join request was left pending and was not approved/played. Doubles V2 UI was not exercised.
- **View-only UI:** backend scoring denial passed for a view-only participant in each shared mode. Actual UI denial/control hiding has not been verified across devices/modes.
- **Network interruption:** canonical second-device read and realtime delivery passed, but no physical/simulator network-offline interval was induced. Reconnect, offline queued scoring, duplicate retry, and history recovery should be verified from actual screens.
- **Manager handover:** concurrent backend heartbeat election after a stale manager heartbeat passed. The app UI's automatic failover after a manager disappears has not been verified. Manual handover and scoring were exercised in the earlier Standard simulator session.
- **QR camera:** a backup code was used; camera scanning the displayed QR was not tested.
- **Simulator UI access:** three iOS simulators were booted, but the UI automation could not bind their Simulator windows (`cgWindowNotFound`). A read-only `simctl` inventory succeeded. A second local Premium account has now been created through the local authenticated account-trial RPC; the original local Premium test entitlement remains intact.
- The `live_match_lobby_screen.dart` snapshot guard and the new Standard History shortcut need a fresh simulator rebuild/pass. Device UI work requires restoring simulator window control or using the manual acceptance steps in `PRIVATE_BETA_RUNBOOK.md`.

### Remaining external setup and owner actions

- Before beta, configure an isolated hosted test Supabase target and authorize review/deployment of migrations/functions there. Configure hosted Realtime, Auth callbacks/email delivery, Edge Function secrets and non-local HTTPS app configuration. Do not use loopback URLs in external builds.
- Create Apple/Google sandbox testers and signed iOS/Android beta build credentials. The Apple products and RevenueCat mappings/prices are configured, but Apple product metadata and review screenshots still need completion; the Account Holder must exclude EU and deferred China from the existing monthly product. Configure Google Play weekly/monthly/annual products and its RevenueCat app connection. Verify purchases/restores using store sandbox accounts. No native store introductory trials are configured; the separate 14/21-day complimentary account trial is not a store offer.
- Complete physical iOS and Android checks for camera QR, cross-tier joins, both Doubles formats, all Premium modes, viewer controls, timers, reconnect, failover, history, background/resume and sound.
- Resolve owner/legal decisions already recorded in `PRE_LAUNCH_DECISIONS.md` and `STORE_LISTING_AND_LEGAL_DRAFTS.md`, including rating/publication parameters, account retention/deletion policy, remaining referee-dependent rules, subscription pricing by region, and legal/support/store copy approval.
- Private beta still requires the existing release-readiness checklist: hosted test configuration, signed builds, tester entitlements, store-track setup, policy/support URLs, and completed device acceptance. Commercial launch additionally requires production store/backend configuration, approved policies, purchase lifecycle verification, and store review.

No files were staged, committed, pushed, deployed, or applied to hosted Supabase. Existing local work and the local Premium test entitlement remain preserved.

## 2026-12-07 — Private beta preparation checkpoint

### Locally completed

- Added [`PRIVATE_BETA_RUNBOOK.md`](PRIVATE_BETA_RUNBOOK.md) with manual UI acceptance steps for shared-history navigation, stale snapshot handling, mixed-tier Standard/Doubles, all Premium modes, viewer denial, reconnect, manager failover, QR camera flow, entitlement boundaries and Shootout device behavior.
- Prepared [`cueiq_mobile/beta_env.example.json`](cueiq_mobile/beta_env.example.json) as a placeholder-only template. Ignored `beta_env.json` is not created until the owner supplies the isolated hosted beta URL/public key and RevenueCat public SDK keys.
- Added explicit Android camera permission for QR scanning. The iOS camera usage string already exists.
- Replaced Android release's debug-key fallback with an ignored `android/key.properties` upload-key configuration. A release task now fails clearly until all four required fields are configured. No keystore or signing password exists in the checkout.
- Created and authenticated a second local QA account against loopback Supabase and claimed its complimentary 14-day Premium entitlement through the server RPC. Credentials are in mode-0600 ignored `cueiq_mobile/local_test_accounts.json`. The original local Premium test entitlement is unchanged.
- Updated `PRE_LAUNCH_DECISIONS.md` and `EXTERNAL_LAUNCH_REQUIREMENTS.md` to distinguish complimentary account trials from native store trials. Current DB policy rejects overlap but permits sequential use; owner approval is needed on whether to prohibit sequential trial stacking.
- Refreshed `EXTERNAL_LAUNCH_REQUIREMENTS.md`: 41 local migrations through `20261207101300`. The beta-only migration/function procedure is prepared; no hosted project was linked or contacted.

### Still unverified or externally blocked

- Simulator UI automation remains blocked by window binding (`cgWindowNotFound`). The shared-history UI link and stale-snapshot guard still require manual checks from the runbook.
- No hosted beta Supabase project, SMTP, Auth redirects, Realtime config, server secrets or deployed Edge Functions have been configured. The migration sequence and dry-run review are prepared but not applied remotely.
- No TestFlight or Play internal build was signed or uploaded. iOS signing/team/app record and Android upload keystore/Play setup require owner-controlled configuration.
- Physical camera QR, cross-device modes, network interruption, failover, store sandbox lifecycle and audio tests remain outstanding.

### Verification for this checkpoint

- Second local account: authenticated; `claim_account_premium_trial()` returned `started` for 14 days; `my_premium_entitlement()` returned active. The existing local Premium entitlement was preserved.
- `flutter analyze`: no issues after the Android Gradle/permission edits.
- `flutter build apk --debug --dart-define-from-file=local_env.json` passed; the packaged debug manifest contains `android.permission.CAMERA`. `flutter build appbundle --release` without upload-key properties failed with the expected safe configuration error. `flutter analyze` remained clean. The full Flutter suite and backend smoke suites were not repeated because gameplay/backend source behavior did not change.
- No files were staged, committed, pushed, uploaded, deployed, or applied to hosted Supabase.

## Hosted beta and signing follow-up — 2026-12-08

### Completed and externally verified

- The owner-designated Supabase target was authenticated and rechecked as project `potiq-beta`, ref `cpklabvgvfhhvbpdlkmb`, production branch. Before deployment, read-only checks found zero Auth users, zero public base tables, and no remote migration ledger. The owner explicitly designated this empty project/branch for beta.
- Applied the 46 reviewed, additive repository migrations to that project only. Read-back confirmed all 46 remote versions match local migration history. No reset, seed push, Vault change, or other project was targeted. `supabase db lint --remote` passed for `public,private`. The new forward migration `20261208100200_fix_rewards_loyalty_rate_lookup.sql` corrects the subscription loyalty milestone lookup; local pgTAP now passes 165 assertions.
- Deployed and then verified three authenticated app-facing Edge Functions on that beta project: `free_trial`, `live_match`, and `rankings` (`verify_jwt=true`). No other project was deployed to.
- RevenueCat browser OAuth now verifies as authenticated for the existing PotIQ project only. The existing App Store app SDK key matches the ignored local iOS public SDK key. Existing weekly/monthly/annual App Store products and a current three-package offering are present; no products were created. RevenueCat has no webhook configured. Supabase runtime/system secrets are present, but no custom RevenueCat or processor secrets have been configured.
- App Store Connect read-only review confirmed the existing weekly, monthly and annual products remain `Prepare for Submission`, with localized name/description and review notes. A review-image attachment is present on each product; the browser preview rendered as a blank thumbnail, so image content/provenance is not fully verified. No product was submitted for review.
- The monthly product is available in 14 regions; weekly and annual show 11. Monthly market restriction remains an Account Holder action and is not changed here.
- Apple signing blocker is resolved per owner report and this run: built signed release archive `cueiq_mobile/build/ios/archive/Runner.xcarchive` (212.4 MB) and IPA `cueiq_mobile/build/ios/ipa/cueiq_mobile.ipa` (30.8 MB), with existing Team ID `4252M7VHJ4`, bundle ID `com.cueiq.cueiqMobile`, version 1.0.0/build 1. This archive includes the approved branded launch screen. Nothing was uploaded or submitted.
- Built local Android debug APK `cueiq_mobile/build/app/outputs/flutter-apk/app-debug.apk` (217,365,448 bytes) against the hosted beta Supabase config. It can be sideloaded for manual testing; Google Play Console remains deferred.
- Created ignored `cueiq_mobile/beta_env.json` with the approved hosted Supabase HTTPS endpoint, only its public anon client key, the existing iOS RevenueCat public SDK key, and an empty Android RevenueCat key. The service-role key is excluded. The file is Git-ignored. Android beta backend connectivity is configured; native Android billing is not configured while Google Play setup is deferred.
- `git diff --check` passed. All existing unstaged/untracked project changes remain unstaged and preserved; nothing was committed or pushed.

### Still outstanding / external testing required

- Hosted RevenueCat purchase verification is not live yet: no RevenueCat webhook exists and no custom `REVENUECAT_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`, product allowlists or entitlement ID are set in the beta project. Do not deploy `premium_billing` until these real values are configured. No sandbox purchase, restore, cancellation, expiry, refund, revocation, or webhook lifecycle was exercised.
- The three product screenshots are attached in App Store Connect, but the displayed thumbnail did not render enough detail to verify that it is a genuine PotIQ app capture. Review screenshot provenance/content remains to be checked before product review.
- Monthly availability must be reduced from 14 to the owner-approved 11 regions. This requires Account Holder permissions. iOS sandbox tester setup and an authenticated beta test account are also required for end-to-end purchase and app-history testing.
- Auth confirmation email delivery, production/beta redirect URL configuration, SMTP, real-device QR camera flow, physical cross-device gameplay, and notification/background lifecycle remain unverified. The hosted Auth user count was empty before migration deployment; no QA user or local QA history was changed by this work.
- Google Play product/store configuration, Android RevenueCat key, and Play internal track remain deferred until the owner confirms account activation.
- The 415-pass/2-skip Flutter suite and clean analyzer result were recorded before this hosted-only configuration round; source Flutter code did not change in this round. The SQL migration was subsequently covered by 165 local pgTAP assertions, and the hosted schemas passed lint.
- Re-ran the full Flutter suite after producing the beta artifacts: **415 passed, 2 credential-gated skips**. Re-ran `flutter analyze`: **no issues**. Inspected the compiled Android kernel blob and iOS AOT binary without printing configuration values: both contain the hosted beta project reference, and neither contains either ignored local Supabase endpoint. `git diff --check` and cached diff check passed; no staged changes.

## Hands-on simulator QA checkpoint — 2026-12-08

### Verified in this session

- Launched the existing iOS app on the **iPhone 16 Pro simulator** using the ignored beta build configuration. Flutter/Supabase initialization completed and the app rendered its sign-in screen; this verifies app startup with the beta configuration, not an authenticated backend request.
- Interacted with **Forgot password** and **Create account**. Empty submission surfaced the required email, display-name, username, and password validation messages. The reset email was not sent and no account was created.
- Visually inspected the registration screen. It rendered in the dark PotIQ style; the current debug build shows the Flutter `DEBUG` ribbon. No screenshot was saved as a repository artifact.
- The Android API 37 emulator reached boot-complete and ADB detected it. `flutter run` successfully built `build/app/outputs/flutter-apk/app-debug.apk`, but APK installation failed because the emulator package service returned `Broken pipe`. A single retry was stopped after it remained stalled; Android UI behavior is unverified.
- No gameplay, match history, rankings, social, entitlement, purchase, QR, or authenticated multiplayer journeys were reached. No game code issue was reproduced, and no code was changed in this QA checkpoint.

### Still blocked or outstanding

- The desktop computer-use service timed out repeatedly after the iOS registration checks, preventing further iOS interaction and all Android screen interaction.
- The stored Premium QA account belongs to the isolated local Supabase test environment. It is not a beta account; do not assume it can sign into the beta project. Use the local environment for that account or provision a separately authorized beta QA identity before beta-authenticated scenarios.
- Continue the hands-on runbook once UI automation is available: authenticate, exercise each mode and requested configurations, inspect history/statistics/entitlements, and perform multi-device multiplayer/reconnect checks. Physical device and store sandbox checks remain separate.
- No project files other than the QA/progress documentation were changed in this checkpoint. No data, account, entitlement, migration, or hosted setting was changed; no purchase, upload, commit, push, or deployment occurred.

## Hands-on QA continuation — 2026-12-08

### Interactive checks observed

- Reused the already signed-in simulator session and kept its existing match/account data read-only. The visible simulator was **iPhone 16 Plus, iOS 18.6**, not the requested iPhone 16 Pro. The Play screen showed Standard Snooker, Doubles, Century, Team Century, Shootout and Points, with History/How to Play actions and QR entry affordances. Standard Snooker visibly listed best-of 1, 3, 5, 7, 9, 11, 13, 17 and Custom.
- Opened a completed Standard match and its Match History earlier in the session; the completed score and event list rendered. This was inspection only: no score, undo, or match data was changed.
- The Statistics tab initially showed a loading indicator, then displayed actual saved-record KPIs, performance progression, match outcomes, six mode selectors and date filters. The selected record set displayed 8 played, 13% win rate, highest break 28, and 54 pots. These were observed account statistics, not sample data; their source set was not independently reconciled during this UI pass.
- Friends rendered empty friend/request/activity states plus player search. Profile rendered account identity, an earned Shootout badge, badge-selection control, edit-profile and Premium entry points. No search, profile edit, badge selection, or subscription action was submitted.
- Android API 37 booted and ADB detected the emulator. Streamed install returned a package-service `Broken pipe`, but `adb install --no-streaming -r` installed the existing debug APK successfully without clearing app data. Android Studio's emulator view could not be brought into the computer-use surface, so Android app launch and rendered UI remain unverified.
- A read-only beta Auth settings request returned HTTP 200, signups enabled, and email auto-confirm disabled. No hosted identity was created and Auth configuration was not changed. The owner will supply two dedicated beta QA email addresses; account creation and authenticated multiplayer remain pending those addresses and inbox confirmation.

### Defect found and corrected

- Shared non-Shootout snooker event-time and Points shot-time displays did not catch up after canonical reconnect updates when the persisted timestamp anchor remained identical. Both displays now refresh from their anchor on every widget update, so reconnect/app-resume snapshots recalculate elapsed time without resetting the anchor. Focused tests cover same-anchor reconnect catch-up.
- The current full Flutter suite reports **422 passed, 2 credential-gated skipped, 0 failed**. The earlier 415-pass report is a different repository/test snapshot; the current suite contains additional test cases and matches the earlier 422-pass checkpoint. The two skips remain Supabase-credential-gated. Focused timing tests passed (9 tests); the Doubles lead tests passed after replacing `pumpAndSettle` on the perpetually ticking screen with finite animation pumps.
- `flutter analyze`: no issues. `git diff --check`: passed.

### Still outstanding

- The requested iPhone 16 Pro authenticated flows, Android visible UI, QA accounts, complete scoring journeys, both Doubles formats, Points, Shootout, Pool, Free/Premium mixes, viewer denial, synchronization, undo, reconnection, failover and both-participant history still require authenticated identities and device UI access. No real purchase was attempted.
- No screenshots were saved as repository artifacts. Simulator screenshots were visually inspected during the QA session; all existing working-tree changes, local Premium entitlement, hosted data, migrations, and user changes were preserved.

### iPhone 16 Pro follow-up

- Rechecked the requested **iPhone 16 Pro / iOS 18.6** simulator. Home rendered the dynamic greeting, Premium trial-days indicator, Start a Match action, shortcuts and ranking-eligibility widget. Statistics loaded from that simulator account and showed 2 played, 50% win rate, highest break 15, 47 pots, and correctly withheld a trend until there are enough completed results.
- Interactively opened Standard setup without starting a match. The selected options were Best of 1, 3, 5, 7, 9, 11, 13, 17 and Custom; Custom opened a numeric field labelled “Custom positive odd frame count” with the 1–32767 range. Opened Doubles format selection and confirmed Alternate Visit and Alternate Shot; Alternate Shot setup rendered all four team slots and scoring-method options. Backed out without creating a match.
- Opened the shared Standard screen and confirmed its available paths: secure lobby creation, QR scan, invite token, or backup code. No lobby was created and no camera permission/scan was invoked because no second beta account or real invite was available.
- The current iPhone 16 Pro Profile screen rendered account identity and profile badge selection. All actions remained read-only; no purchases or edits were made.
- Android install verification was repeated read-only: `adb devices -l` showed the existing API 37 emulator online and `adb shell pm path com.cueiq.cueiq_mobile` returned an installed package path. Android UI is still inaccessible from the available computer-use window.
- On iPhone 16 Pro, Rankings opened with the verified category controls but displayed “Verified rankings could not be loaded. An active Premium entitlement and an available rankings service are required.” Home showed a 14-day Premium trial in the same session. This message conflates entitlement and service availability, so the precise cause remains unconfirmed; no retry or policy change was made.
- Read-only setup inspection on iPhone 16 Pro: Century setup exposed 2–10 player roster, Common/Individual target, 100/200/300/Custom and optional red; Team Century exposed 2/4/6/8 players, equal-team assignment, shared 100/200/300/Custom target and red toggle; Shootout exposed Timed/Unlimited, 15/20/30/Custom duration and 1/3/5/7 frames; Points exposed 2–12 players, planned frames, currency, value-per-point and T-per-player fields. None of these sessions was created or saved.
- Points How to Play and Complete Rules rendered the circular-settlement, T, frame-boundary roster, historical-rate and final club-bill explanations. Expanding “Estimate planned T contributions” displayed only a projected cumulative T-points summary. The requested optional estimator inputs (hourly table cost and average frame duration) and minimum-T/money-buffer outputs were not present in that screen; record this as an implementation gap for a separate approved development task.
- The current Play list contains six modes and no American 8-Ball or 9-Ball entries. Those requested pool journeys cannot be run against this build and are not counted as verified.

## 2026-12-08 — Quick Scoring and TestFlight critical-path checkpoint

### Completed and verified locally

- Quick Scoring remains the numerical scoreboard implementation across the existing compatible Standard and Doubles flows: repeated additions, explicit player/team selection, foul presets/custom fouls, undo, manual winner choice, frame/match continuation, history labeling, multiplayer event path, and visible lead/draw status. The detailed ball-by-ball engine remains separate. This is implementation and automated-test evidence; a complete authenticated Quick Scoring match has not been replayed through the UI in this checkpoint.
- Full Flutter suite: **427 passed, 2 credential-gated skips, 0 failures**. `flutter analyze`: **no issues**. The 415/422/427 figures are from different test snapshots; 427 is the current run and contains the added regression coverage.
- The ignored `cueiq_mobile/beta_env.json` was inspected without printing values. Its URL matches the approved hosted `potiq-beta` project, it has a public client key and iOS RevenueCat public SDK key, and it has no service-role field. It remains gitignored.
- QA Player 1 is now email-confirmed in the isolated beta Auth project after the owner explicitly authorized a one-account bypass. Only that user’s confirmation timestamp was changed; signup policy and other accounts were not changed. The generated password was not retained, and QA Player 2 has not yet been created, so authenticated beta/multiplayer QA remains blocked.
- Added `POTIQ_PRODUCT_ROADMAP.md` with the approved commercial sequence and deferred PotIQ TV, Intelligence, Vision, and Clubs ideas.

### TestFlight status and blockers

- The existing `build/ios/ipa/cueiq_mobile.ipa` and `Runner.xcarchive` are **not suitable beta artifacts**. They identify bundle `com.cueiq.cueiqMobile`, version 1.0.0, build 1, but a binary scan found no approved beta project reference and did find a loopback endpoint literal. Do not install or distribute these artifacts as hosted beta builds. A fresh build must use the ignored `beta_env.json`.
- The archive’s embedded app reports Team ID `4252M7VHJ4`, but local `codesign --verify --deep --strict` fails with `CSSMERR_TP_NOT_TRUSTED`. The current keychain inventory has one valid Apple Development identity for a different team and no valid Apple Distribution identity for `4252M7VHJ4`; no provisioning profile is available in the local profile directory. A correctly signed, uploadable TestFlight archive cannot be produced in this environment until the matching Apple Distribution identity and App Store profile are available in Xcode/keychain.
- App Store Connect’s TestFlight page currently requires sign-in, so its live build/group state could not be refreshed. No build was uploaded, no external review was submitted, and no invitation link was created in this checkpoint.
- The approved Apple bundle identifier and existing build artifacts were preserved. No production deployment, commit, push, migration, or real purchase occurred.

### Next release-critical actions

1. Sign in to the existing App Store Connect/Xcode account for Team `4252M7VHJ4` and make its Apple Distribution certificate/private key plus App Store provisioning profile available locally. Then verify signing before creating a new archive.
2. Build a fresh release with `--dart-define-from-file=beta_env.json`; validate that the produced binary contains the beta project and no loopback endpoint before upload.
3. Recover/set the QA Player 1 password securely and provision the second authorized QA identity; then run the registration/login, gameplay, history and two-account multiplayer smoke journeys.
4. Sign in to App Store Connect to verify current processing, groups, metadata and review status. Capture genuine PotIQ review screenshots and resolve remaining Apple subscription metadata before external review.

Updated: 2026-12-08

