# PotIQ Database Schema

Status: proposed schema, 2026-12-02. These tables are not created. No migration file is included. Apply this design only after the blocking decisions in [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) are approved.

Database: PostgreSQL via Supabase.

Conventions:

- Primary keys are `uuid`, default `gen_random_uuid()`.
- Timestamps are `timestamptz`, stored in UTC, named `created_at` and `updated_at` where the row is mutable.
- Money is `integer` minor units plus `char(3)` currency. No `float` or `numeric` money unless a later accounting requirement says otherwise. Integer minor units are the proposal.
- Tenant-owned rows include `organization_id`.
- Site-owned rows also include `location_id`.
- Enumerations that product administrators extend, such as game modes, are tables. Enumerations that are true lifecycle states may be PostgreSQL enums.
- Foreign keys are declared. `on delete restrict` is the default for history. `on delete cascade` is reserved for rows that have no meaning without the parent and are not financial or competitive history, such as a branding row owned entirely by one organization.
- Row Level Security is enabled on every table in the Data API. Policies below are the intended behaviour, written so a later migration can implement them. They are not applied SQL.

## 1. Tenancy and identity

### `profiles`

One row per `auth.users` record.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. Equals `auth.users.id`. |
| `display_name` | text | Required. |
| `avatar_path` | text | Nullable storage path. |
| `phone` | text | Nullable. Private. |
| `locale` | text | Nullable. Default unresolved. |
| `created_at` | timestamptz | |
| `updated_at` | timestamptz | |

### `player_profiles`

The player persona of an account. Absent until the person chooses to play.

| Column | Type | Notes |
| --- | --- | --- |
| `user_id` | uuid | Primary key. References `profiles.id`. |
| `preferred_location_id` | uuid | Nullable. References `locations.id`. |
| `public_profile` | boolean | Default false until the product sets a default. |
| `verified_at` | timestamptz | Nullable. Meaning of verified is unresolved. |
| `biography` | text | Nullable. Public only when `public_profile` is true. |

### `platform_roles`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `user_id` | uuid | References `profiles.id`. |
| `role` | text | Check constraint: `administrator` for now. |
| `created_at` | timestamptz | |
| Unique | | `(user_id, role)`. |

### `organizations`

The tenant and the subscription holder. The product may call this a club.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `name` | text | Required. |
| `slug` | text | Unique. Used in public URLs. |
| `status` | text | `draft`, `active`, `suspended`, `closed`. |
| `created_by` | uuid | References `profiles.id`. |
| `created_at` | timestamptz | |
| `updated_at` | timestamptz | |

Closing an organization does not delete its matches, sessions, or bills.

### `locations`

A physical site.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. References `organizations.id`. |
| `name` | text | Required. |
| `slug` | text | Unique within the organization. |
| `address` | text | Nullable until the club publishes it. |
| `locality` | text | Nullable. |
| `region` | text | Nullable. |
| `country_code` | char(2) | Nullable. |
| `latitude` | numeric(9,6) | Nullable. Discovery only. |
| `longitude` | numeric(9,6) | Nullable. |
| `timezone` | text | IANA name. Required before sessions are billed in local reports. |
| `currency_code` | char(3) | Proposed default currency for new rates at this site. |
| `phone` | text | Nullable public contact. |
| `status` | text | `active`, `inactive`. |
| Unique | | `(organization_id, slug)`. |

Whether currency belongs on the location or only on each rate is a commercial decision. The column is a default, and each rate still stores its own code.

### `organization_branding`

| Column | Type | Notes |
| --- | --- | --- |
| `organization_id` | uuid | Primary key. References `organizations.id`. |
| `logo_path` | text | Nullable. |
| `cover_path` | text | Nullable. |
| `primary_colour` | char(7) | Nullable. Check `#` plus six hex digits. |
| `secondary_colour` | char(7) | Nullable. Same check. |
| `public_description` | text | Nullable. |

### `organization_memberships`

Staff and owners. This is not the player-join table.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `user_id` | uuid | Not null. References `profiles.id`. |
| `role` | text | `owner`, `manager`, `staff`. |
| `location_id` | uuid | Nullable. **Proposed.** Null means all locations. Non-null limits the membership to one site. Remove if location scope is rejected. |
| `status` | text | `invited`, `active`, `suspended`. |
| `created_at` | timestamptz | |
| Unique | | One active owner constraint is enforced with a partial unique index on `(organization_id)` where `role = 'owner'` and `status = 'active'`. |
| Unique | | `(organization_id, user_id, role, location_id)`. |

