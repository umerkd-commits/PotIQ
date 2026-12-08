# PotIQ Scoring Rules

Status: specification for review, 2026-12-02. No scoring code is implemented.

This document defines how scoring modules are built and what is known about each of the eight formats. It distinguishes:

- **Confirmed** — stated by the product specification.
- **Proposed baseline** — a well-known structural rule included so engineers can see the intended shape of standard snooker, 8-ball, and 9-ball. It is not adopted until the product owner names the rulebook edition and the variations.
- **Unresolved** — missing product decisions. Implementation of that behaviour waits.

PotIQ does not copy a copyrighted rulebook into the repository. When a rulebook is chosen, the document will cite the edition and describe PotIQ's behaviour in its own words.

Official World Snooker Shoot Out rules, World Professional Billiards and Snooker Association rules, and World Pool Association rules are external documents. They are references to confirm. They are not silently imported.

## 1. Engine architecture

**Confirmed.**

- Each format has its own engine.
- An engine has its own rules, state, validation, configuration, tests, and documentation.
- Engines are independent of Flutter widgets and React components.
- A club enables formats explicitly. A format that is not configured is unavailable. The software does not fall back to another format's rules.
- A match stores the rules snapshot used at creation. Later preset edits do not change that match.

**Proposed module layout.**

```text
packages/scoring/src/
├── envelope/                  # shared action envelope, clocks, participant slots
├── snooker_standard/
├── snooker_doubles/
├── snooker_century/
├── snooker_points/
├── snooker_shootout/
├── snooker_shootout_v2/
├── pool_eight_ball/
└── pool_nine_ball/
```

Each module exports `initialState`, `apply`, `isComplete`, and `publicView`. The server dispatches on `game_mode.code`. There is no `default` branch that runs standard snooker.

### 1.1 What an engine enforces

The engine enforces structural rules that follow from the event history and the rules snapshot:

- Whose turn it is.
- Which ball or group the action may name.
- Point values and penalty values defined by the snapshot.
- Frame, rack, and match completion.
- Shot-clock and match-clock expiry when the caller reports the time.
- Configured variations that the snapshot turned on or off.

The engine does not watch the table. It does not decide from geometry that a player was snookered, that a ball was touching, or that a cue ball was potted. Those are declared actions entered by an authorized scorer. The engine then applies the configured consequence.

### 1.2 Shared envelope

**Proposed types, names subject to review.**

Participants are ordered slots. Singles modes use two slots. Doubles use four slots grouped into two teams. The team-to-slot mapping for doubles is fixed once the rotation rule exists. Until then, doubles has no rotation implementation.

Clocks are optional fields on the snapshot:

- `shot_clock_seconds` — null when the mode has no shot clock.
- `match_clock_seconds` — null when the mode has no match limit.
- `shot_clock_schedule` — an ordered list of `{ after_elapsed_seconds, shot_clock_seconds }`. An empty list means the shot clock never changes.

The shootout modes are the reason the schedule is data. The transition point is not hardcoded while it is still unknown.

Every action includes:

- `client_event_id`
- `slot` of the actor, when the action is taken by a participant
- `type`
- `payload`
- `occurred_at` supplied by the server on acceptance

Rejected actions produce a stable violation code and do not change state.

### 1.3 Configuration rules

Presets may exist later so a club can pick "Standard snooker" instead of filling every field. A preset is still copied into the match as an explicit snapshot. An engine function does not consult a hidden preset.

If a required snapshot field is missing, match creation fails. The engine does not fill it in.

## 2. Discipline A — Snooker

### 2.1 Standard snooker

**Confirmed capabilities.**

- Standard 15-red snooker.
- Reds and colours.
- Legal pots.
- Break calculation.
- Fouls and penalty points.
- Free-ball handling.
- Snookers required.
- Frame scoring.
- Colour clearance.
- Re-spotted black where that rule applies.
- Frame and match results.

#### Proposed baseline, pending rulebook confirmation

This baseline describes the usual structure of a 15-red frame so the state model is reviewable. It becomes the PotIQ preset only after the product owner confirms the rulebook edition and the items in the unresolved list.

Ball values:

| Ball | Points |
| --- | --- |
| Red | 1 |
| Yellow | 2 |
| Green | 3 |
| Brown | 4 |
| Blue | 5 |
| Pink | 6 |
| Black | 7 |

