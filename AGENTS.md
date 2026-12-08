# PotIQ Project Instructions

These instructions apply to the existing PotIQ repository. Read the relevant implementation and linked product documents before changing behavior. The repository and its GitHub remote (`umerkd-commits/PotIQ`) are the shared source of truth for Codex and Grok Build. The current stable branch is `main`.

When documentation conflicts with implementation status, inspect the source, tests, and migrations and describe what is actually present. Do not treat a proposed design or roadmap item as implemented. Product decisions supplied by the owner in the current task take precedence over older conflicting proposals; preserve unresolved details instead of guessing.

## Owner-confirmed initial-release corrections (2026-12-08)

- 8-Ball and 9-Ball Pool are deferred from initial release. Preserve any existing code, but keep these modes hidden.
- Quick Scoring is Free-tier functionality for Free, trial, Premium, and expired accounts. This exception does not unlock other Premium features.
- The internal PotIQ complimentary trial is 10 days; earlier 14/21-day notes are superseded. Verify the server-authoritative implementation before claiming the current backend enforces 10 days.
- The founder has accepted Points Mode gameplay QA; avoid repeating its full audit unless a later change risks regression.

## Product and design direction

PotIQ is a mobile-first snooker and billiards platform. The Flutter player app is the current development priority. Club management is deferred. Preserve the existing app, package and platform identifiers, authentication, repository boundaries, persistence formats, database history, and working behavior. Do not rebuild the app or replace its architecture as a shortcut.

The visual identity is dark charcoal/black with emerald green accents. Keep the app polished, legible, consistent, and designed for phone use at a table. Existing design tokens and components take precedence over introducing parallel styles.

## Technology and architecture

- The player client is Flutter/Dart in `cueiq_mobile/`; Supabase provides Auth and remote match storage.
- `cueiq_mobile/lib/main.dart` is the composition root. It reads public Supabase URL and anon/publishable key compile-time values and constructs repositories. Missing/invalid configuration leads to a setup screen. Never put a service-role key in a client.
- Authentication is behind `AuthRepository`; `SupabaseAuthRepository` implements email/password registration and sign-in, sign-out, auth session updates, and the `potiq://login-callback` confirmation flow.
- The authenticated player shell has five tabs: Home, Play, Statistics, Friends, Profile. Statistics contains the Rankings view; Statistics/Rankings and Friends/community are Premium-only under the latest owner decision. Essential privacy controls, account/subscription management and deletion remain accessible to Free accounts from Profile.
- Standard Snooker logic is in `features/snooker/domain/`; match records/replay are in `features/snooker/data/`; presentation is in `features/snooker/presentation/`.
- Doubles V1/V2 logic is in `features/doubles/domain/`, records and persistence in `features/doubles/data/`, and screens in `features/doubles/presentation/`. V1 and V2 have separate engine entry points and visit policies, with shared doubles state/table logic and snooker action types. Preserve these boundaries and do not merge game rules into widgets.
- Standard Snooker uses `LocalFirstMatchRepository` plus `LocalMatchStore`; Doubles uses `LocalDoublesRepository`, separate V1/V2 `DoublesStore`s, and `SupabaseDoublesRepository`. Local event snapshots, stable event IDs, upload markers, replay, retry, and undo are part of data integrity.
- Supabase repositories write to the existing schema. Read the relevant repository and migration before changing persistence. Do not create a parallel data path without a concrete need.

## Implementation status

### Implemented

