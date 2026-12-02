# PotIQ Technical Architecture

Status: proposed architecture, 2026-12-02. Nothing in this document has been implemented. Structural changes to `cueiq_mobile/` and creation of the other applications wait for approval.

## 1. System context

```text
Players                         Club staff                      Spectators
   │                                │                                │
   ▼                                ▼                                ▼
Flutter app                   Next.js club                    Next.js public
cueiq_mobile                  dashboard                       web + TV board
   │                                │                                │
   └──────────────┬─────────────────┴────────────────┬───────────────┘
                  ▼                                  ▼
           Supabase Auth                      Platform admin
           user session                       Next.js, separate host
                  │
                  ▼
        PostgreSQL + Row Level Security
        Realtime
        Storage
        Edge Functions (authoritative scoring, privileged jobs)
```

PotIQ is one platform with four clients. The database is the system of record. Clients are replaceable. A modified client must still fail closed, because tenant isolation and scoring acceptance happen on the server.

## 2. Technology choices

| Layer | Choice | Why this is the approved stack |
| --- | --- | --- |
| Player applications | Flutter, Dart | One mobile codebase for Android and iOS, as required. |
| Club dashboard | Next.js, TypeScript | Required responsive operational web app. |
| Public web | Next.js, TypeScript | Required public pages, QR landing, and television boards. |
| Platform admin | Next.js, TypeScript | Same web stack, separate application so it is not mixed into club management. |
| Data, auth, realtime, files | Supabase | Required backend: PostgreSQL, Auth, Realtime, Storage. |
| Privileged logic | SQL functions and Edge Functions | Keeps the service role off every client. Scoring authority is a function, not a browser. |
| Version control | Git, GitHub when a remote is added | The local repository already exists. No remote is configured yet. |

No additional framework, state library, or payment provider is selected in this phase.

### 2.1 Existing Flutter scaffold

| Fact | Value |
| --- | --- |
| Path | `cueiq_mobile/` |
| Dart package | `cueiq_mobile` |
| Version | `1.0.0+1` |
| SDK constraint | `^3.14.0` |
| Flutter revision in `.metadata` | `ae9b586f34a8443573f82ef57c3bf914a908cbf7`, stable channel |
| Android application id | `com.cueiq.cueiq_mobile` |
| Android display name | `cueiq_mobile` |
| iOS bundle id | `com.cueiq.cueiqMobile` |
| Application code | `lib/main.dart` counter sample only |
| Test | `test/widget_test.dart` counter smoke test |
| Dependencies beyond Flutter | `cupertino_icons`, and `material_ui` |
| Platforms generated | Android, iOS, web, Linux, macOS, Windows |
| Git | Repository directory is still `CueIQ/`. One commit: `c57e094` (`Initial CueIQ Flutter scaffold`). Branch `main`. No remote. |

The sample imports `package:material_ui/material_ui.dart` rather than `package:flutter/material.dart`. The first coding milestone verifies the project analyzes and runs before product screens replace the sample. This document does not change that sample.

The product brand is PotIQ. Store identifiers should be confirmed before release. `com.cueiq.cueiq_mobile`, `com.cueiq.cueiqMobile`, and the label `cueiq_mobile` are still the scaffold values. They were not changed when the documentation brand became PotIQ.

## 3. Application responsibilities

### 3.1 Player mobile

Owns the player experience described in the product requirements: account, profile, club discovery, membership, joining and following matches, history, statistics, rankings, tournaments, notifications, achievements, and settings.

Does not own:

- Platform administration.
- Club pricing configuration.
- Authoritative billing calculation.
- The rulebook. The phone submits an action and renders the returned state.

Suggested client modules are listed in [PROJECT_GUIDE.md](PROJECT_GUIDE.md). They are created when mobile implementation is approved.

### 3.2 Club dashboard

Owns operational workflows: locations, branding, tables, sessions, bills, customers, players, staff grants, match setup, tournaments, club rankings, analytics, and subscription display.

A tablet on the club floor may be the scoring device. That device still submits actions to the authoritative engine. It does not commit a locally invented result.