Frame phases:

1. **Reds and colours.** Fifteen reds are available. The ball on is a red, except immediately after a legal red, when the ball on is a nominated colour. A legally potted colour in this phase returns to its spot. When no red remains and the colour from the last red has been played or the visit ends, the frame enters colour clearance.
2. **Colour clearance.** Yellow through black are potted in that order. A colour potted in this phase stays down.
3. **Frame end.** The frame ends when black is cleared and the scores differ, when a player concedes, or when the configured re-spot rule declares a winner. The winner is the player with the higher frame score.

Break:

- A break is the consecutive points scored by the player in the current visit from legal pots.
- A foul ends the visit and sets the current break to zero for the incoming visit.
- The frame score is the sum of points scored and penalties received across the frame.
- The engine retains the highest break of the frame for each player as a statistic input.

Fouls, proposed until the minimum and the "value of the ball" rule are confirmed:

- A declared foul awards points to the opponent.
- The proposed minimum award is 4.
- When the ball on or the ball involved has a higher value, the proposed award is that value.
- The scorer selects the foul type. The engine calculates the award from the snapshot. It does not infer the foul from a video of the shot.

Free ball, proposed shape:

- An authorized scorer declares that the incoming player is awarded a free ball.
- That player nominates a colour as the extra ball.
- The engine scores the nomination according to the snapshot and then continues the visit.
- The engine does not decide that a snooker exists.

Snookers required, proposed shape:

- After each accepted action the engine computes points remaining from the balls still available, using the snapshot's table of values.
- If the difference exceeds the points remaining, the state exposes `snookers_required` for the player who is behind.
- What the player must do, and how a foul interacts with that requirement, stays on the unresolved list. The flag is a consequence of the score, not a new game.

Re-spotted black, proposed shape only:

- The snapshot contains `respotted_black` with the conditions under which black returns to the table and who breaks.
- Those conditions are **unresolved**. The engine must not invent a tie procedure.

Match:

- A match is a race of frames. `frames_to_play` or `frames_needed_to_win` is required on the snapshot. Which of those two fields the product uses is **unresolved**.
- The match ends when a player reaches the required frames, or when it is ended by an authorized staff action.

#### Proposed state

- Phase: `reds`, `colour_after_red`, `clearance`, `respotted_black`, `frame_complete`, `match_complete`.
- Reds remaining.
- Colours remaining, and whether each colour is awaiting respot.
- Ball on, and free-ball nomination if a free ball is open.
- Scores and current break by slot.
- Highest break by slot.
- Frames won.
- Visits and fouls as events, not as overwritten cells.
- `snookers_required` derived for display.

#### Proposed actions

- `pot_red`
- `pot_colour` with the colour named
- `nominate_colour` after a red, when the rules require a nomination
- `end_visit` when no score was made
- `declare_foul` with a foul code from the snapshot's allowed list
- `award_free_ball`
- `nominate_free_ball`
- `concede_frame`
- `end_frame` for a referee decision the structural rules already allow
- `concede_match`

Each action has tests for the phase in which it is legal and the phases in which it is rejected.

#### Unresolved for standard snooker

- Which published rulebook and which edition PotIQ adopts.
- Foul catalog: which fouls the scorer can enter, and the points for each.
- Whether the minimum foul is always 4.
- Free-ball scoring details and whether the nominated ball is then respotted.
- The exact re-spotted-black procedure, including who plays the first shot.
- Misses, ball replacement, and "foul and a miss".
- Touching ball, push shot, jump shot, and in-off.
- Whether a player must nominate a colour after every red in the app, or only when the club enables nomination.
- `frames_to_play` versus best-of.
- Handicaps.
- Concession: either player, or only staff.
- Whether PotIQ records a referee as distinct from the two players.
- Decider-frame rules, breaks after a frame, and who breaks next.
- Statistical definitions: what counts as a century, a break, and a frame win for the player profile.

Until those items are decided, standard snooker can be designed and the state model reviewed. It should not be coded as a finished rule set.

### 2.2 Doubles snooker

**Confirmed.**

- Two players per team.
- Team-based scoring.
- Player turn management.
- Frame management.
- Match management.
- Detailed rotation rules must be confirmed before implementation.

**Proposed structure only.**

