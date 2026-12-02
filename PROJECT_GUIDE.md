# PotIQ Project Guide

This document is the permanent engineering guide for PotIQ. Developers and AI coding agents read it before changing the repository. Product behaviour lives in [PRODUCT_REQUIREMENTS.md](PRODUCT_REQUIREMENTS.md). System design lives in [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md). If those documents disagree with code, stop and resolve the disagreement in documentation before expanding the implementation.

## Product in one paragraph

PotIQ is a player-first platform for snooker, American 8-ball, and American 9-ball, with club operations planned later. One person has one account and may later also be a club employee or owner. The first commercial product is a recurring player subscription. Prices, trials, and payment channels are server data. The backend is the authority for permissions, entitlements, and match results.

## Instructions for AI agents

1. Read this guide, the product requirements, the technical architecture, and the scoring rules before implementing a feature.
2. Inspect the existing files before creating new ones. Preserve `cueiq_mobile/` unless the task explicitly approves a structural change.
3. Do not overwrite `cueiq_mobile/lib/main.dart` as a side effect of documentation or scaffolding work.
4. Do not install a dependency until the task explains why the platform cannot be built without it.
5. Do not create production database tables, Supabase projects, or live payment integrations unless the task explicitly requests that phase.
6. Do not invent scoring rules. If [SCORING_RULES.md](SCORING_RULES.md) marks a rule unresolved, stop and ask. A standard rule from another format is not a substitute.
7. Do not enforce security only in the Flutter or Next.js interface. Permissions and tenant isolation are enforced in PostgreSQL Row Level Security and in server-side functions.
8. Do not put the Supabase service-role key in a mobile app, a browser bundle, or a committed file.
9. Keep scoring logic out of widgets and page components. A game engine is a pure module with its own state, validation, configuration, and tests.
10. Prefer editing the module that owns the behaviour. Do not add a second copy of a rule, permission, colour, or price.
11. Club-configurable values (prices, colours, enabled formats, role grants, plan limits) come from data, not from constants scattered through screens.
12. When a change affects persisted match state or money, include a migration, an audit record, and tests.
13. A successful build does not prove a scoring rule. Game engines need tests for legal actions, illegal actions, and end conditions.
14. Leave unrelated refactors and drive-by formatting out of the change.
15. Record meaningful behaviour changes in [CHANGELOG.md](CHANGELOG.md).
16. Do not hardcode subscription prices, currencies, or payment-provider logic in Flutter or Next.js. The client displays amounts and product identifiers returned by the server. Do not add a payment SDK until the core player app is working and that phase is explicitly approved.

## Repository map

The current repository contains the Flutter scaffold and these documents. The product name is PotIQ. The repository directory is still `CueIQ/`, and the Flutter package is still `cueiq_mobile`. Those identifiers stay until a rename is explicitly approved. The following layout is the target. Folders marked **future** are not created until implementation of that application is approved.

```text
CueIQ/                            # on-disk repository directory; product name is PotIQ
├── README.md
├── PROJECT_GUIDE.md
├── PRODUCT_REQUIREMENTS.md
├── TECHNICAL_ARCHITECTURE.md
├── SCORING_RULES.md
├── DATABASE_SCHEMA.md
├── DEVELOPMENT_ROADMAP.md
├── DESIGN_SYSTEM.md
├── CHANGELOG.md
├── cueiq_mobile/                 # existing Flutter app; preserve
├── club_dashboard/               # future Next.js app for club staff
├── public_web/                   # future Next.js app for spectators and discovery
├── platform_admin/               # future Next.js app for PotIQ operators
├── backend/
│   └── supabase/
│       ├── migrations/           # future SQL migrations, reviewed before apply
│       ├── functions/            # future Edge Functions
│       ├── tests/                # future database and policy tests
│       └── config.toml
├── packages/
│   ├── scoring/                  # future authoritative TypeScript game engines
│   ├── contracts/                # future shared event and state schemas
│   └── config/                   # future shared non-secret configuration
├── documentation/
│   └── decisions/                # future architecture decision records
└── tests/                        # future cross-application integration tests
```