### `player_memberships`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `user_id` | uuid | Not null. |
| `status` | text | `pending`, `active`, `rejected`, `suspended`. Approval flow is unresolved. `pending` exists so approval can be required without a migration. |
| `created_at` | timestamptz | |
| Unique | | `(organization_id, user_id)`. |

A person can be both an owner in `organization_memberships` and an active player in `player_memberships`.

## 2. Permissions

### `permissions`

| Column | Type | Notes |
| --- | --- | --- |
| `key` | text | Primary key. Example: `matches.score`. |
| `description` | text | |
| `scope` | text | `organization` or `platform`. |

### `role_permission_defaults`

| Column | Type | Notes |
| --- | --- | --- |
| `role` | text | `owner`, `manager`, `staff`, or a platform role. |
| `permission_key` | text | References `permissions.key`. |
| Primary key | | `(role, permission_key)`. |

### `membership_permission_grants`

| Column | Type | Notes |
| --- | --- | --- |
| `membership_id` | uuid | References `organization_memberships.id`. |
| `permission_key` | text | |
| `granted_by` | uuid | |
| `created_at` | timestamptz | |
| Primary key | | `(membership_id, permission_key)`. |

### `membership_permission_denies`

Same columns as grants. A deny removes a role default for that person. **Proposed rule:** denies do not apply to the owner role. Enforce this in `has_permission`, not only in the interface.

### Function `has_permission(organization_id uuid, permission_key text)`

Returns true when the current `auth.uid()` has an active membership in the organization and the effective grant set contains the key. Platform permissions use `has_platform_permission(permission_key text)` against `platform_roles` and the platform rows in `role_permission_defaults`.

Policies call these functions. Screens do not reimplement them.

## 3. Tables, rates, and sessions

### `club_tables`

Named `club_tables` because `tables` is a noisy name in SQL tooling. The product calls them tables.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `location_id` | uuid | Not null. References `locations.id`. |
| `name` | text | Required. |
| `table_number` | text | Required. Text so "A1" is allowed. |
| `status` | text | `available`, `occupied`, `unavailable`. |
| `created_at` | timestamptz | |
| Unique | | `(location_id, table_number)`. |

Occupied is also derivable from an open session. The stored status is the operational override, including "unavailable" when no session exists. A check in the session function keeps the two aligned.

### `table_disciplines`

Which games a physical table may host.

| Column | Type | Notes |
| --- | --- | --- |
| `table_id` | uuid | References `club_tables.id`. |
| `discipline_code` | text | `snooker`, `eight_ball`, `nine_ball`. |
| Primary key | | `(table_id, discipline_code)`. |

### `rate_cards`

A named price list for a location.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `location_id` | uuid | Not null. |
| `name` | text | |
| `currency_code` | char(3) | |
| `unit_amount_minor` | integer | Charge per hour in minor units. Check `>= 0`. |
| `billing_increment_seconds` | integer | Nullable until rounding is decided. |
| `minimum_charge_minor` | integer | Nullable. |
| `grace_seconds` | integer | Nullable. |
| `pause_is_billed` | boolean | Nullable until pause policy is decided. |
| `effective_from` | timestamptz | Not null. |
| `effective_to` | timestamptz | Nullable. |
| `created_by` | uuid | |

Changing a price inserts a new rate card or closes `effective_to` and inserts a successor. It does not update `unit_amount_minor` on a card that a session already snapshotted. The session copies the numbers, so the historical card can still be closed.

### `table_rate_assignments`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `table_id` | uuid | Not null. |
| `rate_card_id` | uuid | Not null. |
| `effective_from` | timestamptz | |
| `effective_to` | timestamptz | Nullable. |