- **Authentication:** email/password registration and sign-in, sign-out, confirmation-link callback handling, password recovery request/update flow, validators, and configuration/setup messaging. Recovery email delivery is not externally verified. Google/Apple sign-in and profile editing are not implemented.
- **Player shell:** Home, Play, Statistics, Friends, Profile tabs. Home Start a Match opens Play's mode selection. Play lists six primary modes, one Doubles card with Alternate Visit (V1) and Alternate Shot (V2) format selection, and a separate Shared Multiplayer entry. Premium-required routes fail closed unless a verified entitlement is active. Statistics/Rankings and Friends/community remain unavailable to Free accounts; Profile retains privacy, subscription and account controls.
- **Standard Snooker Singles:** the pure Dart engine handles ball values, scoring, breaks, turns, safeties and misses, foul penalties, free-ball decisions and nominations, Foul and Miss choices, touching-ball and accidental movement decisions, out-of-turn fouls, frame concession, stalemate re-rack, colour clearance, re-spotted black, frame/match completion, and event-based undo. Consult engine and tests for exact semantics; do not infer rules beyond them.
- Standard Snooker also records snookers laid and each successful/failed escape attempt as undoable, replayable events; repeated attempts remain part of one snooker until an escape succeeds. Statistics derive these values from effective events.
- **Standard Snooker persistence:** accepted actions are stored locally before upload. Event identity is retained for retries; upload conflicts are detected; local history can be reopened and replayed. Undo is recorded in event history. Match creation still uses the remote repository before a local snapshot is written, so a new Standard Snooker match is not fully startable offline.
- **Doubles V1/V2:** local match creation and scoring, undo, history, persistence, event retry, team scoring, and individual player contributions exist. The current V1 visit pattern is A1, B1, A2, B2, with a player retaining a break; V2 alternates teammates after a successful pot and advances the visit after a miss. Slots 0/2 are Team A and 1/3 Team B. Current engines use shared snooker actions/state transitions; the older scoring specification says doubles rules need confirmation, so do not silently broaden or reinterpret these rules.
- **Points Mode:** a separate playable, local-first multi-player snooker flow is implemented for 2–12 players. It reuses Standard Snooker transitions, records scoring events and break-off, settles final adjusted frame scores circularly, preserves per-frame money/T rates, supports boundary-only roster/rate changes, mode-specific foul/replay consequences, undo/event replay, history/statistics, final club-bill allocation, and local recovery. At launch the monetary calculation is solely for allocating actual club expenses: no wagering, player-to-player winnings or payouts, or payment processing. Departing-player balances are closed in the zero-sum accounting ledger only; no cash transfer occurs. Supabase sync is not connected. Ball positions are represented by snooker scoring state/counts, not physical table coordinates.
- **Century Mode:** a separate local-first 2–10 player scoring mode is implemented with fixed randomized turn order, common/individual targets, optional red, custom colour values, explicit foul/miss actions, yellow respot choice, automatic last-player loss, manual match end, event replay/undo, history, and mode-specific statistics. Century records are stored locally and are not mixed into Standard Snooker/Points/Doubles history or Supabase.
- **Team Century:** a separate local-first team mode supports 2/4/6/8 players, equal teams, fixed A1/B1/A2/B2 rotation, a shared target, optional red, team and individual contribution scoring, Century foul/miss/yellow rules, event replay/undo, recovery, and separate history. It reuses Century ball definitions and shared snooker ball visuals, not the individual Century scoring engine. It is not synced to Supabase.
- **Shootout:** one unified local-first timed/unlimited mode uses the Standard Snooker engine and event records, with timestamp-driven 15-second turns, no-penalty timeout events, three-second transitions, match completion/results, undo, history, and recovery. Device audio playback uses original synthesized assets, separate music/effects players, persisted controls and volume, and lifecycle cleanup; physical-device playback verification remains. No Supabase schema is used.
- **Match history/statistics:** Standard Snooker history and details are implemented. Standard Snooker statistics and head-to-head are derived from match event/state data. Doubles has separate per-mode statistics and individual contribution totals. These are app calculations, not a complete competitive ranking system.
- **Tests:** `cueiq_mobile/test/` contains engine, flow/widget, auth, navigation, local storage/recovery, match statistics, and Supabase repository round-trip coverage. The real Supabase round-trip test is credential-gated and may be skipped. Existing test names are not proof that a remote project or migration is currently healthy.

### Planned or partially implemented