`platform_admin/` is an addition to the original folder sketch. Platform administration stays out of the club dashboard so a club owner never receives the platform operator interface by sharing a deployment or a navigation tree.

`packages/scoring/` is the recommended home of the authoritative engines. The mobile app still gets feature folders for scoring screens. Those screens collect actions and render state. They do not become a second rulebook unless offline scoring is explicitly approved. See [TECHNICAL_ARCHITECTURE.md](TECHNICAL_ARCHITECTURE.md).

### Mobile feature folders

Create these under `cueiq_mobile/lib/` when the mobile foundation phase starts. Do not create them during documentation-only work.

```text
lib/
├── main.dart
├── app/                          # composition root, routing, theme
├── core/                         # config, network, errors, design tokens
└── features/
    ├── authentication/
    ├── player_profile/
    ├── clubs/
    ├── snooker_scoring/
    ├── pool_scoring/
    ├── matches/
    ├── tournaments/
    ├── rankings/
    ├── qr/
    ├── notifications/
    └── settings/
```

Each feature owns its presentation and its client-side use cases. Shared widgets live in `core` or a small `shared` folder. A feature does not import another feature's private widgets. Cross-feature types belong to `packages/contracts` or to a client model generated from the database.

### Club dashboard feature folders

```text
club_dashboard/src/
├── app/                          # routes only
├── components/                   # reusable visual components
├── features/
│   ├── dashboard/
│   ├── tables/
│   ├── billing/
│   ├── players/
│   ├── staff/
│   ├── matches/
│   ├── tournaments/
│   ├── analytics/
│   └── settings/
└── lib/                          # supabase client, auth, permissions
```

Server-side data access for the club dashboard lives in server components, route handlers, or Edge Functions. Browser code sends the user session, never a service-role key.

## Application boundaries

| Experience | Project | Who uses it | May do |
| --- | --- | --- | --- |
| Player mobile | `cueiq_mobile/` | Players | Profile, discovery, membership, play, statistics, notifications |
| Club dashboard | `club_dashboard/` | Owners, managers, staff | Operate tables, billing, matches, staff, and club settings |
| Public web | `public_web/` | Spectators and prospective players | Public profiles, leaderboards, live boards, QR entry |
| Platform admin | `platform_admin/` | PotIQ staff | Tenants, plans, feature availability, support |
| Backend | `backend/supabase/` | All of the above | Identity, data, realtime, files, authoritative scoring and billing |

Flutter web, Linux, macOS, and Windows targets exist only because the Flutter scaffold generated them. They are not the public website and they are not the club dashboard. Removing those targets requires an explicit decision.

## Engineering rules

### Modularity

- One feature module owns one business capability.
- Files stay focused. A file that configures routes, calculates bills, and renders a table list needs to be split.
- Game engines are independent. Standard snooker, doubles, century, points, shootout, shootout v2, 8-ball, and 9-ball do not share one scoring function. They may share primitive types such as player slot, clock, and event envelope.
- UI imports an engine or a client of the engine. An engine never imports Flutter, React, or Supabase client widgets.

### Configuration

- Prices, currencies, tax treatment, enabled game modes, branding, permission grants, and subscription limits are stored data.
- A match stores a snapshot of the rules used to start it. Later edits to a club preset do not rewrite finished matches.
- Defaults, when a product owner has approved them, live in named presets. The engine receives the snapshot. It does not hide a second set of defaults in a branch.

### Data and money

- Primary keys are UUIDs generated in the database.
- Timestamps are `timestamptz` and stored in UTC.
- Money is an integer in minor units plus an ISO 4217 currency code. Floating-point money is not allowed.
- Billing and match history are append-only. Corrections are new adjustment or event rows linked to the original record.
- Every operational table that belongs to a club carries `organization_id`. Location-specific rows also carry `location_id`.

### Security

- Supabase Auth is the account system. Application roles are membership rows, not a single role string on the user.
- Row Level Security is enabled on every table exposed through the Data API.
- Clients use the anon key and the user session. The service role is restricted to server environments and is never prefixed into a mobile or `NEXT_PUBLIC_` variable.
- Public QR access goes through a token-checking function that returns a redacted view. Base match tables are not opened to the anonymous role.
- Score changes, price changes, permission changes, voids, and manual bill adjustments write an audit record.
- Input is validated at the database or Edge Function boundary even when the form also validates it.

