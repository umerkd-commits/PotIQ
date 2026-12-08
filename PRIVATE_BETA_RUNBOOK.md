# PotIQ Private Beta Preparation Runbook

## 2026-12-08 pre-restart checkpoint

The latest continuation instructions are in [`RESUME_AFTER_MACOS_UPGRADE.md`](RESUME_AFTER_MACOS_UPGRADE.md); read that file and the newest dated `PRE_LAUNCH_PROGRESS.md` entry before acting. This checkpoint records the current release-critical state, backup locations and first commands after macOS Sequoia 15.8.3 / Xcode 26.3 activation. Do not retry the IPA rejected under Xcode 16.4 / iOS SDK 18.5. No hosted production change, public review submission, or Google Play setup is authorized by this handover.

Updated: 2026-12-07

This runbook is for the existing `cueiq_mobile` app and existing Supabase project files. It does not authorize or perform a hosted deployment, migration, upload, purchase, or store submission. Use a new non-production Supabase project for beta; never point an external build at localhost or production by accident.

## Current handoff state

- Checkout remains on `main` at `75a345c`; existing work is unstaged and uncommitted. The Android permission/signing prep in this round is also local only.
- The isolated local Supabase project is reachable at loopback and has the repository's 41 migrations through `20261207101300` applied. This proves only local state.
- A second local authenticated QA account was created through the local `claim_account_premium_trial()` RPC. It has a server-authoritative, non-renewing 14-day complimentary entitlement, not a store purchase. Its generated credentials are stored in Git-ignored `cueiq_mobile/local_test_accounts.json` with mode `0600`. The pre-existing local Premium entitlement was left unchanged. Never copy this file to beta or share its contents in chat.
- External beta config template: `cueiq_mobile/beta_env.example.json`. Copy to ignored `cueiq_mobile/beta_env.json` and fill in the beta project URL, public anon/publishable key, and RevenueCat **public** SDK keys. Do not use `env.json` or put service-role/server keys in Flutter.
- `beta_env.json` and `local_test_accounts.json` are Git-ignored. Android now declares camera permission; iOS already has `NSCameraUsageDescription`.
- UI automation could not bind the booted iOS Simulator windows (`cgWindowNotFound`). The shared-history shortcut and stale-snapshot behavior therefore still need the manual checks below; do not infer UI verification from backend smoke tests.

## Manual acceptance checks

Use two separate authenticated beta accounts for Standard and Premium modes, and four accounts for a full Doubles roster. Use the dedicated Free account plus the second Premium account where account entitlements permit. Do not use production identities or real purchases.

1. **Shared history link:** complete a shared Standard match; open **History → Shared match history → match details** on each participant. Confirm the event list, final result and participant identity remain accessible, and that local-only history is not duplicated or rewritten.
2. **Stale snapshot guard:** open the same lobby on two devices. Record the visible event sequence/status; score an action on device A, then background/reopen or reconnect device B. Confirm the higher canonical sequence and completed status never regress to an older stream snapshot or score.
3. **Free-to-Premium Standard:** create a Premium-hosted Standard match, join from the Free account with QR/backup code, grant scorer permission, start, score from both authorized devices, undo, complete, then open shared history from both accounts.
4. **Doubles V1 and V2:** create each format with four distinct identities in the configured slots. Repeat with a mixed Free/Premium roster where allowed. Verify the selected scoring method survives lobby recreation/reconnect, slot rotation is correct, unauthorized/view-only users cannot score, undo is shared, and completed history appears for each participant.
5. **Premium live modes:** separately create and play Century, Team Century, Shootout and Points Mode through their actual gameplay screens with two Premium accounts. Verify each mode's scoring controls, canonical synchronization, undo, completion, and history. For Points, check the same player order and frame/rate/T settlement on both devices.
6. **Viewer restriction:** join as view-only; verify the UI offers no scoring action and attempts through any exposed action path are rejected by the server. Confirm the viewer can still follow canonical score/history.
7. **Reconnect and manager failover:** disconnect the manager device during an active match. On a second participant, reconnect and verify event recovery, timer recovery and a single elected new manager. Restore the old device and confirm it cannot overwrite newer state.
8. **QR camera:** grant camera permission, scan a fresh invitation, join; repeat after denying permission and verify a usable explanation/fallback code. Test iOS and Android.
9. **Shootout device behavior:** test countdown audio, per-shot reset, 3-second transition, overall timer expiry precedence, background/resume, mute, route change and disposal on physical devices.
10. **Entitlement boundary:** use one Free and one Premium account. Confirm Free access to basic Standard/Doubles and their basic history; confirm Premium-only modes, advanced statistics and community gates use verified entitlement. Confirm Premium history is retained after expiry and visible again after verified entitlement restoration.