### 3.3 Public web

Owns anonymous and lightly authenticated reading:

- Club discovery and public profiles.
- Public player profiles.
- Leaderboards and tournament pages.
- Match pages opened from a QR token.
- A television layout of a match or, later, a club wall.

Anonymous visitors use a token or a public projection. They do not receive the anon key's default access to base tables. Public data is served by views or functions that list explicit columns.

### 3.4 Platform admin

Owns PotIQ-operator workflows only. Authorization requires a row in `platform_roles`. Club membership does not grant these routes, and a platform role does not by itself grant a club staff role.

Support access to a club's private data, if the business later allows it, is an audited impersonation or break-glass action. It is not a side effect of being an administrator. That workflow is **unresolved**.

## 4. Identity

Supabase Auth stores credentials and the session. `auth.users.id` is the account id.

Application data hangs off that id:

| Record | Cardinality | Meaning |
| --- | --- | --- |
| `profiles` | One per account | Name, avatar, locale, preferences. |
| `player_profiles` | One per account that plays | Public player fields, preferred club, verified flag. |
| `platform_roles` | Zero or more | Platform administration grants. |
| `organization_memberships` | Zero or more | Owner, manager, or staff at a club business. |
| `player_memberships` | Zero or more | Player relationship to a club. |

A person who owns a club and plays snooker has one auth user, one profile, one player profile, one owner membership, and one player membership. Creating a second auth user for the same person is a product defect.

Roles are not a single column such as `users.role`. A single column cannot represent owner-at-club-A and player-at-club-B.

Sign-in methods are **unresolved** beyond Supabase Auth. Email and password is the assumed starting method and is not approved as the only method. Phone OTP, Google, and Apple are common for a store app and need a product decision before the auth phase.

## 5. Multi-tenant model

**Proposed and blocking.** Approve this shape before writing migrations.

- `organizations` is the tenant. Subscriptions, branding defaults, and staff authority attach here.
- `locations` are physical sites owned by one organization.
- Tables, sessions, and matches attach to a location and also store `organization_id` so policies and indexes do not need a join to prove the tenant.
- A one-site club is an organization plus one location, created together during club registration.

Private rows always include `organization_id`. Queries from club software always run under the caller's session. The policy allows the row when the caller has an active membership in that organization and, for writes, the required permission.

Platform-wide public data (a public club profile, a public leaderboard entry) is exposed through a narrow function, not by disabling RLS.

Players are global identities. Their memberships link them to organizations. A player statistics row is scoped by discipline and mode, and may also be scoped to an organization when the ranking is a club ranking. A global statistic, if the product later confirms global rankings, uses a null organization scope rather than a copy of the match stored in a second private table.

### 5.1 Isolation rules

- A membership in organization A never satisfies a policy for organization B.
- Storage object paths are prefixed by organization id for club files and by user id for avatars. Policies mirror the database.
- Logs and analytics queries include the tenant predicate.
- Tests create two organizations and assert cross-reads fail for every private table.
- The service role bypasses RLS, so it is not used in client code and is not used in a function that forgets to filter by tenant.

## 6. Permissions

Permissions are rows, not scattered conditionals.

1. `permissions` is the catalog of keys in [PRODUCT_REQUIREMENTS.md](PRODUCT_REQUIREMENTS.md).
2. `role_permission_defaults` gives a role its starting keys.
3. `membership_permission_grants` and `membership_permission_denies` record what an owner changed for one person.
4. A SQL function `has_permission(organization_id, permission_key)` is the only check RLS policies and Edge Functions use.

Effective permission = (role default OR explicit grant) AND NOT explicit deny. The owner role is the exception: owner defaults cannot be denied except by transferring ownership. This exception is **proposed**.

The interface may hide a button when `has_permission` is false. The button is not the control. The table policy is the control.

Location-limited staff are **unresolved**. The schema reserves `organization_memberships.location_id` as nullable. Null means the membership covers every location of the organization. A non-null value limits operational data to that location. Approve or remove this column before migration.

## 7. Authoritative scoring

**Proposed and blocking.**