### Testing

Every phase that adds behaviour adds tests in the same change.

| Area | Required proof |
| --- | --- |
| Authentication | Sign-up, sign-in, sign-out, and session refresh |
| Permissions | Allowed and denied actions for owner, manager, staff, player, spectator, and platform admin |
| Tenancy | A member of club A cannot read or write club B |
| Billing | Start, pause, resume, end, rate snapshot, rounding, and adjustments |
| Match creation | Valid setup is stored; invalid discipline, table, or participant setup is rejected |
| Each scoring engine | Legal actions, illegal actions, scoring values, turn changes, and win conditions |
| Tournaments | Registration, draw, result propagation |
| Realtime | Two clients observe one accepted event; a duplicate client event id does not apply twice |
| QR | Valid token reads a public board; revoked, expired, and malformed tokens do not |
| Database | RLS tests run against a database, not only against UI route guards |

### Documentation

- Update the relevant specification when behaviour changes.
- Record an architecture decision in `documentation/decisions/` when a choice is hard to reverse: tenancy shape, scoring authority, payment provider, or rulebook edition.
- Do not copy copyrighted rulebook text into the repository. Describe PotIQ behaviour and cite the rulebook edition the product owner has adopted.

### Git and environments

- The repository root is the Git root. Do not create a second Git repository inside `cueiq_mobile/`.
- Do not commit `.env` files, service-role keys, keystores, or store credentials.
- Do not force-push `main`.
- Do not rewrite Git history unless the task explicitly requests it.
- Local Supabase is the default place to develop migrations. Applying a migration to a shared or production project is a separate, explicit step.

### Dependency policy

Use the approved stack before adding tools.

| Need | Approved choice |
| --- | --- |
| Player apps | Flutter and Dart, one codebase for Android and iOS |
| Club, public, and admin web | Next.js and TypeScript |
| Database, auth, realtime, files | Supabase: PostgreSQL, Auth, Realtime, Storage |
| Privileged server logic | Supabase Edge Functions, where a database function is not the better fit |
| Source control | Git, with GitHub as the intended remote when the owner configures it |

A new library, language, or hosted service needs a short note in the change: what problem it solves, why the approved stack does not already solve it, and what it costs to remove later.

### Code style

- TypeScript is strict. Dart uses the existing `flutter_lints` baseline, tightened only when the mobile foundation phase starts.
- Names describe the domain: `table_session`, `match_event`, `organization_membership`. Avoid vague names such as `data`, `manager`, and `utils` for business logic.
- Comments explain a constraint or an invariant. They do not narrate the next line.
- User-facing copy is clear and specific. Empty and error states say what happened and what the person can do next.

### Definition of done for a feature

1. The feature lives in the module that owns it.
2. Permissions are enforced on the server for every read and write the feature introduces.
3. Tenant data cannot leak across organizations.
4. Configuration that clubs or platform admins must control is data, not a hardcoded branch.
5. Tests cover the success path and the important failure paths.
6. The specification and changelog are updated when the user-visible behaviour changed.
7. No secret was added to a client or to Git.

## What exists today

`cueiq_mobile/` is the Flutter scaffold from commit `c57e094`. Its only application code is the default counter sample in `lib/main.dart` and a matching widget test. The sample imports `package:material_ui/material_ui.dart`, and `pubspec.yaml` depends on `material_ui`. That is not the usual Flutter SDK import (`package:flutter/material.dart`). The sample also uses Dart dot-shorthand forms such as `.fromSeed` and `.center`. This assignment did not run the app and did not add or remove packages. The first implementation milestone verifies that the scaffold analyzes and runs, then replaces the sample only with approval.

There is no GitHub remote, no Supabase project, and no product UI.

## Approval gate

Architecture documentation is not permission to build the product. The next implementation milestone starts only after the product owner approves the architecture and answers the blocking questions in [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md).