### `table_sessions`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `location_id` | uuid | Not null. |
| `table_id` | uuid | Not null. |
| `status` | text | `open`, `paused`, `ended`, `void`. |
| `started_at` | timestamptz | |
| `ended_at` | timestamptz | Nullable. |
| `currency_code` | char(3) | Snapshot. |
| `unit_amount_minor` | integer | Snapshot. |
| `billing_increment_seconds` | integer | Snapshot. Nullable while policy is open. |
| `minimum_charge_minor` | integer | Snapshot. |
| `grace_seconds` | integer | Snapshot. |
| `pause_is_billed` | boolean | Snapshot. |
| `rate_card_id` | uuid | Nullable reference for audit. The snapshot columns remain the calculation source. |
| `computed_amount_minor` | integer | Nullable until the session ends. |
| `final_amount_minor` | integer | Computed amount plus adjustments. |
| `opened_by` | uuid | |
| `closed_by` | uuid | Nullable. |

### `table_session_intervals`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `session_id` | uuid | Not null. |
| `kind` | text | `running` or `paused`. |
| `started_at` | timestamptz | |
| `ended_at` | timestamptz | Nullable while current. |

### `billing_adjustments`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `session_id` | uuid | Not null. |
| `amount_minor` | integer | Signed. |
| `reason` | text | Required. |
| `created_by` | uuid | |
| `created_at` | timestamptz | |

Walk-in customer identity is **unresolved**. A later `session_customers` table can attach a name or a `user_id` without changing the charge columns.

## 4. Game catalog and matches

### `disciplines`

Seed rows: `snooker`, `eight_ball`, `nine_ball`.

| Column | Type | Notes |
| --- | --- | --- |
| `code` | text | Primary key. |
| `name` | text | |

### `game_modes`

| Column | Type | Notes |
| --- | --- | --- |
| `code` | text | Primary key. |
| `discipline_code` | text | References `disciplines.code`. |
| `name` | text | |
| `engine_key` | text | Module name. Unique. |
| `status` | text | `disabled` until that engine's rules are approved, then `available`. |

Seed codes, all inserted as `disabled` until implementation of that engine is approved:

| Code | Discipline | Engine |
| --- | --- | --- |
| `snooker_standard` | snooker | `snooker_standard` |
| `snooker_doubles` | snooker | `snooker_doubles` |
| `snooker_century` | snooker | `snooker_century` |
| `snooker_points` | snooker | `snooker_points` |
| `snooker_shootout` | snooker | `snooker_shootout` |
| `snooker_shootout_v2` | snooker | `snooker_shootout_v2` |
| `eight_ball` | eight_ball | `pool_eight_ball` |
| `nine_ball` | nine_ball | `pool_nine_ball` |

### `organization_game_modes`

Which available modes a club has switched on.

| Column | Type | Notes |
| --- | --- | --- |
| `organization_id` | uuid | |
| `game_mode_code` | text | |
| `enabled` | boolean | |
| Primary key | | `(organization_id, game_mode_code)`. |

### `matches`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `location_id` | uuid | Not null for club matches. |
| `table_id` | uuid | Nullable only if informal matches are later approved. |
| `table_session_id` | uuid | Nullable. |
| `tournament_id` | uuid | Nullable. |
| `game_mode_code` | text | Not null. |
| `status` | text | `draft`, `live`, `completed`, `void`, `disputed`. |
| `rules_snapshot` | jsonb | Required before leaving `draft`. Validated by the mode's schema. |
| `state` | jsonb | Authoritative engine state. |
| `state_version` | bigint | Starts at 0. Incremented on every accepted action. |
| `public_view` | jsonb | Redacted projection for spectators. Recomputed with `state`. |
| `started_at` | timestamptz | Nullable. |
| `ended_at` | timestamptz | Nullable. |
| `created_by` | uuid | |
| `created_at` | timestamptz | |

`rules_snapshot` and `state` are JSON because each engine's shape differs. They are not an excuse for unvalidated blobs. The Edge Function rejects a snapshot that fails the mode schema.

### `match_participants`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `match_id` | uuid | Not null. |
| `slot` | smallint | Stable engine slot. |
| `team_slot` | smallint | Nullable. Required for doubles when doubles exists. |
| `user_id` | uuid | Nullable until guest players are decided. |
| `display_name` | text | Snapshot at match start so a later rename does not rewrite history. |
| Unique | | `(match_id, slot)`. |

### `match_events`

