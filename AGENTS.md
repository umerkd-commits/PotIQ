# PotIQ Project Instructions

These instructions apply to the existing PotIQ repository. Read the relevant implementation and linked product documents before changing behavior. The repository and its GitHub remote (`umerkd-commits/PotIQ`) are the shared source of truth for Codex and Grok Build. The current stable branch is `main`.

When documentation conflicts with implementation status, inspect the source, tests, and migrations and describe what is actually present. Do not treat a proposed design or roadmap item as implemented. Product decisions supplied by the owner in the current task take precedence over older conflicting proposals; preserve unresolved details instead of guessing.

## Product and design direction

PotIQ is a mobile-first snooker and billiards platform. The Flutter player app is the current development priority. Club management is deferred. Preserve the existing app, package and platform identifiers, authentication, repository boundaries, persistence formats, database history, and working behavior. Do not rebuild the app or replace its architecture as a shortcut.

The visual identity is dark charcoal/black with emerald green accents. Keep the app polished, legible, consistent, and designed for phone use at a table. Existing design tokens and components take precedence over introducing parallel styles.

## Technology and architecture

- The player client is Flutter/Dart in `cueiq_mobile/`; Supabase provides Auth and remote match storage.
- `cueiq_mobile/lib/main.dart` is the composition root. It reads public Supabase URL and anon/publishable key compile-time values and constructs repositories. Missing/invalid configuration leads to a setup screen. Never put a service-role key in a client.
- Authentication is behind `AuthRepository`; `SupabaseAuthRepository` implements email/password registration and sign-in, sign-out, auth session updates, and the `potiq://login-callback` confirmation flow.
- The authenticated player shell has five tabs: Home, Play, Rankings, Friends, Profile. Rankings and Friends are currently placeholder experiences.
- Standard Snooker logic is in `features/snooker/domain/`; match records/replay are in `features/snooker/data/`; presentation is in `features/snooker/presentation/`.
- Doubles V1/V2 logic is in `features/doubles/domain/`, records and persistence in `features/doubles/data/`, and screens in `features/doubles/presentation/`. V1 and V2 have separate engine entry points and visit policies, with shared doubles state/table logic and snooker action types. Preserve these boundaries and do not merge game rules into widgets.
- Standard Snooker uses `LocalFirstMatchRepository` plus `LocalMatchStore`; Doubles uses `LocalDoublesRepository`, separate V1/V2 `DoublesStore`s, and `SupabaseDoublesRepository`. Local event snapshots, stable event IDs, upload markers, replay, retry, and undo are part of data integrity.
- Supabase repositories write to the existing schema. Read the relevant repository and migration before changing persistence. Do not create a parallel data path without a concrete need.

## Implementation status

### Implemented

- **Authentication:** email/password registration and sign-in, sign-out, confirmation-link callback handling, validators, and configuration/setup messaging. Google/Apple sign-in, recovery flows, and profile editing are not implemented.
- **Player shell:** Home, Play, Rankings, Friends, Profile tabs. Home and Play connect to implemented match flows. Rankings and Friends currently show unavailable/placeholder content. Profile displays account identity and supports logout; it is not a full profile editor.
- **Standard Snooker Singles:** the pure Dart engine handles ball values, scoring, breaks, turns, safeties and misses, foul penalties, free-ball decisions and nominations, Foul and Miss choices, touching-ball and accidental movement decisions, out-of-turn fouls, frame concession, stalemate re-rack, colour clearance, re-spotted black, frame/match completion, and event-based undo. Consult engine and tests for exact semantics; do not infer rules beyond them.
- **Standard Snooker persistence:** accepted actions are stored locally before upload. Event identity is retained for retries; upload conflicts are detected; local history can be reopened and replayed. Undo is recorded in event history. Match creation still uses the remote repository before a local snapshot is written, so a new Standard Snooker match is not fully startable offline.
- **Doubles V1/V2:** local match creation and scoring, undo, history, persistence, event retry, team scoring, and individual player contributions exist. The current V1 visit pattern is A1, B1, A2, B2, with a player retaining a break; V2 alternates teammates after a successful pot and advances the visit after a miss. Slots 0/2 are Team A and 1/3 Team B. Current engines use shared snooker actions/state transitions; the older scoring specification says doubles rules need confirmation, so do not silently broaden or reinterpret these rules.
- **Match history/statistics:** Standard Snooker history and details are implemented. Standard Snooker statistics and head-to-head are derived from match event/state data. Doubles has separate per-mode statistics and individual contribution totals. These are app calculations, not a complete competitive ranking system.
- **Tests:** `cueiq_mobile/test/` contains engine, flow/widget, auth, navigation, local storage/recovery, match statistics, and Supabase repository round-trip coverage. The real Supabase round-trip test is credential-gated and may be skipped. Existing test names are not proof that a remote project or migration is currently healthy.

