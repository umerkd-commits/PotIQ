# PotIQ — Resume After macOS / Xcode Upgrade

Checkpoint date: 2026-12-08 (Asia/Dubai)

## Read first

1. Read this file first.
2. Read the newest dated entry at the end of `PRE_LAUNCH_PROGRESS.md` and the latest checkpoint entry in `PRIVATE_BETA_RUNBOOK.md`.
3. Read root `AGENTS.md` before editing. It is authoritative for repository, mode, data, and security boundaries.
4. Inspect `git status --short`, current branch, `HEAD`, and upstream before any operation. The checkpoint push should leave `main` clean of staged changes but preserve any files that were deliberately excluded from Git; compare status with this checkpoint.

## Preserve / do not repeat

- Preserve all existing code, untracked work, ignored local configuration, local Supabase data, QA data, signing configuration, and history. Do not reset, clean, stash, or overwrite.
- Do not read or print `env.json`, local environment JSON, tester credentials, signing/private keys, Supabase secrets, or RevenueCat secrets. Those local files are excluded from Git and are included only in the permission-restricted local backup.
- No hosted production changes are authorized by this restart checkpoint. Do not run a hosted migration, deploy, upload, purchase, or public submission without the separate applicable authorization.
- Do not retry the IPA rejected under Xcode 16.4 / iOS SDK 18.5. The next uploaded IPA must be built with the supported SDK from the newly activated Xcode.
- Do not repeat the full gameplay QA or broad regression suite without a changed implementation or a concrete need. Existing latest reported Flutter results: **427 passed, 2 credential-gated skipped**; `flutter analyze` clean; local Deno tests **14/14 passed**. These are checkpoints, not evidence of untested store, physical-device, or hosted lifecycle behavior.

## First actions after restart

Run from Terminal:

```sh
cd /Users/umerkhan/Documents/CueIQ/cueiq_mobile
xcode-select -p
xcodebuild -version
xcrun --sdk iphoneos --show-sdk-version
flutter doctor -v
```

If Xcode 26.3 is not selected, locate the extracted Xcode application and select its `Contents/Developer` directory with `sudo xcode-select --switch <Xcode-26.3.app>/Contents/Developer`. Do not remove Xcode 16.4. Accept any first-launch license/components prompts through the normal Xcode UI. Confirm macOS Sequoia 15.8.3 and an iOS SDK accepted by App Store Connect before building.

Then verify the checkpoint and configuration without printing any configuration values:

```sh
cd /Users/umerkhan/Documents/CueIQ
git status --short
git branch --show-current
git log -1 --oneline
git status -sb
cd cueiq_mobile
```

Check only that the intended local beta configuration file exists and is ignored; never `cat`, `cat`-equivalent, or echo it:

```sh
test -f beta_env.json && git check-ignore beta_env.json
```

Use the already reviewed beta configuration for a release build only after confirming it points to the approved isolated beta endpoint and contains public client/store SDK keys only. Never put a service-role key in the Flutter app. No endpoint or key values should be copied into this document or terminal transcripts.

## Release continuation order

1. Confirm the current branch/commit and that the checkpoint commit is present on `origin/main`; do not redo the checkpoint.
2. Confirm the Xcode/iOS SDK and existing signing identity resolve to bundle ID `com.cueiq.cueiqMobile` and Team ID `4252M7VHJ4`.
3. Review the ignored beta config's presence and approved target without revealing values. Build the signed beta IPA with the new supported Xcode/SDK, then inspect bundle ID, version/build, signing, and embedded configuration safely. The previous Xcode 16.4 IPA was rejected and must not be uploaded.
4. Once the owner is present, open the Apple sandbox sign-in UI and hand control to them to enter the UAE sandbox tester credentials privately. Complete genuine weekly/monthly/annual purchase and restore checks, then verify RevenueCat and the beta entitlement ledger. Never request or record tester passwords in chat.
5. Finish the outstanding subscription review screenshots and weekly/annual product metadata checks using genuine current PotIQ UI/screenshots. No store product duplication.
6. Resume authorized hosted-beta multiplayer and Rankings checks only within project `potiq-beta` reference already recorded in the runbook; do not touch other projects. Preserve QA records. Do not claim successful multiplayer or Rankings beyond evidence actually observed.
7. Complete outstanding physical-device checks and the official screenshot set only from the latest clean, non-debug build. Marketing screenshots must contain meaningful QA data and no private user information.
8. Update `PRE_LAUNCH_PROGRESS.md` with observed results. App Store public review submission still requires the owner's final approval.

## Latest known release state at checkpoint

- Apple signing and a previous archive/export succeeded according to the owner; signing is not a setup task to repeat. The prior IPA could not be uploaded because of its SDK level.
- The app is listed in App Store Connect as PotIQ iOS 1.0 / Prepare for Submission. The owner reports Apple Developer Individual membership active, Small Business Program enrollment submitted, D-U-N-S pending for SkillTech LLC, and plans later Organization conversion. The owner reports the updated `potiq.ae` website is deployed. These are owner-reported administrative statuses unless explicitly described as separately verified.
- Read-only App Store Connect checks previously showed Paid Apps Agreement active, displayed tax forms active, and UAE banking active. Do not repeat unless account state changes.
- RevenueCat's existing PotIQ offering has weekly, monthly, and annual App Store mappings to `potiq_pro`; weekly and annual still showed Missing Metadata in the store status check. The simulator last exposed only monthly. A Sandbox-only RevenueCat webhook was configured against `premium_billing`; a TEST delivery returned 202 and invalid auth returned 401. TEST delivery does **not** prove purchase, restore, or entitlement lifecycle. The local Deno suite passed 14/14.
- No genuine Apple sandbox purchase/restore has been completed. A UAE storefront sandbox tester exists; the owner must enter its credentials in the sandbox sign-in screen after restart.
- Latest reported Flutter suite: 427 passed, 2 credential-gated skipped; `flutter analyze` clean. No need to rerun unless code changes or a focused check is required.
- The full official marketing screenshot set is pending. Capture 19 screens from an updated build without a DEBUG ribbon, to `~/Desktop/PotIQ-Marketing-Screenshots/`, and create `PotIQ-Marketing-Screenshots.zip` there. The screen list and skip/privacy rules are in `PRE_LAUNCH_PROGRESS.md`.
- Google Play commercial setup remains deferred. Pool modes are excluded from initial release. Points Mode comprehensive gameplay QA has been accepted by the owner. Do not reopen deferred scope.

## Backup and local database

The separate timestamped pre-restart project backup and local Supabase database dump locations and verification results are recorded in the latest pre-restart entry of `PRE_LAUNCH_PROGRESS.md`. Keep both outside the repository and do not add them to Git.