Clients send intents. The server applies the engine and stores the next state.

```text
Client action
  → RPC apply_match_action(match_id, expected_version, client_event_id, action)
      → lock the match row
      → if client_event_id already stored, return the previous result
      → if expected_version ≠ state_version, return the current state and a conflict
      → load the rules snapshot
      → dispatch to the engine registered for game_mode
      → on rejection, store nothing and return the violation
      → on acceptance, append match_events, update state, increment state_version
      → Realtime delivers the row change to subscribers
```

Why the engine lives on the server:

- The club dashboard and the player app would otherwise each implement the rules.
- A modified client could submit an impossible frame.
- Reconnection has a single sequence to resume from.
- Tests of the rules do not require a device.

The recommended implementation is a TypeScript engine package, `packages/scoring/`, invoked by an Edge Function or by a trusted server path. PostgreSQL stores the state and the event log and enforces the version and idempotency constraints. The database does not contain eight procedural rulebooks in SQL.

**Alternative, not chosen unless approved.** A Dart engine inside Flutter, with the server only storing events the phone already applied. That alternative gives the phone authority and will diverge as soon as the web dashboard can also score. It becomes relevant only if offline scoring is a confirmed requirement.

### 7.1 Offline and conflicts

**Confirmed need.** Temporary network loss, reconnect, duplicate prevention, and recovery.

**Proposed behaviour.**

- The device may show an optimistic update while a request is in flight.
- If the request fails because the version moved, the device discards the optimistic update and shows the server state.
- The device retries the same `client_event_id` until it receives a definitive acceptance or rejection. The server applies that id once.
- There is no merge of two offline scorebooks. The server sequence is the match.
- A device that was offline queues actions only in order, and only while it still holds the version those actions were based on. If it does not, it resyncs and the scorer re-enters the action.

Full offline play for an entire frame is **unresolved** and is not part of this design.

### 7.2 Engine contract

Every engine is a pure module:

- `initialState(participants, rulesSnapshot) -> state`
- `apply(state, action, rulesSnapshot) -> accepted state or violation`
- `isComplete(state) -> boolean`
- `publicView(state) -> redacted state`

Engines do not read the clock from the wall. The caller passes `occurred_at`. Engines do not read the database. They do not import UI code.

Each mode has its own state type, action type, and tests. Shared pieces are limited to the envelope: participant slots, a clock value, and the event wrapper.

The physical table is not simulated. PotIQ enforces structural scoring rules (ball order, points, turn, rack, clocks, configured fouls). The scorer declares physical outcomes the software cannot see, such as a miss or a snooker. Those declarations are explicit actions, not guesses.

## 8. Live updates

Supabase Realtime subscriptions listen to the match row and to new `match_events` for that match id. Subscribers filter by primary key. Clients do not subscribe to every match in the platform.

The row update is enough to redraw. The event list is the audit trail and the recovery log. A client that connects late calls `get_match_state` and then subscribes.

Television boards and spectator phones use the public function, which returns the redacted view and subscribes only if the token is still valid. Token checks are repeated on a short interval or on the next action. An exact interval is **unresolved**.

## 9. QR access

1. When a match is created, the server generates a high-entropy token and stores only its hash.
2. The QR code encodes an HTTPS URL on the public web origin, plus the token.
3. The public page calls `open_match_by_token(token)`.
4. The function checks hash, expiry, and `revoked_at`, then returns the public view.
5. A participant join, where permitted, is a different token scope or a second step that requires an authenticated user and a permission check. Spectators are not upgraded to scorers by the public token.
6. Staff can revoke a token. Revocation writes an audit record.
7. The URL does not contain an email, a phone number, a user id that is useful on its own, or a service key.

Token lifetime and whether the raw token is shown once or stored for reprinting are **unresolved**. Reprinting requires either storing the raw token encrypted or rotating it. The proposal is to store only the hash and allow staff to rotate the token, which invalidates printed codes. Approve this before implementation.

## 10. Tables and billing

A table belongs to one location. Its discipline capabilities and rate card are data.