- Four participant slots, two teams.
- Frame score is kept on the team.
- Individual actions can still record which slot potted a ball, so individual statistics remain possible later.
- The engine refuses to start a doubles match if the snapshot does not include a rotation value from an approved list.

**Unresolved. Do not implement rotation by assumption.**

- Does a team choose any player at the start of its visit, or is the order fixed?
- Does the partner play the next shot of the same visit, or the next visit?
- What happens after a foul?
- Can a team change order between frames?
- Are breaks attributed to the player, the team, or both?
- Are substitutions allowed?
- Which standard-snooker decisions above also apply to doubles?

Doubles reuses standard-snooker ball values only if the product owner says doubles is standard snooker played by teams. That statement has not been made. The doubles module stays separate either way, so a later difference does not fork a shared function.

### 2.3 Century Mode

**Confirmed.**

- Independent PotIQ mode for 2–10 players. Randomize the opening order once and retain that order, skipping players who reach their targets.
- Setup supports a common target (100, 200, 300, or a custom positive target) or a positive individual target for every player. Targets remain fixed for the match.
- On-table values are yellow 2, green 3, brown 4, blue 5, pink 6, black 7, and an optional single red worth 10. There is no red-colour-red sequence. A successful pot continues the player's visit.
- A successful non-yellow colour returns to its original spot. Each yellow pot prompts the scorer to respot all colours or leave yellow off its spot; the choice is event-recorded and does not change the turn.
- An ordinary missed colour ends the visit without a deduction. If red is enabled, a missed red deducts 10 points and ends the visit. Red actions are omitted when the match has no red.
- Reaching the exact target completes that player and removes them from future turns. A pot that would exceed target is rejected and must be recorded with the explicit Foul action.
- The scorer records fouls. The deduction is the higher of 4 points or the involved-ball value and is charged to the offender. No physical foul detection or additional foul categories are implied.
- When only one player remains incomplete, that last player loses and the match ends. The scorer may also end the match manually. Manual end does not create a winner-ranking rule.
- Century has its own deterministic scoring engine, event log, undo/replay, local-first storage, history, results, and statistics. Its records are separate from Standard Snooker, Doubles, and Points Mode; no Supabase schema is used.

The app tracks logical ball availability and respot decisions, not physical table coordinates. The implementation lives in `cueiq_mobile/lib/features/century/`.

### 2.4 Points Mode

The owner’s current decisions in the Codex project conversation supersede the older unknown-rules draft below. Points Mode is a multi-player standard snooker frame with its own circular settlement engine. Support 2–12 active players; the scorer selects a planned frame count, but manually ends the match. Successful pots retain the visit, misses pass without a deduction, and the shared foul interface records automatic/confirmed foul value, free-ball decision and current-position/replay choice.

At match creation, randomize the initial playing order exactly once and persist it as each participant's fixed numbered seat. Keep that visual seat order throughout the match and after reconnect/recovery; never sort active player bars by frame result, bank, balance or break. Playing rotation is separate: each new frame starts with the previous frame's highest scorer, followed by the existing ranked frame order; tied scores preserve prior order. A frame-boundary joiner receives a new seat after existing seats, and a departing player does not renumber those who remain.

After each frame, rank players by their final adjusted frame score (preserving old order for ties), then add each player’s score minus the next player’s score in circular order to their point bank. A configurable per-player T deduction is charged each frame and credited to the separate T account. Keep T out of actual-money conversion and the club bill. Currency, money-per-point, and T rates are retained per frame and changes take effect next frame. Players join/leave only at frame boundaries; joiners start at zero; leavers close their full historic monetary balance in the accounting ledger with no discount and keep their history. Closing is bookkeeping only, not a player-to-player payment or transfer.