Append-only.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `match_id` | uuid | Not null. |
| `organization_id` | uuid | Not null. Denormalized for policy and audit. |
| `client_event_id` | uuid | Not null. |
| `state_version` | bigint | Version after this event. |
| `action` | jsonb | The accepted action. |
| `actor_id` | uuid | Nullable for a clock expiry attributed to the system. |
| `created_at` | timestamptz | Server time. |
| Unique | | `(match_id, client_event_id)`. |

### `match_results`

Written once when the match completes. Statistics read this table. A correction inserts a `match_result_corrections` row and updates the current projection in a transaction. The original result remains reconstructable from events.

| Column | Type | Notes |
| --- | --- | --- |
| `match_id` | uuid | Primary key. |
| `organization_id` | uuid | |
| `game_mode_code` | text | |
| `winner_slot` | smallint | Nullable for a void. |
| `summary` | jsonb | Mode-specific totals: frames, racks, highest break, balls. Schema per mode. |
| `completed_at` | timestamptz | |

### `match_result_corrections`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `match_id` | uuid | |
| `previous_summary` | jsonb | |
| `next_summary` | jsonb | |
| `reason` | text | |
| `created_by` | uuid | |
| `created_at` | timestamptz | |

### `match_access_tokens`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `match_id` | uuid | Not null. |
| `organization_id` | uuid | Not null. |
| `token_hash` | text | Not null. Unique. Raw token is not stored under the proposed design. |
| `scope` | text | `spectator`. A participant scope is not added until QR join is specified. |
| `expires_at` | timestamptz | Nullable until lifetime is decided. |
| `revoked_at` | timestamptz | Nullable. |
| `created_by` | uuid | |

## 5. Tournaments and rankings

Tournament format details are unresolved. The tables below hold a competition without assuming a bracket type.

### `tournaments`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `location_id` | uuid | Nullable if a later multi-site tournament is allowed. |
| `name` | text | |
| `discipline_code` | text | |
| `game_mode_code` | text | |
| `format_key` | text | Unset until formats are chosen. Example values are not seeded as behaviour. |
| `status` | text | `draft`, `registration`, `in_progress`, `completed`, `canceled`. |
| `rules_snapshot` | jsonb | Tournament rules, separate from a match's scoring snapshot. |
| `starts_at` | timestamptz | Nullable. |
| `ends_at` | timestamptz | Nullable. |

### `tournament_entries`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `tournament_id` | uuid | |
| `user_id` | uuid | Nullable if teams are the entrant. |
| `team_id` | uuid | Nullable. References `tournament_teams.id`. |
| `status` | text | `entered`, `withdrawn`, `disqualified`. |
| Unique | | One of `user_id` or `team_id` is required. A check constraint enforces that. |

### `tournament_teams`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `tournament_id` | uuid | |
| `name` | text | |

### `tournament_team_members`

| Column | Type | Notes |
| --- | --- | --- |
| `team_id` | uuid | |
| `user_id` | uuid | |
| Primary key | | `(team_id, user_id)`. |

### `ranking_lists`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Nullable. Null is reserved for a platform-wide list if global rankings are approved. Policies must not treat null as "every club". |
| `discipline_code` | text | |
| `game_mode_code` | text | |
| `season_key` | text | Meaning unresolved. |
| `formula_key` | text | Unresolved. Stored so a later formula is explicit. |
| Unique | | `(organization_id, discipline_code, game_mode_code, season_key)`. |

### `ranking_entries`

| Column | Type | Notes |
| --- | --- | --- |
| `list_id` | uuid | |
| `user_id` | uuid | |
| `position` | integer | |
| `points` | integer | Nullable until the formula defines points. |
| `computed_at` | timestamptz | |
| Primary key | | `(list_id, user_id)`. |

Rankings are rebuildable. They are not the source of truth.

## 6. Statistics, achievements, notifications

### `player_statistics`

Projection table. One row per player, mode, and scope.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `user_id` | uuid | |
| `organization_id` | uuid | Nullable for a future global scope. Same caution as ranking lists. |
| `game_mode_code` | text | Required. Discipline is implied by the mode and also stored for simpler policies. |
| `discipline_code` | text | Required. |
| `metrics` | jsonb | Keys differ by mode. Documented beside that engine. |
| `source_result_count` | integer | Used to detect a stale projection. |
| Unique | | `(user_id, organization_id, game_mode_code)`. |

No row stores a blended snooker-plus-pool metric.

### `achievement_definitions`

