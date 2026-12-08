# Changelog

Meaningful changes to PotIQ are recorded here. Product versions begin when a release exists. Until then, entries are dated documentation and architecture milestones.

## 2026-12-08 — Simulator QA checkpoint

### Verified

- iPhone 16 Pro beta-configured app startup, sign-in rendering, password-reset screen, and empty-form registration validation.
- Android API 37 debug APK build; emulator installation failed at the package service (`Broken pipe`), so Android UI was not exercised.

### Not verified

- Authenticated gameplay and all match journeys remain pending because simulator computer-use stopped responding. No product code changed in this QA checkpoint.

## 2026-12-08 — Gameplay input and colour-clearance regressions

### Changed

- The shared foul-decision sheet now keeps its confirmation action above the software keyboard, provides an accessible Done action, dismisses focus on outside taps and submission, and guards against duplicate confirmation.
- Doubles scoring now locks scoring and undo controls while a local-first event save/sync is pending. This prevents rapid duplicate actions based on a stale UI snapshot.
- Added first-tap final-clearance checks for Standard Snooker, Doubles V1/V2, Shootout, and Points Mode. The rule engines already advanced Yellow → Green correctly; the intermittent symptom was reproducible as an in-flight Doubles submission race, not a Yellow-specific scoring transition defect.

### Verification

- Focused foul-sheet, Standard/Doubles flow, and scoring-engine regressions pass. Automated layout tests simulate a keyboard inset; physical iOS and Android keyboard behavior still needs device confirmation.

## 2026-12-08 — India subscription price revision

- Updated the approved India targets to INR 249 weekly, INR 599 monthly, and INR 3,499 annually.
- Applied an India-only change to the existing Apple subscription products. App Store Connect read-back confirmed the three exact INR points; no other territory, product, package, entitlement, or trial was changed.

## 2026-12-08 — RevenueCat authorization and Apple price configuration

### Changed

- Verified the owner's fresh RevenueCat OAuth session and access to the existing PotIQ project. Reused the existing App Store app, entitlement, current offering, and subscription products; completed the weekly/monthly/annual package mappings without creating duplicate active products.
- Applied the owner-approved Apple price points to the three existing products and verified the Apple API read-back. The configured prices, Apple metadata status, and remaining territory constraints are recorded in PRODUCT_REQUIREMENTS.md and EXTERNAL_LAUNCH_REQUIREMENTS.md.
- Kept all native store introductory trials disabled. Oman is priced by Apple in USD; the configured nearest supported points use the Central Bank of Oman's fixed peg and remain within the approved price tolerance.
- Updated launch documentation to record that the legacy monthly product remains broadly available, including EU and China, until the Account Holder restricts it. Apple product metadata and review assets remain incomplete.

### Verification

- RevenueCat plan applied successfully: 3 existing products modified, 0 products added. Read-only RevenueCat verification confirmed weekly/monthly/annual Apple and Test Store products attached to the existing packages and Premium entitlement.
- Apple API read-back confirmed the configured prices for 11 approved markets. All products still report MISSING_METADATA. No sandbox purchase, hosted migration, TestFlight upload, public release, commit, or push was performed.

## 2026-12-08 — Complimentary trial policy enforcement

### Changed

- Enforced the definitive no-store-trial policy in the client catalog, RevenueCat webhook normalization, current-subscriber sync, entitlement SQL boundary and server RPC. Paid purchases and the separate server-managed 14/21-day account trial remain distinct.
- Updated legacy launch instructions and commercial documentation that still described native Apple/Google trials or obsolete pricing targets.
- Read-only App Store Connect verification confirms the existing monthly and the already-created weekly and annual product records; only monthly has a populated price schedule, and all three currently report `MISSING_METADATA`. Current regional monthly values and approved target prices are now distinguished in `PRODUCT_REQUIREMENTS.md`.
- Verified the local Rewards RPC contract and rendered empty states on the iPhone 16 Pro simulator using an authenticated local QA account. No reward data was seeded or changed.

### Verification