The mode uses Standard Snooker gameplay transitions but its own scoring consequences. An ordinary foul deducts the confirmed value from the offender’s frame score without an immediate incoming-player credit. If the incoming player requires a replay, the original deduction remains and the logical table state is restored for the offender. Replay pots are not credited to the replay taker; if that player later misses, their replay pot total is deducted from the giver’s frame score. A foul during replay credits the confirmed value to the giver’s frame score. All adjustments are event-recorded and included in final frame scores before circular settlement. At launch, money calculations are exclusively for allocating actual club expenses: there is no wagering, player-to-player winnings or payouts, or payment processing. The final club bill uses each active player's authoritative accumulated monetary balance by currency and excludes T and already-closed departed balances. Only negative-balance players participate in club-expense allocation; positive and zero balances are not charged or used as credit offsets. If the negative monetary pool exceeds the actual bill, distribute the surplus equally as capped reductions, iteratively redistributing reductions when a player's payable reaches zero. Use integer minor units and deterministic remainder allocation. If the pool is below the bill, preserve each negative player's original liability and show the uncovered shortfall; do not allocate it to positive-balance players. A positive bill with no negative-balance player is an invariant error. Store the final bill allocation separately from gameplay balances and preserve historical per-frame rates. Points history remains separate from other modes and accessible after final settlement.

T is the per-player points deduction credited to the separate Table Bank. Explain that T should ideally cover or slightly exceed estimated table cost per frame. An optional calculator may estimate `ceil((hourly cost × estimated frame minutes ÷ 60) ÷ (players × monetary value per point))`; it is advisory and never forces the selected value. T may be changed at most once per session, prospectively from the next frame, without altering completed frame history.

**Implementation limits:** the scoring model stores ball counts and snooker phase state but not physical ball coordinates, so replay restores the exact logical scoring state, not table coordinates. If a match changes currency code between frames, historical balances remain separated by currency; no foreign-exchange rule is defined for converting them into one club-bill currency. Cross-device Supabase sync also awaits an approved additive schema and repository implementation. Do not apply migrations without approval.

### 2.5 Shootout

**Superseded:** the draft below is retained for historical context only. The owner's later unified Shootout decision in section 2.7 is authoritative; do not implement the V1/V2 split or the 10-second clock change.

**Confirmed.**

- The match has an overall duration of 15 minutes.
- The shot clock starts at 15 seconds per shot.
- The shot clock later becomes 10 seconds per shot.
- The moment of that change is not confirmed.

**Unresolved.**

- Is scoring otherwise standard 15-red snooker? This is likely, and it is still unconfirmed. The shootout engine must not call the standard engine until that answer is yes. If the answer is yes, shootout may call standard snooker as a library for ball and foul transitions while owning the clocks itself. That dependency is one-way.
- One frame or many?
- What happens when the 15 minutes expire: higher score wins, a tied match continues, a specific ball is played, or another procedure?
- What happens when a shot clock expires: a foul, a fixed penalty, loss of visit, or loss of frame?
- Does the shot clock reset when the balls stop or when an action is entered?
- Is the clock paused between shots while the scorer taps the app?
- Does the schedule key off elapsed match time, frames, or points? The only known shape is "later".
- Are timeouts charged to a player if the scorer is slow?
- Which of the standard-snooker unresolved items also apply?

**Proposed snapshot shape, with the transition left empty until answered.**

```text
match_clock_seconds: 900
shot_clock_schedule:
  - after_elapsed_seconds: 0
    shot_clock_seconds: 15
  - after_elapsed_seconds: null        # required before this mode can be enabled
    shot_clock_seconds: 10
scoring_profile: null                   # required: standard_snooker or a named other profile
timeout_penalty: null                   # required
expiry_result: null                     # required
```

Match creation fails while any required field is null.

### 2.6 Shootout V2

**Superseded:** this separate V2 proposal is retained for historical context only. Use the unified Shootout requirements in section 2.7.

**Confirmed.**

- The shot clock is 15 seconds per shot.
- There is no overall match time limit.
- This format is independent of the original Shootout mode. It does not inherit the 15-minute match clock, and it does not inherit an unstated reduction to 10 seconds.

**Unresolved.**

- Scoring profile. Standard snooker is not assumed.
- Timeout penalty.
- Frame and match length.
- Whether the shot clock ever changes. The confirmed description has a single 15-second clock.
- Every other open question listed for Shootout, except the ones that only exist because Shootout has a 15-minute match and a changing clock.

**Proposed snapshot shape.**

```text
match_clock_seconds: null
shot_clock_schedule:
  - after_elapsed_seconds: 0
    shot_clock_seconds: 15
scoring_profile: null
timeout_penalty: null
```

### 2.7 Unified Shootout — current owner-approved rules

This section supersedes the earlier V1 and V2 drafts above.

