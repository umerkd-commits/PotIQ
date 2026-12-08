# PotIQ Product Requirements

## Current release corrections (owner-confirmed, 2026-12-08)

- American 8-Ball and 9-Ball Pool are intentionally excluded from the initial release. Keep existing code preserved but hidden from launch navigation.
- Quick Scoring is available to Free, active trial, active Premium, and expired Premium accounts. This exception applies only to Quick Scoring; all other existing Premium gates remain in force.
- The internal complimentary PotIQ Premium trial duration is 10 days. This supersedes earlier 14-day/21-day complimentary account trial proposals. Store-managed introductory trials remain a separate mechanism and are not changed by this decision.
- Points Mode gameplay has been accepted by the owner; do not repeat its comprehensive gameplay QA absent a regression caused by a later change.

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

- Offer weekly, monthly, and annual auto-renewing plans through native Apple App Store and Google Play subscription mechanisms.
- Registration is free and does not collect payment details. After registration, show a Free vs Premium comparison with Continue Free and Start Premium Free Trial options. The one-time PotIQ-managed, server-authoritative complimentary trial is 10 days, requires no payment method or store purchase, and never auto-charges. Do not configure Apple, Google Play, or RevenueCat introductory trials. Paid access begins only after the player explicitly completes a native store purchase. This 10-day rule supersedes older 14/21-day complimentary trial text in historical notes.
- The selected subscription converts to its paid renewal according to the store terms unless the player cancels using the applicable store process. PotIQ displays the actual localized price, period, trial eligibility/duration, expected first billing date, renewal terms, and cancellation instructions before purchase confirmation.
- The server verifies store transactions and owns entitlement state. The client cannot choose eligibility, trial dates, or paid periods. Handle renewal, cancellation, expiry, refund, revocation, restore, cross-device access, and store billing states.
- Approved target prices per market are documented in `PRE_LAUNCH_PROGRESS.md`; actual App Store/Google Play price points must be recorded separately after configuration. These targets are not hardcoded client prices. The app displays store-returned localized prices.

Owner-approved psychological price targets (not yet verified store prices):

| Market | Currency | Weekly | Monthly | Annual |
|---|---|---:|---:|---:|
| UAE | AED | 12.99 | 29.99 | 269.99 |
| Pakistan | PKR | 799 | 1,999 | 16,999 |
| United Kingdom | GBP | 2.99 | 6.99 | 59.99 |
| India | INR | 249 | 599 | 3,499 |
| China | CNY | 12 | 28 | 238 |
| Thailand | THB | 49 | 129 | 999 |
| Malaysia | MYR | 5.99 | 14.99 | 129.99 |
| Hong Kong | HKD | 23 | 58 | 488 |
| Saudi Arabia | SAR | 12.99 | 29.99 | 269.99 |
| Qatar | QAR | 12.99 | 29.99 | 269.99 |
| Oman | OMR | 1.29 | 2.99 | 26.99 |
| Singapore | SGD | 3.99 | 9.99 | 89.99 |

Select the nearest supported storefront price point within approximately 5% of a target. If Apple or Google has no suitable tier, leave that market pending; record configured store prices separately from these approved targets. EU distribution is excluded at launch; defer other storefronts with unresolved mandatory compliance requirements.

### Apple App Store Connect price write and read-back — 2026-12-08

The owner-approved price targets above have now been configured on the three existing Apple subscription products through the approved RevenueCat product-store plan. Apple API read-back confirmed these price points. At the time of the price write, RevenueCat reported incomplete metadata. English (U.S.) descriptions and reviewer notes were saved afterward, but the screenshots remain missing and current review readiness has not been re-read. No purchase, TestFlight distribution, or public sale was verified.