- Statistics contains account-local Standard/Doubles metrics and eligibility indicators; the pure Elo domain is not yet a canonical public ranking service. The privacy-filtered Friends activity feed currently includes only completed Standard/Doubles matches. Friends requests, blocking, profile/activity/result visibility controls exist; challenges and community features remain unavailable. These social/ranking experiences require Premium and must remain privacy-filtered.
- Player profile exists as an identity/logout screen with privacy controls and a deletion-request entry point; profile editing, avatar and preferences are not implemented.
- Supabase schema and repositories cover current player matches, not the full proposed club/tenant platform.
- Doubles Supabase integration has repository code and a credential-gated round-trip test. Live integration verification depends on the matching migration having been applied in the intended Supabase project; do not assume that it has.
- Points Mode saves complete event snapshots locally. Cross-device sync requires an additive Supabase schema/repository design and migration approval before implementation or deployment.
- Points Mode club-bill allocation applies equal credit offsets and discount/shortfall shares among active negative-balance players, with caps and redistribution. If a match changes currency code between frames, historical totals remain grouped by currency; no FX conversion policy exists.
- Premium onboarding is free and presents Continue Free or store-backed weekly/monthly/annual plans. Only Apple's exact 14-day or Google Play's exact 10-day eligible trial is offered. RevenueCat native purchases and trusted Supabase verification are implemented; real purchases, store configuration, lifecycle notifications, and hosted verification remain external/unverified. Local migrations are isolated from hosted Supabase. The Friends activity feed is implemented for persisted completed Standard/Doubles matches. Secure account-deletion processing remains outstanding.

### Current Premium product requirements

- Plans are weekly, monthly and annual, using native Apple App Store and Google Play subscription mechanisms. Weekly/annual prices require owner approval. AED 30/month (UAE) and PKR 2,000/month (Pakistan) are configurable target prices only; never hardcode them instead of store-returned localized prices.
- Registration is free and collects no payment details. Apple trial duration is 14 days; Google Play is 10 days. Start only for a store-eligible selected plan after the user accepts official store terms and the store confirms an active trial transaction. Never claim unsupported eligibility or substitute a duration.
- Free access is limited to basic manual Standard Snooker, basic Doubles in both formats, basic history for those two modes, and essential account, subscription, privacy and deletion controls. Century, Team Century, Shootout, Points, Shared Multiplayer/QR, advanced scoring/history/statistics/head-to-head, Elo/rankings, Friends/discovery/community and advanced insights require verified active Premium.
- Expiry must preserve history and restore it after verified resubscription. Enforce access at backend and client boundaries. A store purchase callback alone is not entitlement proof.

## Game-mode roadmap and rule boundaries

The owner’s current intended sequence is:

1. Standard Snooker Singles — implemented.
2. Doubles Snooker V1/V2 — implemented; live Supabase integration verification remains important.
3. Points Mode — local playable implementation; final bill allocation and remote sync remain pending.
4. Century Mode — implemented locally.
5. Team Century — implemented locally; remote sync is not connected.
6. Unified Shootout.
7. American 8-ball.
8. American 9-ball.
9. Practice Mode.

Older `SCORING_RULES.md` and `DEVELOPMENT_ROADMAP.md` contain a different proposed order. Follow the sequence above when discussing product priority, while retaining their documented rule constraints. Do not enable or implement a mode by borrowing another mode’s rules.

Rules documented in the repository:

- **Standard Snooker:** ball values and a set of common actions are in the engine. The rules specification still lists product decisions such as adopted rulebook edition, foul list/points, free-ball policy, re-spotted black policy, match-length field, and event permissions. Report any mismatch between the implemented behavior and the adopted rules rather than assuming the engine settles every product decision.
- **Doubles V1/V2:** current code and tests establish the rotation described above. The specification’s additional questions include order changes between frames, foul behavior, break attribution, substitutions, and which standard-snooker decisions apply. Do not invent extensions.
- **Points Mode:** follow the current owner-confirmed requirements and implementation described below. Older statements that Points rules were wholly unknown are superseded.
- **Century Mode:** follow the owner-supplied rules recorded in `SCORING_RULES.md` section 2.3 and implemented in `features/century/`. Keep its engine independent. Potted non-yellow colours respot on their original spots; a yellow pot prompts the scorer to respot all colours or leave yellow off its spot. Exact target completes a player; once only one player remains incomplete that player loses, and the scorer can end early. The app records logical spot availability, not physical ball coordinates.
- **Team Century:** follow the owner-approved specification and `features/team_century/`. Only 2/4/6/8 players are allowed, split evenly; use fixed A1/B1/A2/B2 rotation, one shared target (100/200/300/custom), optional red, member-attributed team totals, and the Century red-miss/foul/yellow rules. Exact target ends the match; overshooting pots are rejected for the scorer to record an explicit foul. Saves and history are local and separate from individual Century. No remote sync or schema exists.
- **Shootout:** follow the current unified owner-approved requirements and implementation in `features/shootout/`. It uses standard snooker scoring, a configurable timed/unlimited match, a fixed 15-second shot clock, zero-penalty timeout turn changes with a three-second transition, immediate overall expiry, and standard best-of frame conventions. The older Shootout V1/V2 draft below is superseded. Original synthesized audio assets and playback are implemented; verify audible behavior on physical devices before release.
- **American 8-ball and 9-ball:** separate pool engines are required; pool does not reuse snooker values, fouls, or frame logic. Rulebook/variation choices and other details in `SCORING_RULES.md` remain unresolved.
- **Practice Mode:** no rules or implementation were found. Treat objectives, session structure, timing, metrics, and persistence as unresolved.

### Points Mode — implementation and remaining decisions

Preserve these requirements exactly:

- Support up to 12 players.
- Points Mode is frame-based and has points/money settlement.
- The user selects the number of frames; do not force it into ordinary Best-of match formats.
- After each frame, calculate circular differences: A−B, B−C, and so on, with the last player compared with the first.
- Accumulate those differences in a running zero-sum player bank.
- Track a separate table/club account, T.
- Players may join or leave only at frame boundaries.
- A join starts at zero and contributes T from that frame. A departure closes the full historical monetary balance in the accounting ledger, clears the active balance, and preserves the player’s frame/T records without a discount. No payment or transfer is processed on departure.
- Standard Snooker pot, turn, ball-on, foul-value, and referee decision rules apply inside Points frames. Misses pass the turn without a deduction; fouls deduct from the offender; granted replays deduct the potted points from the giver.
- The selected frame count is a planned/display target. The scorer ends the match manually. The actual club/table bill is separate from T.
- Positive/negative/zero balances use green `+`, red `−`, and neutral styling throughout Points Mode.
- Points history and statistics are separate from Standard Snooker and Doubles.

Points Mode foul/replay changes apply to adjusted frame scores, not to T or a separate penalty account: ordinary fouls debit the offender’s frame score; replay pots are deducted from the replay giver when the replay taker misses; a replay foul credits the giver. The shared snooker foul decision records the calculated/confirmed value, free-ball selection, and current-position/replay choice. Club-bill credits and equal discount/shortfall shares are auditable and capped. Remaining limits: physical ball coordinates are not modeled, FX conversion between currencies is unspecified, and remote sync requires an approved additive schema/repository design; do not apply migrations.

## Player profiles and competitive system

The product requirements establish a single player identity with profile, match/tournament history, statistics, achievements, and rankings. Statistics and rankings must be separated by discipline and by non-comparable game mode.

The current product direction also calls for:

- Separate snooker and pool leaderboards, with mode-specific statistics.
- Elo-style ratings with provisional eligibility rules.
- Geographic ranking filters (the existing Rankings placeholder names Club, City, Country, and Worldwide).
- Badges/achievements, friends, privacy controls, challenges, and match sharing.

