# PotIQ Product Requirements

Status: architecture baseline, 2026-12-02.

This document states what PotIQ is for, who it serves, and what each experience must do. Items marked **Confirmed** come from the product specification. Items marked **Proposed** are architecture recommendations that still need approval. Items marked **Unresolved** must be decided before the related feature is built. This document does not invent the missing rules of custom game formats. Those gaps are listed in [SCORING_RULES.md](SCORING_RULES.md).

## 1. Vision

**Product name:** PotIQ.

**Confirmed.** PotIQ is a snooker and billiards club management and player engagement platform. It is a digital operating system for clubs, not only a scoring app. The category, audiences, and capabilities below are unchanged by the rename from the previous product name.

It serves three audiences:

1. Club owners and management, who are the primary paying customers.
2. Snooker and pool players.
3. Spectators and tournament audiences.

A club may offer snooker, American 8-ball, American 9-ball, or any combination. Additional billiards formats must be addable later without a rewrite of the platform.

## 2. Product principles

**Confirmed.**

- One person has one PotIQ account and may hold several roles.
- Club data is private to that club. Players may belong to many clubs without extra accounts.
- Permissions are enforced on the server.
- Operational settings, prices, branding, enabled formats, and subscription packages are configurable without a code change.
- Scoring formats are separate modules.
- Live match state has one authoritative server record.
- Public links must not expose private player or club data.
- Player registration is independent of any club.
- Players can register with Google, Apple, or email and password.
- Subscription eligibility is decided on the server. The app cannot grant itself a trial or a paid period.
- Prices and payment providers are configuration. They are not constants in the client.
- Payment capture is specified and is not implemented until the core player app is working.

## 3. Experiences

PotIQ is four experiences on one backend and one account system.

### 3.1 Player mobile application

**Confirmed.** Native Android and iOS application built with Flutter from one codebase. Distributed through Google Play and the Apple App Store.

Players can:

- Register and log in with Google, Apple, or email and password.
- Create and edit a personal profile, including a profile picture.
- Discover nearby clubs and search clubs by name and location.
- View club profiles and switch between clubs.
- Join a club or request membership.
- View tables and disciplines at a club.
- Join matches.
- Scan a QR code to open a live match.
- Follow live scores.
- View match history, personal statistics, and rankings.
- Participate in tournaments.
- Receive notifications.
- Track achievements.
- Manage account preferences.
- See subscription status and the renewal date.
- Cancel a subscription without losing the player profile or match history.
- Redeem a founder invitation, which is optional and is not required to register.

Statistics are separate for snooker, 8-ball, and 9-ball, and separate again for game modes where the mode changes the meaning of the statistic.

**Unresolved.**

- Whether a player can start an informal match that is not attached to a club table.
- Whether guest players can be added to a frame without a PotIQ account.
- The default visibility of a player profile.
- Which notification channels are required first: in-app, push, email, or a combination.
- Which features require an active trial or subscription. Profile and match history stay available after expiry. The rest of the paywall is not decided.
- Languages beyond English. Arabic has not been specified.
- Minimum age and the account-deletion process.

### 3.2 Club management application

**Confirmed.** A separate responsive web application built with Next.js and TypeScript. It must be usable on desktop computers, laptops, and tablets. It is the operational tool for owners and authorized staff.

Staff can:

- Register and configure a club.
- Manage branding and multiple locations.
- Add and manage tables, disciplines, and hourly rates.
- Track availability and mark tables occupied or unavailable.
- Start and end sessions, pause a session where the product allows it, and calculate the bill.
- Manage customers, players, matches, and tournaments.
- View club rankings, revenue, and operational analytics.
- Manage staff and assign permissions.
- Configure which game formats the club offers.
- Manage the club subscription.

The home dashboard prioritizes the work of running the club: which tables are free, which sessions are open, which matches are live, and what needs attention.

**Unresolved.**

- The exact pause rules for a table session, including whether paused time is billed.
- Rounding, minimum charge, grace period, and tax.
- Whether "customers" who are not PotIQ players are a separate directory (walk-in name and phone) or only player accounts.
- Which analytics are required for the first club release versus later.