Record device model/OS, app build, account role/tier, scenario, expected/actual result and redacted logs. Never attach auth tokens, QR tokens, passwords, or raw configuration files.

## Isolated hosted beta setup — prepare first, deploy only after explicit approval

1. In Supabase Dashboard, create a **new, non-production beta project** on PostgreSQL 17. Record its project reference privately. Do not reuse production. Configure Auth, Realtime and Edge Functions for the beta project only.
2. Copy `cueiq_mobile/beta_env.example.json` to `cueiq_mobile/beta_env.json`. Fill `SUPABASE_URL` with that beta project's HTTPS URL, `SUPABASE_ANON_KEY` with its public client key, and the two RevenueCat public SDK keys after RevenueCat setup. Keep this file ignored; do not include it in builds uploaded by another person unless passed through a secure channel.
3. After the owner explicitly authorizes beta migration deployment, authenticate the Supabase CLI, verify the target project reference twice, and inspect the remote migration ledger before applying anything:

   ```sh
   cd /Users/umerkhan/Documents/CueIQ
   supabase link --project-ref <BETA_PROJECT_REF>
   supabase migration list --linked
   supabase db push --dry-run --linked
   ```

   Review the full dry-run against the ordered migration list below and the target project's migration history. If the ledger is unexpected, stop and reconcile it; do not use `db reset`, migration repair, ad-hoc SQL, or a production project. Apply only after explicit approval:

   ```sh
   supabase db push --linked
   ```

   This repository has one linear sequence of 41 forward migrations. Preserve their order and names; do not squash or skip migrations. Latest local migration: `20261207101300_restore_subscription_credit_history.sql`.

   ```text
   20261202180000_standard_snooker.sql
   20261203010000_doubles_match_modes.sql
   20261206120000_friends_privacy.sql
   20261206120100_shared_live_match_foundation.sql
   20261206120200_account_deletion_requests.sql
   20261206120300_fix_live_match_heartbeat_lint.sql
   20261206120400_enable_live_match_realtime.sql
   20261206120500_enforce_live_match_participant_capacity.sql
   20261206120600_validate_live_match_start_roster.sql
   20261206120700_disable_untrusted_live_event_append.sql
   20261206120800_validate_live_mode_roster_shape.sql
   20261206120900_require_server_owned_live_initial_state.sql
   20261206121000_trusted_live_match_event_boundary.sql
   20261206121100_points_boundary_roster.sql
   20261206121200_reinstate_client_opening_state_guard.sql
   20261206121300_auth_profile_bootstrap.sql
   20261206121400_exclude_viewers_from_live_player_capacity.sql
   20261206121500_allow_queued_live_join_requests.sql
   20261206121600_premium_access_boundary.sql
   20261206121700_allow_verified_billing_grace.sql
   20261206121800_friends_activity_feed.sql
   20261206121900_premium_store_verification.sql
   20261206122000_verified_rankings.sql
   20261206122100_multimode_friend_activity.sql
   20261206122200_account_deletion_processor.sql
   20261206122300_player_profile_editing.sql
   20261206122400_account_deletion_preflight_corrections.sql
   20261207100000_elo_provisional_k_factor.sql
   20261207100100_personal_match_archives.sql
   20261207100200_account_deletion_personal_archive_hold.sql
   20261207100300_store_specific_premium_trial_windows.sql
   20261207100400_free_multiplayer_and_standard_custom_match_length.sql
   20261207100500_card_free_account_premium_trial.sql
   20261207100600_rankings_private_default.sql
   20261207100700_subscription_rewards_ledger.sql
   20261207100800_after_insert_store_trial_claim.sql
   20261207100900_doubles_scoring_method.sql
   20261207101000_prevent_overlapping_premium_trials.sql
   20261207101100_friends_display_name_search.sql
   20261207101200_commercial_analytics.sql
   20261207101300_restore_subscription_credit_history.sql
   ```