| Column | Type | Notes |
| --- | --- | --- |
| `code` | text | Primary key. |
| `discipline_code` | text | Nullable only for an account-level achievement. |
| `name` | text | |
| `rule` | jsonb | Empty until the catalog exists. |

### `player_achievements`

| Column | Type | Notes |
| --- | --- | --- |
| `user_id` | uuid | |
| `achievement_code` | text | |
| `awarded_at` | timestamptz | |
| `match_id` | uuid | Nullable. |
| Primary key | | `(user_id, achievement_code)`. |

### `notifications`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `user_id` | uuid | Recipient. |
| `organization_id` | uuid | Nullable. |
| `kind` | text | Catalog unresolved. |
| `payload` | jsonb | No secrets and no raw QR tokens. |
| `read_at` | timestamptz | Nullable. |
| `created_at` | timestamptz | |

### `notification_preferences`

| Column | Type | Notes |
| --- | --- | --- |
| `user_id` | uuid | |
| `kind` | text | |
| `channel` | text | `in_app` first. Push and email are unresolved. |
| `enabled` | boolean | |
| Primary key | | `(user_id, kind, channel)`. |

## 7. Subscriptions

Player subscriptions and later club subscriptions share a plan catalog and use different agreement tables. Prices are rows. Proposed amounts are not inserted. No payment provider is connected in the current app.

### `subscription_plans`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `code` | text | Unique. |
| `name` | text | |
| `audience` | text | `player` or `club`. |
| `billing_interval` | text | `month` for the player plan. |
| `trial_days` | integer | Player plans. Proposed value 14. Not a client constant. |
| `status` | text | `draft`, `active`, `retired`. |
| `created_at` | timestamptz | |

### `subscription_prices`

One sellable amount for a plan in a market. Changing a price inserts a successor and sets `effective_to` on the old row.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `plan_id` | uuid | Not null. |
| `country_code` | char(2) | ISO country. Proposed markets: `PK`, `AE`. |
| `currency_code` | char(3) | `PKR` or `AED` for the proposals. |
| `amount_minor` | integer | PKR 2,000 is 200000 minor units. AED 30 is 3000 minor units. |
| `apple_product_id` | text | Nullable until App Store products exist. |
| `google_product_id` | text | Nullable until Play products exist. |
| `web_price_id` | text | Nullable until a web provider is chosen. |
| `effective_from` | timestamptz | |
| `effective_to` | timestamptz | Nullable. |
| Unique | | One open price per `(plan_id, country_code)`. |

### `player_subscriptions`

The billing agreement. Players cannot insert or update this table.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `user_id` | uuid | Not null. References `profiles.id`. |
| `plan_id` | uuid | Not null. |
| `price_id` | uuid | Nullable during a trial that has not selected a paid price. |
| `channel` | text | `app_store`, `play_store`, `web`, `manual`. |
| `status` | text | `trialing`, `active`, `past_due`, `canceled`, `expired`. |
| `trial_ends_at` | timestamptz | Nullable. |
| `current_period_start` | timestamptz | Nullable. |
| `current_period_end` | timestamptz | Renewal date shown to the player while active. |
| `cancel_at_period_end` | boolean | Default false. |
| `canceled_at` | timestamptz | Nullable. |
| `provider_customer_id` | text | Nullable. Not a card number. |
| `provider_subscription_id` | text | Nullable. Unique when present. |
| `created_at` | timestamptz | |

A partial unique index allows one non-expired row per user. History rows stay.

### `player_access_grants`

Trial, promotion, and manual extension. These do not delete or rewrite `player_subscriptions`.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `user_id` | uuid | Not null. |
| `source` | text | `trial`, `promotion`, `manual`, `subscription`. |
| `source_id` | uuid | Invitation, grant, or subscription id. |
| `starts_at` | timestamptz | |
| `ends_at` | timestamptz | |
| `reason` | text | Required for `manual`. |
| `created_by` | uuid | Nullable for the automatic trial. |
| `created_at` | timestamptz | |

`player_has_access(user_id)` is true when the current time falls inside a grant, or a subscription for that user is `trialing` or `active` and the current time is before `current_period_end`. `past_due` does not grant access until a grace rule exists.