### 3.3 Public web

**Confirmed.** A browser experience for people who may not have the app installed.

Includes:

- Public club profiles and club discovery.
- Public leaderboards.
- Public player profiles where the player has allowed it.
- Tournament pages.
- Live match scoreboards.
- QR-code match access.
- Television scoreboards.

A spectator who scans a match QR code gets a read-only scoreboard by default.

**Unresolved.**

- The television layout: single match, multi-table wall, or both.
- Whether public discovery is a map, a list, or both, and which map provider is acceptable.
- Whether spectator pages include match events in full or only the current score.

### 3.4 Platform administration

**Confirmed.** A separate interface for PotIQ platform administrators. It is not part of the club dashboard.

Administrators manage:

- Clubs and user accounts.
- Subscriptions and subscription packages.
- Platform-wide settings and feature availability.
- Permissions catalog and system analytics.
- Support and platform operations.

**Proposed.** This ships as its own Next.js application, `platform_admin/`, with its own deployment. A club hostname must not serve platform-admin routes.

## 4. Accounts and roles

**Confirmed.** One authentication account can be any combination of:

- Club owner.
- Club employee (manager or staff).
- Snooker player.
- Pool player.
- Tournament participant.

A club owner who also plays opens the club dashboard for club work and the player experience for personal play. The product does not create a second account to make that possible.

Access depends on permissions, and the backend enforces those permissions.

### 4.1 Role definitions

| Role | Scope | Authority |
| --- | --- | --- |
| Platform administrator | Whole platform | Manage tenants, plans, features, and support operations. No implicit access to play on behalf of a user. |
| Club owner | One organization | Full control of that organization's locations, staff, tables, pricing, players, tournaments, branding, and subscription settings. |
| Club manager | One organization, optionally limited to locations | The permissions the owner delegates. |
| Club staff | One organization, optionally limited to locations | Only the operational permissions granted to that person. |
| Player | Own profile, plus memberships | Manage the profile, join permitted matches, and use player features. |
| Spectator | A single match token or a public page | Read the public scoreboard. No scoring and no private data. |

**Confirmed.** Permissions are configurable and centralized. Screens do not each invent their own access rules.

**Proposed permission catalog.** The names below are the starting catalog. They can be renamed before implementation. They should not be hardcoded independently in each screen. The database stores grants.

Club permissions:

- `club.settings.manage`
- `club.branding.manage`
- `club.locations.manage`
- `club.subscription.view`
- `tables.manage`
- `tables.session.operate`
- `billing.view`
- `billing.adjust`
- `pricing.manage`
- `players.view`
- `players.manage`
- `matches.create`
- `matches.score`
- `matches.void`
- `matches.verify`
- `tournaments.manage`
- `rankings.view`
- `staff.manage`
- `analytics.view`

Platform permissions:

- `platform.organizations.manage`
- `platform.users.manage`
- `platform.plans.manage`
- `platform.features.manage`
- `platform.analytics.view`
- `platform.support.manage`

**Proposed defaults, pending approval.**

- Owner: every club permission. Ownership transfer is a dedicated audited action.
- Manager: every club permission except subscription changes and ownership transfer.
- Staff: no permissions until granted. The owner can apply a named preset such as "front desk" or "referee" rather than clicking every key.
- Player: no club operational permissions unless that same person also has a staff membership.

**Unresolved.**

- Whether a manager's scope can be limited to one location inside a multi-site organization.
- Who may verify or correct a finished result.
- Whether platform administrators can open a club's operational data for support, and what audit entry that produces.

## 5. Clubs, locations, and membership

**Confirmed.**

- PotIQ is multi-tenant software. Clubs cannot read each other's private data.
- Each club has its own name, logo, branding, location, tables, pricing, employees, permissions, players, tournaments, rankings, matches, settings, and operational data.
- One club organization may have multiple locations.
- A player uses one account across clubs.

**Proposed.** The data model distinguishes the business from the site:

- An **organization** is the tenant and the subscription holder.
- A **location** is a physical club.
- A single-site club is an organization with one location.
- The interface may still say "club".

This proposal needs approval because the product language uses "club" for both ideas. See [DATABASE_SCHEMA.md](DATABASE_SCHEMA.md).

**Confirmed membership behaviour.**

- A player can request to join a club.
- A player can switch the club they are currently viewing.

**Unresolved.**

- Whether join requests require staff approval or become active immediately.
- Whether membership can be suspended, banned, or expired.
- Whether a player has one preferred club.
- Whether walk-in customers are stored after the session ends.

## 6. Tables and billing

**Confirmed.** Table management is a core commercial feature. A club can add, edit, and remove tables; assign names and numbers; choose disciplines; set and change hourly rates; track availability; mark tables occupied or unavailable; start and end sessions; pause where appropriate; view previous sessions; and calculate charges.

An example club has 8 snooker tables, 4 American pool tables, and 2 further 9-ball tables. Each table has its own discipline, configuration, and pricing. Prices are not hardcoded. Multiple currencies are supported. Bills are accurate and auditable.

**Proposed.**

- A table may allow more than one discipline when the club configures that capability. A snooker table is not assumed to host pool.
- The rate used for a session is copied onto the session when it starts. A later price change does not alter that bill.
- Money is stored in minor units.
- Pausing, if enabled, records intervals rather than overwriting the start time.

**Unresolved.** See the blocking commercial questions in [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md): billing increment, grace period, minimum charge, pause policy, tax, and whether the session currency comes from the location or the organization.

## 7. Matches and live play

**Confirmed.** Authorized users create a match with players, discipline, game mode, club, table, settings, and, where the mode uses them, a match duration and a shot clock.

Live play supports score updates, frame or rack management, timers, shot clocks, turns, events, completion, result verification, and history. Supabase Realtime distributes updates. Several authorized devices may follow one match. The design accounts for dropped networks, reconnection, duplicate events, persistent state, and recovery. The server keeps the authoritative match.

**Confirmed QR behaviour.**

- Each active match can have a unique QR code.
- Scanning opens the live match.
- Spectators are read-only by default.
- A token can be revoked.
- Where the product permits it, a scan can also be used to join as a participant.
- Private player and club information is not placed on the public link.

**Unresolved.**

- Which roles may create a match and which may enter scores: staff only, players at the table, or both.
- The join-by-QR approval rule.
- How long a spectator token remains valid after the match ends.
- Whether a finished match stays on a public link.

## 8. Player identity, statistics, and achievements

**Confirmed.** Every player has one profile: display name, image, account details, preferred club, associated clubs, match history, tournament history, achievements, rankings, and a verified state where the product uses verification.

Statistics stay inside their discipline. Snooker results do not feed 8-ball statistics. Mode-specific statistics are kept where the mode is not comparable with the discipline's standard match.

**Unresolved.**

- The statistic list for each discipline (wins, frames, breaks, centuries, run-outs, and so on).
- What "verified" means, who can grant it, and whether it is a paid feature.
- The achievement catalog.
- Whether rankings are global, per club, or both, and which formula is used.

## 9. Tournaments and rankings

**Confirmed.** The platform supports individual tournaments, team tournaments where the format applies, club competitions, registration, draws, scheduling, results, leaderboards, player rankings, and club rankings. Formats are configurable. Rankings are separated by discipline and game mode. Tournament rules are configurable.

**Unresolved, and therefore not part of the first tournament build until answered.**

- The first tournament format to support. Single elimination is a common starting point and is not adopted here as a silent decision.
- Seeding, byes, handicaps, and walkovers.
- Whether a tournament match uses the same scoring engines as a club match. The architecture assumes it does.
- Team size and whether team tournaments exist for every discipline.
- Whether a ranking period is a season, a rolling window, or all time.

## 10. Branding

**Confirmed.** Each club configures its name, logo, primary colour, secondary colour, profile image, public information, and contact details. PotIQ's own interface stays consistent. Club colour is applied where it helps recognition and is kept within accessible contrast.