- There is one mode, **Shootout**, with a selectable overall duration of 15, 20, 30, or a positive custom number of minutes, or Unlimited.
- Every match has a fixed 15-second shot clock per physical shot. It starts when a visit becomes active and immediately restarts after each successful legal red or colour pot; the same player continues the visit. The overall match clock is never reset by a pot. Misses, fouls, and timeouts keep their existing player-transition behavior.
- A shot-clock expiry is a distinct, auditable zero-point visit-end event. It is not a foul and awards no foul points. Preserve the three-second transition before the next player's shot clock starts. Overall match expiry takes precedence if both deadlines are reached together.
- At overall match expiry, immediately freeze the score and end play. A higher score wins; a tie is a draw. No unfinished shot, foul, or timeout is applied at that boundary.
- Use the existing Standard Snooker engine for scoring, fouls, referee decisions, frames, and best-of conventions. The Shootout engine owns the clocks and does not change Standard Snooker behavior.
- Local event history and clock timestamps must recover without extending elapsed time. No Shootout Supabase schema is approved.
- Audio controls/service are part of the client; playback must use supplied original or properly licensed audio assets.

**Current implementation limits:** local persistence and deterministic clock reconciliation are implemented. Original synthesized audio assets, an `audioplayers` adapter, separate music/effects controls, persisted settings and master volume are implemented. Device-level timer, animation, and audible playback behavior still requires physical-device verification.

## 3. Discipline B — Pool

Pool engines are separate from snooker engines. They do not reuse snooker ball values, fouls, or frames. A rack is not a frame.

Both pool formats **confirmed** the need for configurable rule variations. The variation list below is the set of decisions the product owner must make. Checking a box in this document is not an adopted default.

### 3.1 American 8-ball

**Confirmed capabilities.**

- A standard 16-ball setup (object balls 1–15 plus cue ball).
- Solids and stripes.
- A break shot.
- Group assignment.
- Legal shots and fouls.
- Pocketed-ball tracking.
- Eligibility to shoot the 8-ball.
- Winning and losing conditions.
- Rack and match management.
- Configurable rule variations.

#### Proposed structural state

- Rack phase: `break`, `open`, `groups_assigned`, `eight_ball`, `rack_complete`, `match_complete`.
- Balls remaining, each tagged solid, stripe, or eight.
- Group assigned to each slot, or unassigned while the table is open.
- Whether the cue ball is in hand, and where it may be placed if the snapshot limits placement.
- Consecutive fouls, if the snapshot enables a consecutive-foul loss.
- Current rack number and racks won.
- Pocketed-ball history as events.

The engine can enforce this structure once the variations below are set. It cannot choose them.

#### Variations that must be set before implementation

| Topic | Decision required |
| --- | --- |
| Rule family | Which published American 8-ball rules PotIQ treats as the reference. |
| Call shots | Call the 8-ball pocket only, call every shot, or call nothing. |
| Open table | How a group becomes assigned after the break. |
| 8-ball on the break | Win, re-rack, spot the 8, or another result. |
| Early 8-ball | Loss, or another configured result, when the 8 is potted before its group is clear. |
| Scratch while potting the 8 | Loss or another configured result. |
| Wrong pocket on the 8 | Loss or ball in hand, as configured. |
| Foul result | Ball in hand anywhere, ball in hand behind the line, or incoming player has another option. |
| Consecutive fouls | Disabled, or loss after a configured count. |
| Split hits and illegal breaks | Which break fouls exist, and their penalties. |
| Push-out | Whether it exists in this club's 8-ball. It is not assumed. |
| Who breaks the next rack | Winner, loser, or alternate. |
| Match length | Race to N racks, or a fixed number of racks. |

**Unresolved statistics.** Run-outs, break-and-runs, and balls potted are not defined until the product owner lists the 8-ball statistics that appear on a profile.

### 3.2 American 9-ball

**Confirmed capabilities.**

- Balls numbered 1 through 9.
- A diamond rack.
- The lowest-numbered ball on the table must be contacted first.
- Legal combinations.
- A break shot.
- Push-out where the selected rules include it.
- Fouls and ball-in-hand.
- Pocketed-ball tracking.
- 9-ball winning conditions.
- Rack and match management.
- Configurable rule variations.

#### Proposed structural state