### `payment_events`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `channel` | text | |
| `provider_event_id` | text | Unique per channel. |
| `player_subscription_id` | uuid | Nullable until matched. |
| `payload` | jsonb | Verified event. No card data. |
| `received_at` | timestamptz | |

### `player_invitations`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `code` | text | Unique. Stored hashed if the code should not be readable later. The raw code is shown once to the founder. |
| `created_by` | uuid | Founder or operator. |
| `label` | text | |
| `max_uses` | integer | Nullable means no cap. |
| `use_count` | integer | Default 0. |
| `expires_at` | timestamptz | Nullable. |
| `grant_source` | text | `none`, `trial`, or `promotion`. |
| `grant_days` | integer | Nullable. Used when the invitation adds days beyond the plan trial. |
| `revoked_at` | timestamptz | Nullable. |
| `created_at` | timestamptz | |

### `player_invitation_redemptions`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `invitation_id` | uuid | Not null. |
| `user_id` | uuid | Not null. Unique. A player redeems one invitation. |
| `redeemed_at` | timestamptz | |

`redeem_invitation(code)` runs only for the signed-in user, rejects revoked and exhausted codes, and is the only insert path for redemptions.

### `subscription_plan_features`

| Column | Type | Notes |
| --- | --- | --- |
| `plan_id` | uuid | |
| `feature_key` | text | |
| `enabled` | boolean | |
| Primary key | | `(plan_id, feature_key)`. |

### `subscription_plan_limits`

| Column | Type | Notes |
| --- | --- | --- |
| `plan_id` | uuid | |
| `limit_key` | text | Examples later: `locations`, `tables`, `staff`. |
| `max_value` | integer | Nullable means unlimited if the product confirms that meaning. |
| Primary key | | `(plan_id, limit_key)`. |

### `organization_subscriptions`

Later club billing. A row here does not make `player_has_access` true.

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Not null. |
| `plan_id` | uuid | Not null. Audience must be `club`. |
| `status` | text | `trialing`, `active`, `past_due`, `canceled`. Proposed. |
| `current_period_start` | timestamptz | Nullable until commercial terms exist. |
| `current_period_end` | timestamptz | Nullable. |
| `created_at` | timestamptz | |

### `feature_overrides`

Platform-level exceptions for one organization.

| Column | Type | Notes |
| --- | --- | --- |
| `organization_id` | uuid | |
| `feature_key` | text | |
| `enabled` | boolean | |
| `reason` | text | |
| `created_by` | uuid | |
| Primary key | | `(organization_id, feature_key)`. |

## 8. Audit

### `audit_logs`

| Column | Type | Notes |
| --- | --- | --- |
| `id` | uuid | Primary key. |
| `organization_id` | uuid | Nullable for platform actions. |
| `actor_id` | uuid | Nullable for system jobs. |
| `action` | text | |
| `entity_type` | text | |
| `entity_id` | uuid | |
| `before` | jsonb | Nullable. |
| `after` | jsonb | Nullable. |
| `created_at` | timestamptz | |

Application roles receive insert and select policies. Update and delete policies are absent.

## 9. Relationships

```text
auth.users
  └── profiles
        ├── player_profiles
        ├── platform_roles
        ├── player_subscriptions / player_access_grants / invitation redemptions
        ├── organization_memberships ── organizations ── organization_subscriptions
        │                                      │
        │                                      ├── locations ── club_tables ── table_sessions
        │                                      ├── organization_branding
        │                                      ├── player_memberships
        │                                      └── matches ── match_participants
        │                                                  ├── match_events
        │                                                  ├── match_results
        │                                                  └── match_access_tokens
        └── player_statistics / ranking_entries / notifications
```

A match references a location, optionally a table, optionally a session, and optionally a tournament. Deleting a table is rejected while sessions or matches reference it. The product action is to mark the table unavailable.

## 10. Indexes

- `organization_memberships (user_id, status)`
- `player_memberships (user_id, status)`
- `locations (organization_id)`
- `club_tables (location_id, status)`
- `table_sessions (table_id, status)`
- `table_sessions (organization_id, started_at desc)`
- `matches (location_id, status)`
- `matches (organization_id, created_at desc)`
- `match_events (match_id, state_version)`
- `match_participants (user_id)`
- `match_access_tokens (token_hash)`
- `notifications (user_id, read_at, created_at desc)`
- `player_statistics (user_id, discipline_code)`
- `audit_logs (organization_id, created_at desc)`
- Location discovery index on `(latitude, longitude)` when discovery is implemented. A GiST index is appropriate then. It is not required for the first migration if coordinates are unused.