A **session** is billed occupancy. A **match** is scored play. A session may contain zero, one, or many matches. A match may reference the session that was open on that table. The product has not confirmed whether a match can exist without a session. The schema keeps `table_session_id` nullable until that is decided.

Billing algorithm, proposed:

1. On start, copy the active rate onto the session: currency, minor units per hour, rounding mode, and price-row id.
2. Record intervals for running and paused time.
3. On end, compute the charge from the snapshot and the intervals with integer arithmetic.
4. Store the result on the session. Keep the intervals so the charge can be recomputed.
5. A manual change is a `billing_adjustments` row with a reason and an actor. It does not erase the computed amount.

The rounding mode is stored because it is **unresolved**. The engine must not assume "round to the nearest minute" until the club product owner chooses a preset.

Multiple currencies mean each rate has a currency code. PotIQ does not convert currencies in this phase.

## 11. Statistics, rankings, tournaments

Match results are the source of truth. Statistic tables are projections and can be rebuilt from results. A statistic row names the discipline and the game mode. The rebuild job never sums across disciplines.

Rankings read from results or from the projections. A ranking list is scoped by discipline, mode, and either an organization or the platform. The formula is **unresolved**. The schema can store a list and ordered entries without committing to Elo, win rate, or frames difference.

Tournament matches are ordinary matches with a tournament id and a slot id. They use the same engines. Bracket shape is configuration. The first bracket type is **unresolved**.

## 12. Player subscriptions

The first commercial product is a player subscription. Club plans stay in the schema for a later phase and do not grant player access. Nothing in this section is implemented. The Flutter app must not contain prices or payment-provider calls.

### 12.1 One entitlement, three billing channels

Access is a server decision. Billing is a channel that feeds that decision.

| Channel | Who charges the player | How the server learns about it |
| --- | --- | --- |
| `app_store` | Apple, through In-App Purchase | App Store Server Notifications, verified on the server |
| `play_store` | Google Play Billing | Play developer notifications and purchase-token verification |
| `web` | A web provider that is not chosen yet | That provider's signed webhooks |
| `manual` | Nobody | An operator grant or an invitation promotion |

iOS digital access sold inside the iOS app has to use the App Store channel. Android digital access sold inside the Play app has to use the Play channel. The web channel is for checkout outside those apps. The app asks the server for the product identifier for its channel. It does not choose the amount.

A later adapter per channel translates a verified provider event into the same subscription row. The client is not one of those adapters.

### 12.2 Records

Detailed columns are in [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md).

- `subscription_plans` defines the player plan, including `trial_days`. The proposed trial is 14 days.
- `subscription_prices` holds one current amount per market. Proposed rows, not seeded: Pakistan, PKR 200000 minor units (PKR 2,000); United Arab Emirates, AED 3000 minor units (AED 30). Each row can store the Apple product id, the Google product id, and a web price id.
- `player_subscriptions` is the billing agreement: status, period end, cancel-at-period-end, and the provider subscription id.
- `player_access_grants` covers the initial trial, a promotional period, and a manual extension. Grants do not overwrite the store subscription.
- `payment_events` is an append-only log of verified provider events. It stores no card numbers.
- `player_invitations` and `player_invitation_redemptions` let the founder issue a code and see which accounts used it.

### 12.3 Trial and registration

Email, Google, and Apple sign-in all create the same Supabase user. Google and Apple are required before the subscription launch and are not added in the current app build.

After the first profile exists, a database function starts a trial when that user has never had a player trial or a player subscription. The function is idempotent. Invitation redemption can add a separate grant when the invitation says so. Registration works with no code.

The client cannot insert a subscription or a grant.

### 12.4 What the player sees

`get_my_subscription()` returns status, renewal timestamp, currency, amount, channel, and whether cancellation is scheduled. The renewal timestamp is the trial end during a trial and the current period end while a paid subscription renews. The Flutter screen, when it is built, renders that payload and does not format a private price list.

Cancel calls `request_subscription_cancellation()`. For store channels, the server starts the store flow and waits for the store notification before changing status. Access remains until the period end. Profile, match, and statistics rows are not deleted when the status becomes `expired`.