| Market | Apple currency | Weekly actual | Monthly actual | Annual actual | Note |
|---|---|---:|---:|---:|---|
| UAE | AED | 12.99 | 29.99 | 269.99 | Targets matched |
| Pakistan | PKR | 799 | 1,999 | 16,999 | Targets matched |
| United Kingdom | GBP | 2.99 | 6.99 | 59.99 | Targets matched |
| India | INR | 249 | 599 | 3,499 | Targets matched per latest owner decision |
| China | CNY | Not configured | 45 (existing) | Not configured | Deferred; existing monthly price was preserved |
| Thailand | THB | 49 | 129 | 999 | Targets matched |
| Malaysia | MYR | 5.99 | 14.99 | 129.90 | Annual nearest supported point; target is 129.99 |
| Hong Kong | HKD | 23 | 58 | 488 | Targets matched |
| Saudi Arabia | SAR | 12.99 | 29.99 | 269.99 | Targets matched |
| Qatar | QAR | 12.99 | 29.99 | 269.99 | Targets matched |
| Oman | USD | 3.39 | 7.79 | 70.00 | Apple uses USD; nearest supported points to OMR targets are within 1.1% using the Central Bank of Oman’s fixed USD 2.6008/OMR peg ([source](https://cbo.gov.om/Pages/FixedPeg.aspx)) |
| Singapore | SGD | 3.99 | 9.99 | 89.99 | Targets matched |

Existing Apple product IDs remain potiq_premium_weekly (6844275905), potiq_premium_monthly (6844226453), and potiq_premium_annual (6844275733) in the existing PotIQ Premium subscription group. No store products were created by the price plan. New weekly and annual availability is limited to the 11 configured markets above, with automatic availability in newly added territories disabled. Existing monthly prices/availability in other territories were left unchanged; this includes the pre-existing EU and China exposure, which must be restricted by an App Store Connect Account Holder before distribution. The current App Manager API role could not perform that restriction.

### Apple localization/review fields updated — 2026-12-08

Saved English (U.S.) display names and descriptions on all three existing products. The descriptions are within Apple's 45-character limit.

| Product | Display name | Description |
|---|---|---|
| Weekly | PotIQ Premium | Premium modes, multiplayer & insights. |
| Monthly | PotIQ Premium | Premium modes, multiplayer & insights. |
| Annual | PotIQ Premium | Premium modes, multiplayer & insights. |

Saved this navigation note on each product: “To view this subscription, create a PotIQ account (registration is free), open Profile > PotIQ Premium, and select a plan. Apple handles billing in the native purchase sheet. PotIQ displays the actual App Store-returned price and terms before purchase.” Genuine review screenshots remain missing. They must show the actual PotIQ paywall with the store-returned catalog in a supported approved storefront. The current local Premium screen is unsuitable because it shows an active non-renewing entitlement and only the monthly offer.

RevenueCat’s existing current offering now maps $rc_weekly, $rc_monthly, and $rc_annual to the existing Test Store and Apple products and the existing potiq_pro entitlement. All Apple and Test Store products have no native trial duration. The custom PotIQ paywall is in the app; RevenueCat’s “no attached paywall” verification notice is expected for that custom UI. Review screenshot fields remain empty on all three Apple products. No Apple sandbox purchase has validated the prices and offering together.

- Expiry does not delete the profile or historical match data. Retain the data and restore access to eligible features after verified resubscription.
- No registration-triggered, manual client-granted, promotional, or web-checkout entitlement is implied by this requirement.

**Implemented locally; real store verification remains pending.** The Flutter app uses RevenueCat's native StoreKit/Google Play Billing integration and the Supabase service verifies RevenueCat events before granting access. Store product IDs, offers, paid agreements, sandbox transactions, webhook secrets and hosted function deployment still require external configuration. No production purchase or entitlement is claimed by local testing.

**Enforcement.** A server-owned verified entitlement controls Premium access at both client and backend boundaries. The Free tier includes basic manual Standard Snooker and Doubles in both formats, Quick Scoring for compatible modes, basic history for Standard/Doubles, and essential account, subscription, privacy, and deletion controls. Century, Team Century, Shootout, Points, shared multiplayer/QR, advanced history/statistics/head-to-head, Elo/global rankings, Friends/discovery/community activity, and advanced insights require an active verified Premium trial or paid entitlement. 8-Ball and 9-Ball are hidden and excluded from the initial release. Expiry preserves all recorded data.

**Unresolved.**

- Google Play price points, regional availability, products and RevenueCat mappings are not configured or verified. For Apple, the approved target markets are configured, but the old monthly product’s broader territory availability (including EU and deferred China) must be restricted by the Account Holder before distribution; verify all store-returned values in sandbox.
- How to prevent a second account belonging to the same person from claiming the one-time PotIQ trial beyond account-level controls; do not require a native store trial or payment method.
- Whether target prices include tax. The store supplies the final localized price.
- Whether a failed renewal has a grace period before access ends; follow store billing-state requirements and do not invent a grace period.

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
- Invented rules beyond the supplied Century Mode and Points Mode decisions, or unconfirmed doubles rotation and shootout clock behavior.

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