4. Configure Auth only on beta: approved Site URL and redirects, including the app's `potiq://login-callback` where used; SMTP sender/domain and confirmation/recovery templates. Verify callbacks using beta accounts.
5. Configure Realtime according to the existing migration and verify the match/event publication and RLS using separate owner, scorer, viewer and outsider accounts. Do not weaken policy to make a UI scenario pass.
6. Set server-side secrets through the beta project's Supabase secret manager (or a protected local env file outside Git). Required for RevenueCat verification: `REVENUECAT_API_KEY`, `REVENUECAT_WEBHOOK_AUTH`, `REVENUECAT_PREMIUM_ENTITLEMENT_ID`, `REVENUECAT_WEEKLY_PRODUCT_IDS`, `REVENUECAT_MONTHLY_PRODUCT_IDS`, `REVENUECAT_ANNUAL_PRODUCT_IDS`, and `POTIQ_ALLOW_SANDBOX_ENTITLEMENTS=true` in beta only. Supabase's managed `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `SUPABASE_SERVICE_ROLE_KEY` remain server runtime values; the service-role key must never enter Flutter or a build file.
7. Deploy only after the beta migration is reviewed/applied and required secrets are set. Use `supabase functions deploy <function> --project-ref <BETA_PROJECT_REF>` for `live_match`, `free_trial`, `premium_billing`, `rankings`, `rewards`, `commercial_analytics`, and `account_deletion`. Keep JWT behavior from `supabase/config.jsonc`; do not add `--no-verify-jwt` overrides. Verify each function's negative authorization cases with beta-only accounts.
8. Keep recurring `rewards`/commercial analytics processors disabled until their protected processor tokens and schedules are configured. Do not schedule `account_deletion` processing until the owner approves the retention/anonymization policy; deletion requests may remain in the documented hold state.

### Secure beta Premium access

- Use the normal in-app authenticated complimentary trial claim (14 days, or 21 days only when trusted referral attribution qualifies) for designated beta identities, or an Apple/Google sandbox transaction verified by RevenueCat. The local test account was granted through the local server RPC, not a manual client flag.
- Do not manually insert hosted entitlement rows, grant access from client metadata, use a service key in Flutter, or treat a RevenueCat customer attribute as proof. No real-money purchase is needed for private-beta test access.
- Native store intro offers and complimentary PotIQ trials cannot overlap. Current DB policy permits one trial of each type sequentially after the other expires; owner approval is still needed on whether beta/launch policy should prohibit sequential trial stacking too.

## Store builds and device distribution

- Existing identifiers: iOS bundle `com.cueiq.cueiqMobile`; Android application ID `com.cueiq.cueiq_mobile`. Preserve them.
- Build from `cueiq_mobile/` against the beta HTTPS endpoint, never local loopback:

  ```sh
  flutter build ipa --release --dart-define-from-file=beta_env.json --build-name=1.0.0 --build-number=<INCREMENTING_BUILD_NUMBER>
  flutter build appbundle --release --dart-define-from-file=beta_env.json --build-name=1.0.0 --build-number=<INCREMENTING_VERSION_CODE>
  ```

- **iOS/TestFlight:** owner must verify App Store Connect app record, Apple Developer signing team, automatic signing/provisioning for registered devices, beta review details, tester group and invitation email. Use Xcode/Flutter signing only after account setup. Test sandbox purchases with designated sandbox accounts; no upload was performed.
- **Android/internal testing:** the release Gradle configuration now refuses to sign with the debug key. Create a protected upload keystore outside source control and create ignored `cueiq_mobile/android/key.properties` with `storeFile` (absolute keystore path), `storePassword`, `keyAlias`, and `keyPassword`. Back up the keystore securely. Configure Play App Signing and internal testers in Play Console. Never commit or paste the keystore or properties file.
- **Camera:** Android manifest now includes `android.permission.CAMERA`; iOS provides a usage description. Test runtime grant, denial, settings recovery and backup-code path on physical devices. QR scanning is not confirmed until this is done.
- Do not run the release build until the owner has configured signing. Do not upload either artifact until separately approved.

## Consolidated owner and external checklist

Each item says what to do, recommended choice, and whether it blocks private beta or commercial launch.

1. **Choose isolated Supabase beta project and operator.** Create a new non-production project, confirm project reference/region and authorized migration operator; share the URL/public anon key only through the ignored beta config. **Recommend:** fresh beta project, PostgreSQL 17, separate from production. **Blocks:** hosted private beta, yes; commercial launch, production project setup also required.
2. **Authorize migration and Edge Function deployment.** Review the 41-file ordered sequence and dry-run against the selected beta project's migration ledger; approve the migration push and function deployment as a separate step. **Recommend:** beta-only first, validate RLS and negative cases, then separately review production. **Blocks:** hosted private beta, yes; commercial launch, yes. No database was contacted or changed in this preparation.
3. **Set Auth email and domain configuration.** Provide SMTP sender/service access, SPF/DKIM DNS changes, approved sender address and callback/redirect URLs for `potiq://login-callback` and any HTTPS links. **Recommend:** verified `potiq.ae` sender and HTTPS support/legal URLs. **Blocks:** private beta signup/recovery if email confirmation is enabled; commercial launch, yes.
4. **Configure RevenueCat and store products.** Create/connect RevenueCat iOS/Android apps, Premium entitlement, weekly/monthly/annual product mapping, webhook URL/auth and Apple/Google server notifications. Keep server keys in Supabase secrets. **Recommend:** sandbox products and tester accounts first; store-localized price display; Apple 14-day/Google 10-day store offer only when the store reports exact eligibility. **Blocks:** private beta Premium purchase testing, yes; basic no-purchase beta may proceed using eligible complimentary trial; commercial Premium launch, yes.
5. **Approve trial stacking policy.** Code prevents simultaneous complimentary and native trial access but permits the second trial after the first expires. Decide whether a PotIQ account may ever redeem both sequentially. **Recommend:** one trial total per PotIQ account, while respecting each store's independent eligibility; requires an additional server guard if approved. **Blocks:** private beta if trial claims are in scope; commercial subscription launch, yes.
6. **Confirm weekly and annual prices/plan availability.** Monthly AED 30 / PKR 2,000 are targets, not hardcoded. Approve weekly/annual prices, storefront availability and regional tiers in Apple/Google/RevenueCat. **Recommend:** approve prices before store sandbox acceptance and display only store-returned localized prices. **Blocks:** private beta purchase testing, yes; commercial Premium launch, yes.
7. **Complete Apple TestFlight setup.** Verify app record for existing iOS ID, team/signing/profiles, registered internal testers, beta review information and sandbox users. **Recommend:** internal TestFlight group first, no public external group until the manual acceptance list passes. **Blocks:** iOS beta distribution, yes; commercial iOS launch, yes.
8. **Complete Google Play internal setup.** Verify Play Console app record, app signing, internal track/testers, license testers and protected upload key. Create the keystore and ignored `android/key.properties` locally. **Recommend:** Play App Signing with one backed-up upload key held in a password manager/secure vault. **Blocks:** Android beta distribution, yes; commercial Android launch, yes.
9. **Approve legal, privacy and retention behavior.** Review `STORE_LISTING_AND_LEGAL_DRAFTS.md`, supply counsel-approved privacy/terms, data-retention/anonymization rules, account deletion wording and support contact. Decide which match/subscription records are retained or anonymized. **Recommend:** no automated irreversible processor until policy is approved. **Blocks:** private beta if collecting real users without approved disclosures; commercial/store launch, yes. Processor scheduling is disabled.
10. **Approve Elo/public ranking policy.** Decide formula/calibration for team and multiplayer matches, correction/recalculation, eligibility governance and whether rankings can be published. Proposed defaults in `PRE_LAUNCH_DECISIONS.md` are not active. **Recommend:** keep rankings private and publication off until this is approved. **Blocks:** private beta, no if hidden; public rankings/commercial feature claim, yes.
11. **Confirm remaining rules decisions.** Review unresolved Standard Snooker edition/foul list/free-ball/miss/referee calls and Doubles extension decisions in `SCORING_RULES.md`. Points multi-currency FX is undefined. **Recommend:** retain referee prompts, avoid mixed-currency sessions, and document the adopted rulebook before presenting automatic officiating. **Blocks:** beta, only scenarios relying on unresolved calls; commercial launch, yes for claims or settlement across currencies.
12. **Provide physical devices and test identities.** Supply access to current iPhone and Android, two authenticated identities for normal multiplayer, four for Doubles, plus scorer/viewer roles and up to 12 Points identities for full acceptance. The local simulator-control issue is documented; manual steps are above. **Recommend:** run the acceptance checklist on the actual beta build and retain redacted evidence. **Blocks:** private beta acceptance, yes; commercial launch, yes for device/store/lifecycle verification.
13. **Finish store metadata and disclosures.** In App Store Connect/Play Console prepare localized descriptions, screenshots from the beta build, age/content ratings, privacy/data safety disclosures, review notes and tester instructions. **Recommend:** mark unsupported/deferred modes accurately. **Blocks:** internal beta, generally no; commercial store submission, yes.
14. **Confirm processor services only if enabled.** For commercial analytics/rewards, configure `POTIQ_COMMERCIAL_ANALYTICS_TOKEN` and `POTIQ_REWARDS_PROCESSOR_TOKEN`; configure `ACCOUNT_DELETION_PROCESSOR_TOKEN` and a trusted schedule only after retention approval. **Recommend:** keep processors disabled in initial private beta unless their exact behavior is being tested. **Blocks:** private beta, no for basic play; commercial launch, only for the corresponding feature/process.