## 11. Row Level Security intent

Enable RLS on every table above. Add policies in the same migration that creates the table. A table without a policy is inaccessible, which is the safe failure.

| Table group | Select | Insert / update / delete |
| --- | --- | --- |
| `profiles` | The owner reads and updates their row. Public player fields come from a function, not from opening `profiles`. | Users insert their own profile at registration via a trigger. |
| `player_profiles` | Owner reads and updates. Other users receive a public function result when `public_profile` is true. | Owner. |
| `platform_roles` | Platform administrators. | Platform administrators. A user cannot insert their own platform role. |
| `organizations`, branding, locations | Active members of that organization. Public discovery uses `list_public_clubs()`. | Members who pass `has_permission` for the relevant key. |
| Membership and permission tables | Members with `staff.manage`, plus a person reading their own membership. | `staff.manage`, and the ownership-transfer function for owner changes. |
| Tables, rates, sessions, adjustments | Organization members with the view permission. | Operate or manage permissions. Adjustments require `billing.adjust` and always insert an audit row. |
| Matches, participants, events, results | Organization members with match view, participants reading their own match, and nobody else. | `matches.create`, `matches.score`, `matches.void`, `matches.verify` depending on the statement. Scoring goes through `apply_match_action`, which checks permission and version. Direct updates to `state` by table clients are revoked. |
| Tokens | Staff with match permission. | Create and revoke through functions. Anonymous users have no select on this table. |
| Tournaments and rankings | Members, plus a public function for rows the club marked public. Public-ness of tournaments is unresolved, so the public function returns nothing until a `visibility` column is approved. | `tournaments.manage`. |
| Statistics | The player, club members with `rankings.view` for club-scoped rows, and a public function for public profiles. | Inserts and updates only by the rebuild function, executed with a role that is not the end user. |
| Notifications | The recipient. | Server functions. |
| Plans and prices | Platform administrators. Players read their own status through `get_my_subscription`, not by selecting price or provider columns directly. | `platform.plans.manage`. Players have no insert or update. |
| Player subscriptions, grants, payment events, invitations | The player reads only their status function and their redemptions. | Service role and operator functions. Webhooks insert payment events. |
| Audit | Organization members with an owner or manager role for their organization. Platform administrators for platform rows. | Insert by functions. No update or delete. |

Anonymous role:

- No direct select, insert, update, or delete on the tables above.
- Execute granted only on specific functions: public club list, public profile, and `open_match_by_token`.

`open_match_by_token(raw_token text)`:

- Hashes the token.
- Rejects unknown, revoked, and expired hashes.
- Returns `matches.public_view` and the display fields needed for a scoreboard.
- Does not return `rules_snapshot` internals that include private notes, participant emails, session ids, or billing.

Force row-level security so the table owner does not bypass policies accidentally. The service role still bypasses RLS and remains server-only.

## 12. Registration trigger

On `auth.users` insert, a trigger creates `profiles` with a display name taken from signup metadata when present. It does not create a player profile, a club, or a platform role. Those are explicit later actions.

## 13. Storage policies

- `avatars/{user_id}/*` writable by that user.
- `club-media/{organization_id}/*` writable by `club.branding.manage`.
- Public read is granted per object only when the matching profile or club is public.

## 14. Migration practice

When implementation is approved:

1. Add SQL files under `backend/supabase/migrations/` in forward-only order.
2. Apply them to local Supabase first.
3. Add RLS tests for two organizations in the same migration change.
4. Do not edit a migration that has already been applied to a shared environment. Add a new migration.
5. Seed disciplines and game modes. Leave modes `disabled`.
6. Do not seed prices.

## 15. Schema items held back on purpose

These are real needs that do not yet have a decision. They are named so a future migration can add them. They are not silently created with guessed columns.

- Guest players without accounts.
- Walk-in customer directory.
- Tax lines on a bill.
- Payment provider customer and invoice ids.
- Chat or spectator reactions.
- Device registration tokens for push.
- Handicap tables.
- The internal JSON schemas of Century Mode and Points Mode.