- Full Flutter suite: **413 passed, 2 credential-gated skips**; `flutter analyze` clean. Full Deno function suite: **127 passed**. Local Supabase pgTAP: **13 files / 164 tests passed**. `git diff --check` passed.
- No Apple price or availability was changed. The App Store Connect key is App Manager; Apple requires Account Holder to remove territories, so approved EU exclusion cannot yet be verified. RevenueCat CLI authentication needs owner confirmation before a PotIQ-scoped read/write grant; no RevenueCat configuration was changed. No hosted Supabase project, TestFlight build, production data, purchase, or account was changed.

## 2026-12-08 — Referral invitation availability

### Changed

- The authenticated Rewards repository now requests the existing idempotent server-generated referral code and share URL when a wallet snapshot has not yet been provisioned. A referral-service failure does not hide the wallet. No database migration or reward-ledger change was needed.

### Verification

- Full Flutter suite: **413 passed, 2 credential-gated skips**; `flutter analyze` clean. The focused Rewards repository and screen tests passed (**23 tests**). `git diff --check` and `git diff --cached --check` passed.

## 2026-12-08 — Commercial and TestFlight inspection

- Installed RevenueCat CLI 1.0.1 and completed the owner-approved browser authentication. Read-only inspection found one current offering and active Premium entitlement, with monthly and annual products but no weekly product. No RevenueCat catalog or store configuration was changed.
- Recorded outstanding owner pricing/trial-policy decisions and unverified App Store Connect/TestFlight requirements in `PRE_LAUNCH_PROGRESS.md`.

## 2026-12-08 — Manual testing follow-up

### Changed

- Kept Friends search controls legible at larger text sizes and added its tested one-line action label.
- Added forward-only migration `20261207101500_rewards_snapshot_contract.sql` to bring older `my_subscription_rewards()` installations up to the Flutter response contract. It changes no ledger rows, balances, reward eligibility, or campaign configuration. Applied only to isolated local Supabase.
- Added an authenticated SQL assertion for the Rewards RPC response shape. No scoring, entitlement, or account data was changed.

### Verification

- Full Flutter suite: 413 passed, 2 credential-gated skips; `flutter analyze` clean; live-match Deno suite 73 passed.
- Android debug build passed. The iOS simulator build passed for the same Flutter source state.
- Simulator verified the safe Home history-review notice, successful Friends searches, and the 32-option avatar picker. The Rewards route opened, but its loading card was absent from the screenshot despite an accessibility loading label; timeout recovery could not be confirmed after Simulator switched to another device window, so the route is not marked UI-verified.
- The local Rewards pgTAP run passed 20 of 21 assertions. The existing UAE configuration differs from the checked-in test default; it was preserved and not modified. No hosted migration, staging, commit, push, or deployment occurred.

## 2026-12-07 — Private beta preparation

### Changed

- Added `PRIVATE_BETA_RUNBOOK.md` with the exact hosted-beta setup sequence, migration order, Edge Function deployment instructions, manual multiplayer acceptance checks, store build requirements and a consolidated owner/external checklist.
- Added Android camera permission for QR scanning. iOS already had a camera usage description.
- Android release signing now reads the existing ignored `android/key.properties` convention and refuses to fall back to the debug signing key. No signing key or secret was created.
- Distinguished the complimentary server-authoritative 14/21-day PotIQ account trial from Apple 14-day and Google Play 10-day native introductory trials in the decision and external-requirements documents. Recorded sequential trial stacking as an owner decision.
- Created a second isolated local QA account through the local authenticated trial RPC. The generated credentials are stored in ignored `cueiq_mobile/local_test_accounts.json`; the existing local Premium entitlement was preserved.

### Verification status

- Local Auth and `my_premium_entitlement()` confirmed the second account is authenticated and Premium-active with a 14-day complimentary entitlement. No hosted account, database or store was contacted.
- Simulator window automation remains blocked; the history-link and stale-snapshot UI checks are specified as manual steps in the beta runbook.

## 2026-12-07 — Shared match history access and local multiplayer verification

### Changed

- Standard Snooker History now links to the existing shared-match archive, including when the account has no local-only matches. Shared records remain in the shared repository and are not copied into the local match store.
- The shared lobby retains the newest canonical match snapshot by event sequence and status, preventing an older realtime emission from reverting a refreshed/completed view.
- The local HTTP smoke harness now validates the randomized Points opening player, current historical club-bill allocation, view-only scoring denial across modes, and isolates temporary generated accounts from one another's join-attempt throttle.

### Verification