## 11. Commercial model

**Confirmed.** PotIQ's first commercial product is a subscription for players. A player can register with no club and no invitation. Club subscriptions remain a later product and use separate records.

Registration methods:

- Google sign-in.
- Apple sign-in.
- Email and password.

Subscription behaviour:

- Each new eligible player receives one free trial. The proposed length is 14 days. The length is stored on the plan, not in the app.
- The server starts the trial. The client cannot choose the end date.
- The player can see status and the renewal date.
- Prices are regional and configurable. The initial proposals are PKR 2,000 per month for Pakistan and AED 30 per month for the UAE. They are not approved list prices and are not hardcoded.
- Billing is recurring and monthly once a payment channel is connected.
- The player can cancel. Access continues until the paid or trial period ends, then the subscription expires.
- Expiry does not delete the profile, match history, or statistics.
- A founder can invite players, attach a promotion or an extended trial to that invitation, and see who registered with it.
- An operator can grant promotional access or extend a trial without a store purchase.
- The same entitlement can be paid through the Apple App Store, Google Play, or a web checkout. The web provider is not chosen.

**Not implemented yet.** No payment SDK, no charge, and no price constant is added while the core player app is still being built. Email and password registration already exists. Google and Apple sign-in are required before subscriptions launch and are not part of this documentation change.

**Proposed enforcement.** A server function reports whether the player currently has access. Paid features call that function. Profile reads and match-history reads do not. Status shown in the app comes from that function, including the currency and amount for the player's price row.

**Unresolved.**

- Which features lock when the trial or subscription ends.
- How "eligible" is defined beyond "this account has not already had a player trial or paid player subscription." A second account by the same person is not yet prevented.
- Whether the proposed prices include tax.
- Which country selects the price: the store's storefront, a country on the profile, or another rule.
- The web payment provider.
- Whether a failed renewal has a grace period before access ends.
- Whether cancellation on iOS and Android must be completed in the store's subscription settings. The server must not mark a store subscription canceled until the store says so.

## 12. Notifications and achievements

**Confirmed as capabilities.** Players receive notifications and can track achievements. The event catalog, copy, and channels are not specified and stay out of the first implementation until defined.

## 13. Out of scope until specified

The following are not requirements of this baseline:

- Implementing payment capture before the core player app works. The subscription design itself is in scope.
- A second scoring implementation hidden inside the user interface.
- Combining disciplines into one rating.
- Betting, wagering, or cash-game settlement between players.
- Video streaming of tables.
- Coaching content.
- Automatic computer vision of balls on the table.
- Invented rules for Century Mode, Points Mode, doubles rotation, or the shootout clock change.

## 14. Non-functional requirements

**Confirmed intent, with proposed targets for review.**

| Quality | Requirement |
| --- | --- |
| Correctness | Billing and scoring are testable and reconstructable from stored events. |
| Security | Tenant isolation and permissions hold even if a client is modified. |
| Integrity | One accepted sequence of match events. Retried requests do not double-apply. |
| Availability | A reconnecting device resumes from the server state. |
| Performance | Score updates feel immediate on a club network. A numeric latency budget is not set yet. |
| Accessibility | Text and club colours meet WCAG AA contrast for the information they carry. |
| Audit | Price changes, bill adjustments, permission changes, and result corrections are traceable. |
| Scale | The design assumes hundreds of clubs and thousands of users. It does not assume a single shared table of scores without tenant keys. |
| Privacy | Public pages expose only fields marked public. |
| Maintainability | A developer can change one module, one engine, or one club setting without rewriting the platform. |

## 15. Acceptance for the architecture phase

This phase is complete when a new developer can answer these questions from the repository alone:

- What are the four experiences, and which project will hold each?
- How can one person be an owner and a player?
- How is club data isolated?
- Where will each of the eight game formats live, and which rules are still open?
- What is the proposed database?
- What will be built first, and what is blocked on a decision?

Implementation of screens, engines, and tables is a later phase.