### Planned or partially implemented

- The five-tab destinations exist, but Rankings and Friends functionality is not implemented.
- Player profile exists as an identity/logout screen; edit, avatar, preferences, and privacy controls are planned.
- Supabase schema and repositories cover current player matches, not the full proposed club/tenant platform.
- Doubles Supabase integration has repository code and a credential-gated round-trip test. Live integration verification depends on the matching migration having been applied in the intended Supabase project; do not assume that it has.
- Clubs, discovery, memberships, table operations, billing, tournaments, public web/QR, notifications, subscriptions, and admin tools are product plans, not implemented features.

## Game-mode roadmap and rule boundaries

The owner’s current intended sequence is:

1. Standard Snooker Singles — implemented.
2. Doubles Snooker V1/V2 — implemented; live Supabase integration verification remains important.
3. Points Mode — next milestone.
4. Century Mode.
5. Team Century.
6. Shootout V1/V2.
7. American 8-ball.
8. American 9-ball.
9. Practice Mode.

Older `SCORING_RULES.md` and `DEVELOPMENT_ROADMAP.md` contain a different proposed order. Follow the sequence above when discussing product priority, while retaining their documented rule constraints. Do not enable or implement a mode by borrowing another mode’s rules.

Rules documented in the repository:

- **Standard Snooker:** ball values and a set of common actions are in the engine. The rules specification still lists product decisions such as adopted rulebook edition, foul list/points, free-ball policy, re-spotted black policy, match-length field, and event permissions. Report any mismatch between the implemented behavior and the adopted rules rather than assuming the engine settles every product decision.
- **Doubles V1/V2:** current code and tests establish the rotation described above. The specification’s additional questions include order changes between frames, foul behavior, break attribution, substitutions, and which standard-snooker decisions apply. Do not invent extensions.
- **Points Mode:** owner-confirmed milestone requirements are below. The repository’s `SCORING_RULES.md` does not contain the original detailed rules beyond identifying it as a custom format with its own engine. Preserve the supplied requirements and mark the remaining items unresolved.
- **Century Mode:** the repository confirms it is a custom independent format, but its original rules are not present. Objective, participants, table, scoring, fouls, clocks, attempt end, win/draw conditions, statistics, and configuration are unresolved.
- **Team Century:** no rules were found in current repository documentation or code. Treat all format rules, team structure, scoring, timing, completion, and results as unresolved.
- **Shootout V1:** documented facts are a 15-minute match clock and 15-second shot clock that later becomes 10 seconds. The transition point, scoring profile, expiration result, timeout penalty, reset/pause behavior, and other rule choices are unresolved.
- **Shootout V2:** documented facts are a 15-second shot clock and no overall match clock. It is independent of V1 and does not inherit V1’s 15-minute limit or 10-second reduction. Scoring profile, timeout penalty, match/frame length, clock changes, and other open scoring questions remain unresolved.
- **American 8-ball and 9-ball:** separate pool engines are required; pool does not reuse snooker values, fouls, or frame logic. Rulebook/variation choices and other details in `SCORING_RULES.md` remain unresolved.
- **Practice Mode:** no rules or implementation were found. Treat objectives, session structure, timing, metrics, and persistence as unresolved.

### Points Mode — next milestone

Preserve these requirements exactly:

- Support up to 12 players.
- Points Mode is frame-based and has points/money settlement.
- The user selects the number of frames; do not force it into ordinary Best-of match formats.
- After each frame, calculate circular differences: A−B, B−C, and so on, with the last player compared with the first.
- Accumulate those differences in a running zero-sum player bank.
- Track a separate table/club account, T.
- Players may join or leave only at frame boundaries.
- Settlement when a player leaves was discussed, but the exact agreed calculation is not recoverable from the current repository. Do not guess it.
- Retain the mode’s appropriate target/time settings. The target, time rules, and their relationship to the selected frame count are not specified in the repository and must not be invented.

`SCORING_RULES.md` additionally lists unresolved Points Mode questions: what constitutes/scorers a point; target, time period, or visits; balls on the table; foul/free-ball rules; whether frames apply in the original design; winner determination; club configuration; and mode-specific statistics. Resolve these with the owner before coding. Clarify how account T interacts with the zero-sum player bank and departure settlement. Use a mode-specific state and engine; do not put Points Mode in ordinary best-of code.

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