- Authenticated local Edge Function smoke passed across all six shared game modes, including Points with 12 players plus a view-only account, two settled frames, historical money/T rates, and final settlement. It also passed same-sequence concurrency, undo, heartbeat manager failover, Shootout timeout/reconnect, and Flutter Realtime delivery. The harness cleans only its temporary generated test data.
- Focused Flutter history, lobby, and shared-gameplay tests passed **40/40**; the full suite then passed **396 tests, 2 credential-gated skips**. `flutter analyze` reported no issues.
- Simulator UI verification covered a completed mixed Free/Premium Standard match. The code changes in this entry still require a fresh device UI pass; camera QR scanning and other modes' actual gameplay screens remain unverified.

## 2026-12-07 — Offline rulebook and game mode discovery

### Added

- A reusable, offline rulebook for Standard Snooker, Doubles Alternate Visit and Alternate Shot, Points Mode, Century, Team Century, and Shootout Timed and Unlimited.
- Free-access Quick Start and expandable Complete Rules, linked from every Play mode and the corresponding local and shared setup/gameplay screens.
- Isolated interactive examples for snooker ball order, both Doubles rotations, Points circular settlement and T deductions, Century yellow respot decisions, Team Century contributions, and Shootout shot-clock reset.
- Content describes PotIQ's current engines, flags referee-dependent calls as scorer decisions, labels PotIQ formats accurately, and avoids claiming the Shootout has an unimplemented shorter shot-clock phase.

### Verification

- Rulebook screens use static local content and demo-only state. They do not connect to match repositories or affect match history, statistics, rankings, balances, or real timers.

## 2026-12-07 — Store-specific Premium onboarding

### Added

- Free registration onboarding with a Free vs Premium comparison and clear Continue Free choice. Registration itself does not start billing or collect payment details.
- Platform-specific trial gating: Apple only reports an eligible 14-day offer; Google Play only selects the tagged, eligible 10-day free phase. The selected plan still requires terms acceptance and the store's native confirmation.
- The comparison is available on first mobile shell entry and from Profile. Verified trial expiry is shown on Home and Profile; trial conversion copy uses only completed local match records with timestamps after the trusted trial start.
- Additive local migration `20261207100300_store_specific_premium_trial_windows.sql` validates Apple 14-day and Google Play 10-day production windows and returns trusted trial-start timestamps. Applied only to isolated local Supabase.
- A synthetic sandbox Premium entitlement was already present and verified for the local test profile; it does not represent a real Apple/Google purchase and does not change hosted access.

### Verification

- Focused Premium Flutter tests and premium billing Deno tests pass. Full Flutter suite, analysis, local database suite, and platform builds are being rerun after these changes. Real store products, prices, eligibility, and transactions remain externally unverified.

## 2026-12-06 — Master prompt implementation continuation

### Added

- Standard Snooker events for laying a snooker and recording successful or failed escape attempts. A snooker remains active across failed attempts; replay, undo and derived counts are tested.
- Statistics as the third bottom destination, with account-scoped metrics from available real local match records and progress toward the 20-match category eligibility threshold. Rankings remain separate and show no fabricated global data.
- A Home indicator for local completed Standard Snooker match progress toward ranking eligibility.
- Supabase password recovery request, verified recovery callback handling, and password update screens with focused widget tests. Hosted email delivery remains unverified.
- A combined six-mode Play catalogue with an explicit Doubles format chooser, a Home Start a Match route to mode selection, and fail-closed Premium gates for restricted modes and advanced destinations.
- Store-catalog-driven Premium offer/status screens, RevenueCat native purchase/restore integration, and the trusted entitlement boundary. Real store products, purchases, and hosted verification remain unconfigured.
- An idempotent, privacy-filtered Friends activity feed for completed Standard/Doubles matches, with database-side checks for friendship, Premium, activity visibility, and match-result visibility.
- Local migrations 20261206121600–20261206121800 for the Premium entitlement boundary, verified billing grace-period status, and Friends activity feed. These are applied only to isolated local Supabase.

## 2026-12-06 — Unified Shootout implementation

### Added

