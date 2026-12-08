# PotIQ Pre-Launch Master Plan

This is a working checklist for the existing PotIQ Flutter app. Code, tests, migrations and observed external configuration remain the source of truth. A feature is not called complete solely because a screen or service exists.

External accounts, store setup, legal materials, testing devices, and their status are tracked separately in [EXTERNAL_LAUNCH_REQUIREMENTS.md](EXTERNAL_LAUNCH_REQUIREMENTS.md).

## Release scope

Launch modes: Standard Snooker, Doubles Snooker, Century, Team Century, Shootout and Points Mode. American 8-ball, American 9-ball and Practice are deferred. Preserve existing independent engines, local-first event recovery and the Supabase repositories; do not rebuild the app.

## Workstreams and exit criteria

| Workstream | Current evidence | Exit criteria |
| --- | --- | --- |
| Existing application and release audit | Baseline recorded in `PRE_LAUNCH_PROGRESS.md`; worktree is already modified | Each capability verified in implementation/tests and platform configuration; cleanly distinguish device, backend and store verification |
| Six mode gameplay | Six mode entry points and separate engines/stores exist; see root `AGENTS.md` | Setup, scoring, turn progression, undo/correction, recovery, completion, results, history and mode statistics verified for each |
| Shootout audio | Silent boundary was present; implementation in progress | Original/licensed audio works on iOS and Android, respects preferences/lifecycle, and is physically verified |
| Shared live matches | No shared live-match service, Edge Function or multiplayer migration found in this checkout | Authenticated roster/join, authoritative actions, multi-scorer concurrency, safe manager handover, realtime/resync and all-mode integration verified across devices |
| Canonical event history | Existing per-mode event logs; Standard/Doubles have remote event repositories, other modes local | Stable ordered events and undo/correction reconstruct authoritative state and mode statistics without cross-mode contamination |
| Statistics, rankings and Elo | Standard/Doubles calculations exist; Rankings is placeholder | Genuine event-derived statistics; mode/overall Elo, 20-match eligibility, ranking categories and privacy enforcement tested |
| Friends, feed and privacy | Friends is placeholder; profile is identity/logout | Authenticated social actions, feed and per-category visibility enforced by backend RLS/server logic |
| Premium and subscriptions | Native purchase and server verification code implemented; external purchase lifecycle remains unverified | Weekly/monthly/annual native plans; 10-day PotIQ-managed complimentary trial (server must be reconciled from older 14/21-day policy); verified entitlements and lifecycle, cancellation, restore, refund/revocation, Free-tier enforcement; sandbox tests |

**Current release access decisions (2026-12-08):** Quick Scoring is available to Free, trial, Premium, and expired accounts. 8-Ball and 9-Ball Pool are preserved but hidden/deferred from initial release. The owner-accepted Points Mode gameplay does not need another comprehensive QA pass unless later changes introduce regression risk.
| Backend security and data | Two checked-in migrations cover Standard Snooker and Doubles only | Reviewed additive schema/functions/RLS and threat tests; migration application separately approved and verified against intended project |
| UI and navigation | Existing PotIQ dark/emerald redesign in working tree and commit `75a345c` | Six-mode navigation is coherent, Statistics contains rankings, accessibility/loading/error/offline states verified |
| Release preparation | iOS/Android Flutter targets and launcher assets exist | App identity/version/permissions/privacy/support/account deletion/recovery configured; debug and release builds verified; external submission materials documented |

## Execution order

1. Preserve the current worktree and establish verified baseline; update progress and decisions as findings change.
2. Resolve gameplay correctness and history/recovery regressions without merging independent engines.
3. Define and implement reusable authenticated live-match backend infrastructure before wiring modes to it. Keep migrations additive and do not apply them without explicit approval.
4. Integrate modes one by one through shared repositories while retaining local recovery and stable event IDs.
5. Build event-derived statistics, eligibility and privacy-aware social experiences.
6. Add store purchase and server-verified entitlement lifecycle after external store products/accounts are available.
7. Finish UI, test on both platforms, produce builds and document external handoff.

## Release gates

- `flutter test`, `flutter analyze`, `git diff --check`, Android debug/release builds and iOS build where the host permits.
- No secret output or checked-in credentials; no unapproved production schema/data changes.
- Do not claim cross-device, purchase, privacy/RLS, audio-device, or store verification without actually running it.
- No commit, push, deployment, or store submission without separate approval.