- Balls 1–9 remaining.
- The current lowest ball, derived from the balls remaining.
- Phase: `break`, `push_out_available`, `push_out_response`, `normal`, `rack_complete`, `match_complete`.
- Cue ball in hand or not.
- Consecutive foul count, if enabled.
- Racks won.

A legal shot action names the ball pocketed, if any, and declares that the lowest ball was struck first. A combination is legal only when that declaration matches the snapshot's combination rule. The engine records the declaration. It cannot see the contact.

#### Variations that must be set before implementation

| Topic | Decision required |
| --- | --- |
| Rule family | Which published 9-ball rules PotIQ treats as the reference. |
| 9-ball on the break | Win or another configured result. |
| Push-out | Allowed after the break only, or disabled. "Where applicable" is confirmed as a possibility, not as an always-on rule. |
| Incoming response to a push-out | The incoming player may accept the leave or give it back, if push-out is on. Confirm the exact option. |
| Three consecutive fouls | Enabled or disabled. |
| Ball in hand | Anywhere on the table is common and is still a snapshot field, not a hardcoded assumption. |
| Combination on the 9 | Legal when the lowest ball is hit first. Confirm any exception. |
| Wrong first ball | The foul consequence. |
| Scratch | The foul consequence. |
| Jump and massé | Allowed or not, if the club wants that recorded. PotIQ still cannot detect them visually. |
| Who breaks next | Winner, loser, or alternate. |
| Match length | Race to N racks, or a fixed number. |
| Golden break or other side awards | Include only if the product owner adds them. They are not assumed. |

## 4. Cross-format rules

**Confirmed.**

- Rankings and statistics do not mix snooker, 8-ball, and 9-ball.
- Mode-specific statistics stay with the mode when the mode is not comparable to the discipline's standard match. Century, Points, and unified Shootout are treated as non-comparable until the product owner says a statistic is shared with standard snooker.
- Adding a ninth format means adding a module, a catalog row, a snapshot schema, and tests. It does not mean editing a central switch of special cases.

**Proposed match lifecycle for every format.**

`draft` → `live` → `completed`

Additional states `void` and `disputed` exist for staff actions. A void keeps the event history and excludes the match from statistics. Who may void or dispute is a permission question in the product requirements and is unresolved.

Completed matches are immutable except through a new correction event that records the previous result and the reason. Silent updates to a finished score are rejected.

## 5. Test requirements

Each engine, once its unresolved rules are answered, needs tests for:

- The initial state produced from a valid snapshot.
- Rejection of a snapshot that omits a required field.
- Every legal action in the phase where it is legal.
- Every action rejected outside that phase.
- Point, foul, and penalty totals.
- Turn changes.
- Frame or rack completion.
- Match completion.
- Idempotent application notes live at the server envelope, and the pure engine itself stays free of database identity. The server tests cover duplicate `client_event_id`.
- Clock expiry for unified Shootout, including 15-second timeouts, transition timing, lifecycle recovery, and immediate overall expiry.
- A regression test that Century and Points fixtures are not accepted by the standard snooker engine.

A fixture names the rules snapshot. Tests do not depend on an unstated default.

## 6. Implementation order inside scoring

This order is a recommendation. It does not authorize coding before the architecture is approved.

1. Envelope, snapshot validation, and the dispatch table.
2. Standard snooker, after its unresolved list is closed or explicitly reduced to a first playable subset the product owner signs.
3. 8-ball and 9-ball, after their variation tables are filled.
4. Unified Shootout, using the owner-confirmed rules in section 2.7 and the Standard Snooker engine as a one-way dependency.
5. Doubles, after rotation is specified.
6. Century Mode — implemented locally using the owner-confirmed rules in section 2.3. Points Mode has its own confirmed rules and separate implementation.

Formats further down the list stay disabled in the catalog. The dispatch table returns "mode not available" rather than running a relative's engine.

## 7. Information the product owner needs to supply

The shortest path to a first scoring milestone is a written decision for standard snooker only:

- Rulebook edition.
- Foul list and points.
- Free ball.
- Re-spotted black.
- Match length field.
- Who may enter events.

Doubles extensions remain unresolved. Unified Shootout's confirmed rules and current implementation limits are documented in section 2.7. Century Mode’s confirmed rules are documented in section 2.3; Points Mode’s confirmed settlement and replay rules are documented in section 2.4.