- A single Shootout mode with timed presets/custom durations or Unlimited, a timestamp-reconciled 15-second shot clock, zero-point timeout events, three-second turn transitions, immediate overall expiry, manual end, and Standard Snooker best-of/frame rules.
- Local-first Shootout event snapshots, timeout annotations, clock recovery, undo safeguards, results, history, setup and live scoring. The mode reuses the existing Standard Snooker engine without changing its scoring behavior and does not use a Supabase schema.
- Original synthesized Shootout music and event cues with real `audioplayers` playback, persisted music/effects/mute and master-volume settings, separate music/effect players, and lifecycle-safe stop/disposal.

### Verification limits

- Automated clock, scoring integration, audio-asset, preference, transition, expiry, undo, and recovery tests are included. Audible playback and device lifecycle verification remain outstanding.

## 2026-12-06 — Century Mode local implementation

### Added

- A separate 2–10 player Century engine with randomized fixed turn order, common or individual targets, optional red scoring, colour values, explicit miss/foul handling, exact-target completion, last-player loss, manual match end, and event-based undo/replay.
- Local-first Century match history and recovery, setup and live scoring screens, yellow respot decisions, completed results, and Century-specific player statistics.
- Century is available in the Play catalog with its own history entry; it does not use Standard Snooker, Doubles or Points settlement state and requires no Supabase schema changes.

### Rule behavior

- Non-yellow colours return to their original spots after a pot. A yellow pot asks whether to respot all colours; declining leaves yellow off its spot.
- Only the scorer records fouls, at the higher of 4 points or the involved ball value. A pot that would exceed target is rejected and must be recorded through the explicit Foul action.

## 2026-12-04 — Points Mode local implementation

### Added

- A playable multi-player Points Mode flow with up to 12 players, standard snooker actions, circular settlement of adjusted frame scores, historical point/T rates, boundary-only roster changes, foul/replay events, undo, replay, local recovery, history, and separate statistics.
- A shared snooker foul-decision sheet records incident value, manual confirmation, free-ball choice and play/replay decision for Standard Snooker, Doubles and Points Mode; each mode retains its own foul scoring consequences.
- Points Mode final club-bill allocation applies historical monetary balances, equal credit/discount/shortfall shares and capped redistribution; T and departed players are excluded.
- Signed green/red/neutral balance presentation for live balances, T, frame differences, history, and monetary totals.
- A local-only Points match store. Supabase sync is deferred pending schema review and approval.

### Pending product decisions

- The current scoring model tracks logical ball counts/phase, not physical table coordinates; a replay restores logical state only.
- If a match changes currency code mid-session, historical totals remain grouped by currency because no foreign-exchange rule is defined.

## 2026-12-02 — Player subscription design

### Added

- Player subscription requirements: independent registration, a configurable 14-day trial, regional monthly prices, cancellation, and founder invitations.
- Server-side entitlement design for App Store, Google Play, and a future web checkout.
- Schema for player prices, subscriptions, access grants, payment events, and invitation redemptions.

### Unchanged

- No payment SDK, price constants, or subscription screens were added to the Flutter app.
- Proposed prices remain PKR 2,000 per month and AED 30 per month, stored only as documentation.

## 2026-12-02 — Player app milestone 1

### Added

- PotIQ dark theme in the existing Flutter app.
- Sign-in, registration, log out, a player home, and an initial profile screen.
- Supabase client startup from `env.json` via `--dart-define-from-file`. The service-role key is rejected. `env.json` is gitignored.

### Changed

- Android and iOS display names now read PotIQ. Application ids are unchanged.
- The Android manifest allows network access in release builds.

### Not included

- Scoring, the eight game modes, and club management.

## 2026-12-02 — Product name

### Changed

- The product name in the specification documents is PotIQ.
- Product positioning now uses that name. Architecture, requirements, decisions, open questions, and proposed functionality are unchanged.

### Unchanged

- Application code, dependencies, database structures, and application identifiers.
- The repository directory and `cueiq_mobile` package, Android application id, Android label, and iOS bundle id.
- Git commit `c57e094`, whose message remains `Initial CueIQ Flutter scaffold`.

## 2026-12-02 — Architecture and documentation

### Added

- Repository analysis of the existing Flutter scaffold.
- Product, architecture, scoring, database, design, roadmap, and engineering-guide documents.
- Proposed boundaries for the player application, club dashboard, public web, and platform administration.
- Proposed multi-tenant data model and Row Level Security approach.
- Specifications for eight game formats, including rules that are confirmed and rules that still require a decision.