### 12.5 Enforcement

`player_has_access(user_id)` is true while a grant or an active subscription covers the current time. Policies and Edge Functions call it for features the plan marks as paid. Profile and match-history reads stay allowed after expiry. Which other features are paid is unresolved, so no screen is locked by this design yet.

Players can read their own status through the function. They cannot update price rows, grants, or provider identifiers. Webhook handlers use the service role and reject unsigned events.

Club limits continue to use organization subscriptions when that phase starts. A club plan does not satisfy `player_has_access`.

## 13. Files

| Bucket | Path | Who can write |
| --- | --- | --- |
| `avatars` | `{user_id}/...` | That user |
| `club-media` | `{organization_id}/logo` and gallery paths | Membership with `club.branding.manage` |
| `match-assets` | Reserved | Not used until a real asset exists |

Images are validated for type and size at upload time. Public pages receive a public URL or a signed URL according to the object's visibility. Exact size limits are **unresolved**.

## 14. Audit

`audit_logs` records actor, organization, action, entity, before and after JSON for sensitive changes, and timestamp. Required events:

- Membership and permission changes.
- Price changes.
- Session adjustments and voids.
- Match voids, result corrections, and token revocations.
- Subscription and feature-flag changes.
- Platform support access, if that capability is approved.

Audit rows are insert-only for application roles.

## 15. Secrets and environments

| Secret | Where it may live |
| --- | --- |
| Supabase URL and anon key | Client configuration. The anon key is public by design and is still not a service credential. |
| Service-role key | Server secret manager or local uncommitted env for server scripts. |
| Database password | Server and local Supabase only. |
| Store signing keys | The developer's secure store, outside Git. |

Proposed environments, when infrastructure work is approved: `local`, `preview`, and `production`. Each has its own Supabase project. Migrations move forward through those environments. Production is never the first place a migration runs.

## 16. Data flow examples

### Create a club

1. An authenticated user submits the club name and the first location.
2. A function creates the organization, the location, default branding, and an owner membership in one transaction.
3. RLS then allows that user to configure tables.

### Start a table session

1. Staff with `tables.session.operate` select a free table.
2. The function snapshots the current rate, inserts the session, and marks the table occupied.
3. The dashboard listens for table and session changes at that location.

### Score a ball

1. A device with `matches.score` sends `pot` with a client event id and the expected version.
2. The snooker engine accepts or rejects it.
3. Subscribed phones and the television board render the new frame score.

### Scan a QR code

1. The camera opens the public URL.
2. `open_match_by_token` returns players' display names, scores, and clocks.
3. It does not return emails, membership notes, or the bill.

## 17. Testing architecture

- Engine tests run in the scoring package and do not need a device or a database.
- SQL policy tests run against local Supabase with two tenants and one user who is a member of only one.
- Contract tests feed the same action fixtures through the RPC and assert the stored event and state.
- Client tests cover forms, permission-hidden actions, and reconnect behaviour with a fake server.
- End-to-end tests cover one club journey: sign in, open a table, start a session, score a short frame, open the QR page as a spectator, end the session, and see the charge.

A green Flutter build of the counter sample is not a test of PotIQ.

## 18. Decisions still blocking implementation

These are repeated in the roadmap so they can be answered in one place.

1. Approve the organization-and-location tenant model.
2. Approve server-side scoring as the only rules implementation for the first release.
3. Choose the first sign-in methods.
4. Decide whether staff can be limited to one location.
5. Decide session rounding, pause billing, and tax.
6. Decide who may score and who may verify a result.
7. Resolve the game-format questions in [SCORING_RULES.md](SCORING_RULES.md) for whichever format is scheduled first.
8. Confirm store bundle ids and the public web domain before release, not necessarily before local development.

## 19. What this architecture refuses to do

- Trust the client to filter another club's rows.
- Put eight games inside one scoring function.
- Silently treat Century Mode or Points Mode as standard snooker.
- Take card payments in this phase.
- Let a public QR token become a staff credential.
- Rewrite historical bills when a hourly rate changes.
