# Changelog

Meaningful changes to PotIQ are recorded here. Product versions begin when a release exists. Until then, entries are dated documentation and architecture milestones.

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
