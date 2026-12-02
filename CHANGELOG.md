# Changelog

Meaningful changes to PotIQ are recorded here. Product versions begin when a release exists. Until then, entries are dated documentation and architecture milestones.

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
