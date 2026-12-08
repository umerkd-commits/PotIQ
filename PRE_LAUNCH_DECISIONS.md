# PotIQ Pre-Launch Decisions

## Latest owner decisions (2026-12-08)

- **Initial release modes:** 8-Ball and 9-Ball Pool are deferred; preserve any implementation but keep them hidden.
- **Quick Scoring access:** available to Free, trial, Premium, and expired accounts. This does not unlock any other Premium feature.
- **Complimentary trial:** internal PotIQ trial remains 10 days. This supersedes earlier 14/21-day complimentary-trial decisions recorded below. The current server function/database constraint still needs alignment through a reviewed additive migration before hosted rollout.
- **Points Mode:** the founder has accepted its comprehensive gameplay behavior; rerun only if later changes create a plausible regression.
- **Rankings/Elo launch policy:** starting rating 1200; provisional K=32 for the first 10 eligible ranked matches per category; established K=24; public ranking eligibility after 5 verified eligible ranked multiplayer matches in that category. Quick Scoring and private practice are excluded. Categories remain separate; privacy controls apply. Only verified eligible ranked multiplayer results affect Elo. Ratings must remain unpublished until the hosted implementation and privacy path are verified.

This file records decisions that govern implementation. Owner-confirmed behavior and root `AGENTS.md` take precedence over older proposals.

## Confirmed

- The existing Git repository, Flutter app, Supabase backend and history remain the shared source of truth. Preserve separate game engines and local-first recovery.
- Launch scope is Standard Snooker, Doubles, Century, Team Century, Shootout and Points Mode. Pool modes and Practice are deferred.
- PotIQ uses the current near-black/deep-emerald mobile design. Navigation target is Home, Play, Statistics, Friends and Profile; Rankings belongs inside Statistics.
- Points Mode supports 2–12 players and its owner-confirmed circular frame settlement, historical per-frame rates, separate T account, boundary roster changes, foul/replay consequences and manual match end. See `AGENTS.md` and `SCORING_RULES.md` for the detailed canonical rules.
- Points Mode monetary calculations are exclusively for allocating actual club expenses at launch. No wagering, player-to-player winnings/payouts, payment processing, or money transfers are part of the mode. A departing player's balance is retained/closed as accounting for the match ledger and is not represented as a payment.
- Shootout is one unified mode, not separate V1/V2. It uses the existing Standard Snooker engine, a 15-second shot clock, timed presets/custom duration or Unlimited, no timeout points, three-second transition, immediate overall expiry, and manual completion.
- Shootout music/effects must be original or properly licensed. A real playback implementation is required; tests must not require speakers.
- Elo ratings are based only on verified eligible multiplayer match results; no high-break-only rating gains are awarded.
- Player visibility is private by default with independent Public/Friends only/Private controls for match results, statistics, rankings, profile and activity, enforced by backend authorization.
- Registration is free and collects no payment details. The post-registration choice includes Continue Free or a separate, server-authoritative, non-renewing complimentary PotIQ Premium trial: 14 days for eligible new accounts, or 21 days when trusted referral attribution qualifies. This complimentary entitlement does not require a plan selection, payment details, or future billing authorization.
- Native store introductory trials are disabled. Eligible users receive one server-authoritative PotIQ complimentary trial (14 days, or 21 days for referred users); after expiry, paid Premium starts only after an explicit store purchase.
- Approved regional pricing targets are recorded in `PRODUCT_REQUIREMENTS.md`. Store-returned localized prices remain the values displayed in the app; these targets must never be hardcoded as observed prices.
- Free access is limited to basic Standard Snooker, basic Doubles in both formats, basic history for those modes, and essential account, subscription, privacy and deletion controls. Other modes and advanced/social/ranking/multiplayer features require a verified active Premium entitlement.
- No secret material may be read into output or committed. Do not apply backend migrations, change Supabase data/settings, deploy, commit, push or submit without explicit approval.

## Not determined by available evidence

- The intended hosted Supabase project's applied migration state, exact source of its reported Standard history query error, and production RLS behavior cannot be established from this local checkout. Do not infer successful deployment from checked-in SQL.
- Native store product identifiers, verified local prices, agreements and webhook credentials depend on Apple/Google account configuration. Flutter must display store-returned localized price data, not hardcoded country pricing.
- Native Apple, Google Play, and RevenueCat introductory trials are disabled. No store native trial eligibility is displayed or accepted. The single PotIQ-managed trial is 14 days, or 21 days for eligible referred accounts, and paid access begins only after a separate explicit store purchase.
- Multi-currency conversion for historical Points Mode frames is undefined. Preserve rates and totals by currency; do not invent an FX conversion.
- Any incomplete rulebook decisions listed in the current `SCORING_RULES.md` remain open; do not fill them with assumptions.

## Elo policy proposed for owner approval — not active

- Starting rating: 1000.
- Provisional K-factor: 40 for each player's first 20 eligible results in a category; established K-factor: 20 thereafter.
- Public-ranking threshold: 20 eligible verified results per category.
- Rankings default to private; no public leaderboard until the owner approves policy and publication is explicitly enabled.
- No Points Mode Elo at launch.
- Only verified competitive results reconstructed by the authoritative service can affect ratings. Personal/local/manual archives do not qualify.
- The client and server calculators accept configurable policy values. No approved values are seeded, and the service fails closed while the policy/publication flags are unset.

These values are proposals, not an adopted rating policy. The Elo formula details beyond the implemented results-only calculation, multi-player/team update calibration, correction/recalculation publication workflow, and privacy/publication governance should be reviewed before enabling public ratings.

## Engineering decisions

- Use one shared server-authoritative live-match foundation if/when backend multiplayer is added. Enforce participant/scorer/manager permissions in database functions/RLS, not only in UI.
- Treat migrations as reviewed code artifacts only; application to any Supabase project is a separate approval and verification step.
- Never claim a cross-device, RLS, store, privacy, or physical-audio property based only on local compilation/tests.