## Still locally actionable

- The new local Premium identity is available in the ignored local credentials file for simulator/device flows while local Supabase remains reachable.
- The Android release build no longer falls back to debug signing; a protected upload key is the only remaining release-signing input.
- The UI acceptance steps above can be executed as soon as Simulator window automation or physical devices are available. No hosted service is required to complete local code/document work.

## Hands-on simulator QA checkpoint — 2026-12-08

- iPhone 16 Pro: the app launched with beta compile-time configuration and displayed sign-in. Password recovery and registration screens rendered; empty-form validation was observed. No reset email or registration was submitted.
- Android API 37: emulator boot completed and ADB saw the device. Debug APK build succeeded, but installation failed with `Failure calling service package: Broken pipe`. Android UI was not reached.
- Computer-use automation stopped responding during the session. Authenticated gameplay, all mode flows, multiplayer, purchase, and account-specific screens are still unverified. The stored Premium QA login is local-only and must not be treated as registered on the beta backend.
- No screenshot artifact was saved. No account, match, entitlement, hosted data, or schema was changed.

## Hands-on QA continuation — 2026-12-08

- Interactive review used an existing signed-in session on the visible **iPhone 16 Plus / iOS 18.6 simulator**. Inspected Play (all six modes and Standard match-length choices), a completed Standard match/history, Statistics, Friends sub-tabs, and Profile. This was read-only; existing account data and entitlement were left intact.
- Statistics initially displayed a loading state, then rendered saved-match KPIs and charts. Friends, Requests, and Activity showed empty states, and player search was available. No search was sent.
- Android API 37 is boot-complete. Streamed APK installation returned `Broken pipe`; `adb install --no-streaming -r` then installed the existing debug APK successfully without clearing emulator data. The Android emulator display could not be exposed through the available computer-use window, so Android launch and UI checks remain outstanding.
- Beta Auth was inspected read-only: signup is enabled and email auto-confirm is disabled. No hosted accounts were created. The owner will provide two dedicated addresses; each must complete email confirmation before authenticated QA. Do not use local account credentials or change Auth settings.
- Same-anchor canonical reconnect updates previously left shared event-time and Points shot-time labels stale. Refresh behavior was corrected and regression coverage added. Full Flutter suite: **422 passed, 2 skipped, 0 failed**; `flutter analyze` and `git diff --check` passed.
- This review does **not** complete the manual QA list. iPhone 16 Pro is not yet rechecked in this continuation; Android UI is unviewed; authenticated scoring, multiplayer, viewer denial, interruption/reconnect, handover, cross-tier modes and both-participant history remain pending. Do not claim those flows verified based on an APK install or automated tests.