These are planned product requirements, not working features. Existing product documents say ranking scope/formula, statistic lists, achievement catalog, default profile visibility, and details of privacy/challenges remain unresolved; they do not specify an Elo algorithm or provisional thresholds. Treat Elo style and geographic filters as direction only until exact rules and eligibility are confirmed. Friends screen currently has no sample data or functional requests/challenges.

## Supabase and data integrity

The repository currently contains these migrations, and no other migration files were found during preparation of these instructions:

- `supabase/migrations/20261202180000_standard_snooker.sql`: creates `profiles`, `guest_players`, `matches`, `match_participants`, `frames`, `frame_results`, and `scoring_events`; adds indexes, match membership/scorer helper functions, RLS, policies, and authenticated grants. It supports the Standard Snooker schema represented in the app.
- `supabase/migrations/20261203010000_doubles_match_modes.sql`: additively extends game modes, best-of and slot constraints, stores derived team slots, and adds deferred roster and slot-validation triggers for Standard Snooker and Doubles V1/V2. The file contains rollback SQL in comments; do not execute it.

These migrations do not constitute the proposed multi-tenant club schema in `DATABASE_SCHEMA.md`; that document is a design proposal, not a migration. Local inspection cannot establish which migrations were applied to any hosted Supabase project.

Rules for all persisted data:

- Never expose, print, commit, or copy credentials. `cueiq_mobile/env.json` is local configuration and must remain untracked. Use only the public anon/publishable key in the client; never use a service-role key there.
- Do not apply migrations, alter Supabase data, or change project settings without explicit user approval. Migrations must be additive, reviewed, tested, and coordinated with the current schema state.
- Accepted scoring events must be saved locally before reporting success. Never silently discard local events or change event IDs on retry. Preserve event ordering/history, undo records, recovery/version behavior, duplicate detection, and conflict handling.
- Do not weaken constraints, RLS, or persistence guarantees to make a feature easier. Avoid destructive edits to event history. Any event/projection consistency issue must be surfaced and repaired deliberately.
- Database access must continue through the owning repositories. Check RLS and migration effects for any persistence change; client-side checks alone are not authorization.

## Development rules

- Inspect `git status` and relevant implementation before editing. Read the related tests, migrations, and product rules too.
- Preserve existing code, architecture, identifiers, Git history, local event formats, and user changes. Never discard or overwrite uncommitted work.
- Keep game engines independent and pure. Do not move scoring rules into widgets, repositories, or a generic engine shared across unlike formats.
- Make focused changes in the module that owns the behavior. Avoid unrelated refactors, duplicate rule implementations, fake/sample data, and claims that planned features work.
- Do not add dependencies unless necessary and explain their purpose and removal cost.
- Add focused tests for new/changed behavior, including important rejected actions, boundaries, persistence/recovery, and mode-specific rules. Run `flutter analyze` and relevant `flutter test` checks when implementing; report exact failures and any checks not run. Do not run database migrations as part of checks.
- Update the relevant product/rule documentation and changelog when behavior or an agreed rule changes. Preserve unresolved decisions explicitly.
- Keep user-facing UI consistent with the existing dark/emerald design and mobile-first layout.

## Git and tool handover

- GitHub repository `https://github.com/umerkd-commits/PotIQ.git` is the shared source of truth. `main` is the stable branch.
- Only one AI development tool may actively edit this checkout at a time. Separate clones/branches may be used for parallel work, but merge through Git and inspect conflicts before continuing.
- Check `git status` before each task. Never reset, force-push, rewrite history, delete changes, or clean the working tree without explicit approval.
- Keep work on a focused branch where appropriate. Use clear commits and push only approved work. Do not assume uncommitted files are shared through Git.
- Before handing the checkout to another tool, stop editing, inspect status/diff, and ensure changes are safely committed or otherwise deliberately transferred. Fetch/pull the intended branch in the receiving checkout and verify the commit before editing.
- Coordinate any Supabase schema work separately from code handoff. Do not let two tools apply changes to the same backend concurrently.