### Preserved

- `cueiq_mobile/` was not restructured.
- `cueiq_mobile/lib/main.dart` was not edited.
- No application screens, dependencies, scoring engines, or database tables were created.

## 2026-12-02 — Initial Flutter scaffold

Recorded from Git history, commit `c57e094` (`Initial CueIQ Flutter scaffold`).

### Added

- Default Flutter application scaffold in `cueiq_mobile/`.
- Platform folders for Android, iOS, Linux, macOS, web, and Windows.
- Default counter application and widget smoke test.

## 2026-12-08 — Shared gameplay timer reconnect correction

### Fixed

- Shared snooker event-time and Points shot-time displays now recalculate elapsed time whenever a canonical gameplay snapshot updates, including reconnect updates that preserve the original timestamp anchor. This prevents a stale visible timer after reconnect while retaining the event/shot timing anchor.

### Tests

- Added/updated regression coverage for same-anchor reconnect catch-up in shared snooker and Points timer displays.
- Stabilized Doubles live-lead widget tests with finite animation pumps on a screen with a continuously ticking timer; foul-decision coverage remains in its dedicated tests.

## 2026-12-08 — Quick Scoring/TestFlight checkpoint

- Re-ran the current full Flutter suite: **427 passed, 2 credential-gated skips**; `flutter analyze` is clean.
- Confirmed the ignored beta configuration targets the approved hosted `potiq-beta` project, contains public client/RevenueCat SDK configuration, and has no service-role field. No configuration values were printed.
- Confirmed the authorized QA Player 1 account is email-confirmed using a one-account beta-only Auth update. No global confirmation settings changed. Its generated password was not retained; the second QA account remains uncreated.
- Added `POTIQ_PRODUCT_ROADMAP.md` for the approved TestFlight-to-launch execution sequence and deferred product ideas.
- Found that the existing IPA/archive were built with loopback/local endpoint configuration and must not be distributed. The current local keychain lacks a valid Apple Distribution identity for the app’s Team ID, and the existing archive does not pass local signature verification. No fresh archive was uploaded; TestFlight listing, external review, and invitation remain unverified.

## 2026-12-08 — Quick Scoring release smoke and beta IPA

### Fixed and verified

- Quick Scoring is available without Premium access in Standard Snooker and Doubles, including Free and expired users. Focused entitlement coverage includes Free, trial, Premium, and expired states.
- Fixed the PotIQ filled-button theme's infinite minimum width. The numeric keypad placed buttons in a grid, causing a Flutter layout assertion on the iPhone simulator. The minimum width is now finite while the 52-point minimum height is preserved.
- On iPhone 16 Pro, completed a Free Standard Quick Scoring match through the UI: entered 25 and 10 points, observed the 15-point lead, recorded then undid a 5-point foul, selected the lower-scoring participant as winner, completed the match, and reopened its event history.

### Release artifact

- Built a fresh `1.0.0 (1)` IPA from the ignored beta configuration. The exported app verifies as Apple Distribution for the existing team, and its executable contains the hosted beta endpoint rather than the local endpoint. No upload or submission occurred.
- The configured beta Auth health endpoint returned HTTP 200. This verifies service reachability only; it does not verify signed-in multiplayer or rankings.
- Read-only Supabase CLI inventory confirmed `free_trial`, `live_match`, and `rankings` Edge Functions are active on `potiq-beta`. The CLI labels the target environment `production`; no hosted writes were performed, and the absence of live customer data has not been established.
- Read-only App Store Connect inspection showed **No Builds** for PotIQ in TestFlight. The `1.0.0 (1)` IPA remains local; no upload or submission was performed.
- Final Flutter regression suite: **435 passed, 2 credential-gated skips, 0 failures**; analyzer clean and `git diff --check` passed.

### Still blocked

- Hosted two-account multiplayer remains unverified until two separate beta identities can sign in. No auth control was bypassed or weakened.
- Rankings remain unverified against genuine hosted QA results. The backend requires an enabled Elo policy and authenticated Premium access; no policy or fabricated records were added here.
- Apple sandbox purchase/restore lifecycle and App Store subscription review metadata remain external checks. No real purchase, upload, or public submission was performed.