### iPhone 16 Pro follow-up

- The iPhone 16 Pro simulator is booted and interactable. Home, Statistics, Profile, Play, Standard setup, Doubles format selection, and shared Standard lobby entry were checked in the existing signed-in session.
- Standard setup lists 1/3/5/7/9/11/13/17 plus Custom. Custom shows a numeric positive odd frame-count field and the supported range. Doubles setup offers Alternate Visit and Alternate Shot, and the V2 setup shows its four participant slots and Detailed/Quick scoring options. No match/lobby was created.
- The shared screen offers lobby creation or joining by QR, invite token, or backup code. An actual join still requires a second confirmed beta identity and invitation/QR.
- Android ADB confirms `com.cueiq.cueiq_mobile` is installed on the booted API 37 emulator. The emulator UI remains unavailable in the computer-use integration, so installation is not counted as a gameplay/UI pass.
- Correct the earlier “iPhone 16 Pro is not yet rechecked” note above: this follow-up performed the listed setup and navigation checks, but did not exercise scoring or authenticated multiplayer.
- Rankings opened but returned a combined message requiring active Premium and an available rankings service. Home simultaneously displayed a 14-day Premium trial, so the underlying entitlement-versus-service cause is unconfirmed. No retry or backend/configuration change was made.
- Century setup: inspected 2–10 players, common/individual targets, presets/custom and the red toggle. Team Century setup: inspected 2/4/6/8 roster sizes, equal-team assignments, shared target options and red toggle. Shootout setup: inspected Timed/Unlimited, duration presets/custom and frame choices. Points setup: inspected 2–12 player roster, planned frames, currency, rate and T fields; read the interactive Points rulebook settlement sections. No match was created.
- The Points setup disclosure “Estimate planned T contributions” currently expands to a cumulative T-points estimate. It did not show hourly table cost/frame duration inputs or a suggested minimum T/money buffer. Track this as a local implementation gap; this QA pass did not implement it.
- The Play screen exposes six modes; American 8-Ball and 9-Ball are absent in the current build and remain untested/unavailable.
