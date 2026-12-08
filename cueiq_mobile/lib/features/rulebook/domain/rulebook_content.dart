/// Static, offline rulebook content. Keep mode facts aligned with the owning
/// game engines; these descriptions are educational and do not drive gameplay.
enum RulebookMode {
  standard('Standard Snooker'),
  doublesV1('Doubles · Alternate Visit'),
  doublesV2('Doubles · Alternate Shot'),
  points('Points Mode'),
  shootoutTimed('Shootout · Timed'),
  shootoutUnlimited('Shootout · Unlimited'),
  century('Century'),
  teamCentury('Team Century');

  const RulebookMode(this.title);
  final String title;
}

class RulebookSection {
  const RulebookSection({
    required this.title,
    required this.summary,
    this.details = const [],
    this.example,
  });

  final String title;
  final String summary;
  final List<String> details;
  final String? example;
}

class GameRulebook {
  const GameRulebook({
    required this.mode,
    required this.classification,
    required this.intro,
    required this.quickStart,
    required this.completeRules,
  });

  final RulebookMode mode;
  final String classification;
  final String intro;
  final List<RulebookSection> quickStart;
  final List<RulebookSection> completeRules;
}

abstract final class RulebookLibrary {
  static final Map<RulebookMode, GameRulebook> all = {
    RulebookMode.standard: const GameRulebook(
      mode: RulebookMode.standard,
      classification: 'Snooker · PotIQ implementation',
      intro: 'Two players alternate visits on a snooker table. Build a higher frame score by potting the ball on and choosing a safe position for the next shot.',
      quickStart: [
        RulebookSection(
          title: 'Players and goal',
          summary: 'Two players compete in each frame. Win more frames than the selected match target requires.',
        ),
        RulebookSection(
          title: 'Initial setup',
          summary: 'A frame starts with 15 reds and six colours. PotIQ records the opening striker and starts the cue ball in hand.',
        ),
        RulebookSection(
          title: 'Scoring order',
          summary: 'While reds remain, the sequence is red, then a colour. After the final red and its colour, clear yellow through black.',
          example: 'Red (1) → colour (2–7, respotted) → red (1). On the clearance, colours score in order and leave the table.',
        ),
        RulebookSection(
          title: 'Visits and turns',
          summary: 'A legal pot keeps the striker at the table. A miss, safety or foul ends the visit; the next player is on the ball required by the table state.',
        ),
        RulebookSection(
          title: 'Legal play',
          summary: 'Play the current ball on and follow the red/colour sequence or clearance order shown by the table. The scorer records the physical result; the engine updates the score and ball on.',
        ),
        RulebookSection(
          title: 'Detailed and Quick Scoring',
          summary: 'Detailed Scoring records individual pots and referee actions. Quick Scoring records a visit total and the scorer-selected table state; it does not create individual pot events or shot-by-shot statistics.',
        ),
        RulebookSection(
          title: 'Frame result',
          summary: 'The frame ends when the rules engine closes it, including after the final black or a valid concession. Match length is best-of or a custom positive odd frame count.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Ball values',
          summary:
              'Red is 1; yellow 2; green 3; brown 4; blue 5; pink 6; black 7.',
          details: [
            'Colours are respotted after a red while reds remain.',
            'During the final colour clearance, each colour is played in ascending order and is not returned.',
          ],
        ),
        RulebookSection(
          title: 'Miss, safety and Foul and Miss',
          summary: 'A miss and a safety are distinct recorded outcomes. The referee/scorer resolves whether a foul was also a miss and chooses the applicable replay option.',
          details: [
            'An ordinary legal miss passes the visit without a penalty.',
            'Foul values use the engine calculation: at least 4 points, or the highest applicable ball value, up to 7.',
            'When Foul and Miss is recorded, the incoming player can accept the table, ask the striker to play again, or request the replace-and-replay option when available.',
          ],
        ),
        RulebookSection(
          title: 'Free ball and nominated ball',
          summary: 'After a qualifying foul leaves the incoming player snookered, the referee/scorer records whether a free ball is awarded and which ball is nominated.',
          details: [
            'The app records the decision; it does not decide referee-dependent situations automatically.',
            'A nominated colour can act as the ball on for the recorded shot.',
          ],
        ),
        RulebookSection(
          title: 'Touching ball and accidental movement',
          summary: 'The scorer records a touching-ball declaration or resolves accidental movement through the referee decision flow. The app does not infer physical contact.',
        ),
        RulebookSection(
          title: 'Stalemate, re-rack and re-spotted black',
          summary: 'A re-rack requires agreement; a tied final black uses the re-spotted-black decision flow. The scorer records the players’/referee’s decision.',
        ),
        RulebookSection(
          title: 'Flukes, multiple reds and break-off',
          summary: 'A Fluke marker annotates the next successful pot. Multiple reds are one physical shot with a separate intentional/fluked annotation for each red. Break-off marks the opening player’s already-recorded first shot.',
          details: [
            'A Fluke annotation adds no points and does not change the ball on, turn or break. A missed shot, foul or other non-pot action clears the marker so it cannot attach to a later pot.',
            'The scorer can record two or more reds in one physical shot. Each red keeps its own intentional or fluked annotation; the number of reds controls the actual score and reds remaining.',
            'The opening player takes the normal opening shot first. The scorer then marks that event as break-off; Break-off is not a separate scoring action or a match-setup choice.',
          ],
        ),
        RulebookSection(
          title: 'Snookered and Escape',
          summary: 'The scorer uses a dedicated Snookered action to record that a snooker has been laid, then records each escape attempt separately as successful or unsuccessful. The snooker remains in play until an escape succeeds.',
          details: [
            'These are separate auditable actions and can be undone or replayed from match history.',
            'Optional count-up shot timing is manually event-based. It records elapsed scorer timing; it is not an official time limit and PotIQ cannot detect the physical stroke.',
          ],
        ),
        RulebookSection(
          title: 'Current rule scope',
          summary: 'This guide describes behavior represented in the current PotIQ engine. The adopted external rulebook edition and some referee-dependent policies have not been selected as product policy.',
        ),
      ],
    ),
    RulebookMode.doublesV1: const GameRulebook(
      mode: RulebookMode.doublesV1,
      classification: 'PotIQ Doubles format · Alternate Visit',
      intro: 'Two teams of two share a standard snooker frame. A player keeps the table for their break; the fixed player order advances when that visit ends.',
      quickStart: [
        RulebookSection(
          title: 'Initial setup',
          summary: 'Assign four players to two teams and confirm the A1, B1, A2, B2 slot order before the frame begins.',
        ),
        RulebookSection(
          title: 'Players and goal',
          summary: 'Four players form two teams. The team that wins the required number of frames wins the match.',
        ),
        RulebookSection(
          title: 'Rotation',
          summary: 'Opening slots rotate A1 → B1 → A2 → B2. A successful pot keeps the same player at the table; a visit-ending action advances the rotation.',
          example: 'A1 pots red and colour, then misses. B1 is next. When B1’s visit ends, A2 follows.',
        ),
        RulebookSection(
          title: 'Scoring',
          summary: 'Snooker ball values and frame actions follow the shared snooker rules. Team score is the combined score of its two players.',
        ),
        RulebookSection(
          title: 'Quick Scoring and annotations',
          summary: 'Quick Scoring records a visit total and table state. Detailed Scoring is needed for individual pots, Fluke annotations, referee decisions, and shot-level records.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Turn sequence',
          summary: 'The opening slot follows the fixed A1, B1, A2, B2 order. During a visit, the player at the table retains the break until the engine ends that visit.',
        ),
        RulebookSection(
          title: 'Quick Scoring and shot acknowledgement',
          summary: 'Quick Scoring records one successful pot at a time, with the scorer identifying the potting player and ball so the next shot passes to that player’s teammate. Detailed Scoring records referee decisions and individual event annotations.',
        ),
        RulebookSection(
          title: 'Fouls and decisions',
          summary: 'The shared snooker action system records fouls, free-ball choices, miss resolutions, touching-ball declarations and other referee-dependent decisions.',
        ),
        RulebookSection(
          title: 'Frame and match end',
          summary: 'A frame ends under the snooker frame rules. Best-of match lengths use the supported Doubles presets.',
        ),
        RulebookSection(
          title: 'Format status',
          summary: 'Alternate Visit is a PotIQ Doubles format. The app’s implemented turn policy is the source for this guide; other doubles conventions are not implied.',
        ),
      ],
    ),
    RulebookMode.doublesV2: const GameRulebook(
      mode: RulebookMode.doublesV2,
      classification: 'PotIQ Doubles format · Alternate Shot',
      intro: 'Two teams of two share a standard snooker frame. Teammates alternate after every successful pot, while the opposing team begins its next visit in the fixed rotation.',
      quickStart: [
        RulebookSection(
          title: 'Initial setup',
          summary: 'Assign A1, B1, A2 and B2, then select the opening slot. The next successful pot switches to that player’s teammate.',
        ),
        RulebookSection(
          title: 'Players and goal',
          summary: 'Four players form two teams. Win the required number of frames with your partner.',
        ),
        RulebookSection(
          title: 'Rotation',
          summary: 'The next visit slot follows A1 → B1 → A2 → B2. After a legal pot, the striker’s teammate takes the next shot.',
          example: 'A1 pots a red; A2 plays the colour. If A2 pots it, A1 is next. If the visit ends, the next team slot follows the rotation.',
        ),
        RulebookSection(
          title: 'Scoring',
          summary: 'Use snooker ball values and shared snooker actions. The team’s points combine both partners’ contributions.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Turn sequence',
          summary: 'Alternate Shot swaps teammates after a successful pot. A miss or foul ends the team visit and moves to the next slot in A1, B1, A2, B2 order.',
        ),
        RulebookSection(
          title: 'Quick Scoring and shot acknowledgement',
          summary: 'Quick Scoring enters the result for each successful shot and requires the scorer to acknowledge the individual shot and ball before the teammate can take the next one. This preserves Alternate Shot rotation. Use Detailed Scoring for fouls and referee decisions.',
        ),
        RulebookSection(
          title: 'Fouls and decisions',
          summary: 'The shared snooker action system records the foul and any referee-selected miss, free-ball or table-position decision.',
        ),
        RulebookSection(
          title: 'Frame and match end',
          summary: 'Frames use the snooker frame rules. Match length is selected from the supported Doubles best-of choices.',
        ),
        RulebookSection(
          title: 'Format status',
          summary: 'Alternate Shot is a PotIQ Doubles format. It is distinct from Alternate Visit and from any club-specific doubles convention.',
        ),
      ],
    ),
    RulebookMode.points: const GameRulebook(
      mode: RulebookMode.points,
      classification: 'PotIQ multi-player snooker and settlement format',
      intro: 'Everyone plays in the same snooker frame. Frame scores are converted into circular differences between neighbouring players, then accumulated in each player’s bank.',
      quickStart: [
        RulebookSection(
          title: 'Players and session',
          summary: 'Set up 2–12 players and choose a planned frame count. The scorer ends the session manually; the planned count does not automatically stop play.',
        ),
        RulebookSection(
          title: 'One shared frame',
          summary: 'Players take turns in the current order. A legal pot continues the visit; a miss passes to the next player; a foul ends the visit.',
        ),
        RulebookSection(
          title: 'Circular settlement',
          summary: 'After a frame, rank players by frame score from high to low, keeping the previous order for ties. Each player’s difference is their score minus the next player’s score; the final player compares with the first.',
          example: 'Scores 50, 40, 30, 20 settle as +10, +10, +10, −30.',
        ),
        RulebookSection(
          title: 'T and money rates',
          summary: 'Each active player’s Table Bank (T) deduction is removed from their points bank and credited to T. The per-point monetary value may change at frame boundaries; the T deduction can be changed prospectively once per match. Each frame stores its own rates. T is separate from the actual club bill.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Running balances',
          summary: 'Frame differences are added to cumulative player point banks. The players’ competitive balances sum to zero; T is a separate account.',
        ),
        RulebookSection(
          title: 'Fouls and replay',
          summary: 'Standard Snooker foul values are applied to the offender’s frame score. If a replay is granted after a pot then miss, the replay giver is debited the potted points. A foul during replay ends the turn and credits the replay giver with the applicable foul points.',
        ),
        RulebookSection(
          title: 'Joining and leaving',
          summary: 'Roster changes happen only at frame boundaries. A joining player starts at zero and pays T from their first frame. A departing player settles their whole accumulated monetary balance at the boundary; their history and T contributions stay recorded.',
        ),
        RulebookSection(
          title: 'Final settlement',
          summary: 'The actual table/club bill is entered separately from T. Only players with negative historical monetary balances are eligible for the payable list. If their combined liabilities exceed the bill, surplus is shared equally with caps and redistribution. If the bill exceeds those liabilities, show the shortfall and leave their original amounts unchanged; do not charge positive or zero-balance players. This supersedes any earlier equal-shortfall allocation rule. A positive bill with no negative-balance player is an invariant error. T is never allocated to the club bill.',
        ),
        RulebookSection(
          title: 'Live scoreboard',
          summary: 'The scoreboard presents frame scores, player order, current balances, T, frame progress and applicable per-point rate. It is a display; it does not change settlement.',
        ),
        RulebookSection(
          title: 'Local responsibilities',
          summary: 'Points balances are informational calculations within the match. Participants remain responsible for complying with applicable local laws. PotIQ does not process payments through this mode.',
        ),
      ],
    ),
    RulebookMode.shootoutTimed: const GameRulebook(
      mode: RulebookMode.shootoutTimed,
      classification: 'PotIQ timed snooker variant',
      intro: 'Play snooker under a match deadline and a per-physical-shot clock. Every successful legal pot starts a fresh 15-second shot clock for the continuing striker.',
      quickStart: [
        RulebookSection(
          title: 'Objective',
          summary: 'Play the configured best-of frames before the overall match timer expires, or win the match by reaching the frame target first.',
        ),
        RulebookSection(
          title: 'Clocks',
          summary: 'The overall timer is configured for the match. Each physical shot has 15 seconds. Every successful legal red or colour pot immediately starts that player’s next shot at 15 seconds; the overall match timer continues unchanged.',
          example: 'At 5 seconds remaining, pot a legal red. The shot clock returns to 15; the match clock keeps running.',
        ),
        RulebookSection(
          title: 'Timeout and transition',
          summary: 'A shot timeout ends the visit without adding points, then gives the next player a three-second transition. Overall match expiry takes precedence.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Scoring and fouls',
          summary: 'The mode wraps the Standard Snooker frame and match scoring. Fouls and referee decisions use the shared snooker rules.',
        ),
        RulebookSection(
          title: 'Ending and ties',
          summary: 'The match ends when the frame target is reached, when the overall deadline expires, or when the scorer ends it manually. At overall expiry the current scores are frozen; equal scores are recorded as a draw.',
        ),
        RulebookSection(
          title: 'Current clock scope',
          summary: 'The current app offers Timed and Unlimited overall duration. Its shot clock remains 15 seconds; there is no implemented 10-second phase or automatic change to another shot duration.',
        ),
      ],
    ),
    RulebookMode.shootoutUnlimited: const GameRulebook(
      mode: RulebookMode.shootoutUnlimited,
      classification: 'PotIQ snooker variant · Unlimited overall duration',
      intro: 'Play the Shootout scoring format without an overall match deadline. The per-shot clock still applies.',
      quickStart: [
        RulebookSection(
          title: 'Objective',
          summary: 'Win the configured best-of match. The scorer may also end the match manually.',
        ),
        RulebookSection(
          title: 'Shot clock',
          summary: 'Each shot has 15 seconds. A successful legal pot resets the shot clock and leaves the same player at the table. A miss, foul or timeout follows its normal visit transition.',
          example: 'Pot red → 15-second clock restarts → same player is still at the table.',
        ),
        RulebookSection(
          title: 'Timeout transition',
          summary: 'A timeout ends the visit without points, then a three-second transition begins for the next player.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Scoring and fouls',
          summary: 'The Shootout wrapper uses Standard Snooker scoring and referee decisions.',
        ),
        RulebookSection(
          title: 'Match end',
          summary: 'There is no overall timer in Unlimited mode. A best-of winner or a scorer’s manual end completes the match.',
        ),
        RulebookSection(
          title: 'Current clock scope',
          summary: 'The implemented shot clock is 15 seconds. No later 10-second stage is currently implemented.',
        ),
      ],
    ),
    RulebookMode.century: const GameRulebook(
      mode: RulebookMode.century,
      classification: 'PotIQ target-scoring snooker format',
      intro: 'Players take turns building individual totals toward a shared target or their own chosen targets. This is a separate multi-player format, not a Standard Snooker frame.',
      quickStart: [
        RulebookSection(
          title: 'Players and objective',
          summary: 'Choose 2–10 players, target style and optional red. Each player tries to complete their target while the game proceeds in its recorded turn order.',
        ),
        RulebookSection(
          title: 'Initial setup',
          summary: 'Choose a common or individual target, decide whether a red is in play and begin with the saved turn order.',
        ),
        RulebookSection(
          title: 'Scoring and turns',
          summary: 'Pots add their configured ball points to the player’s total. Use the explicit Miss, Red Miss and Foul actions when those outcomes occur.',
        ),
        RulebookSection(
          title: 'Who loses?',
          summary: 'When all but one player have completed their targets, the last player still short is the loser. The scorer can also end the match manually.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Target styles',
          summary: 'The setup supports a common target or individual targets. Targets and the initial turn order are stored with the match.',
        ),
        RulebookSection(
          title: 'Colours and yellow choice',
          summary: 'Potted non-yellow colours return to their original spot. When yellow is potted, the scorer chooses whether to respot all colours or leave them off their spots; other potted colours respot automatically.',
        ),
        RulebookSection(
          title: 'Fouls and misses',
          summary: 'A Century foul deducts at least 4 points, or the involved ball value if higher. A red miss deducts 10 points. The scorer records the specific action; these are Century rules, not Standard Snooker transition assumptions.',
        ),
        RulebookSection(
          title: 'Completion',
          summary: 'A player who reaches the target is complete and is skipped in later turns. Once only one player remains incomplete, that player loses. Manual end is available.',
        ),
        RulebookSection(
          title: 'Format status',
          summary: 'Century is a PotIQ game format. This guide does not claim it is an official governing-body competition format.',
        ),
      ],
    ),
    RulebookMode.teamCentury: const GameRulebook(
      mode: RulebookMode.teamCentury,
      classification: 'PotIQ team target-scoring snooker format',
      intro: 'Two equal teams play one shared target. Individual pots are attributed to the player who made them and contribute to that player’s team total.',
      quickStart: [
        RulebookSection(
          title: 'Players and objective',
          summary: 'Choose 2, 4, 6 or 8 players, split equally between two teams, and select a shared target. The team reaching the exact target wins.',
        ),
        RulebookSection(
          title: 'Initial setup',
          summary: 'Assign an equal roster to Team A and Team B, choose a shared target and decide whether a red is in play.',
        ),
        RulebookSection(
          title: 'Rotation',
          summary: 'Players follow the fixed A1 → B1 → A2 → B2 rotation. A successful pot keeps the same player at the table; the next team visit follows the team order.',
        ),
        RulebookSection(
          title: 'Scoring',
          summary: 'A player receives credit for their recorded pot contribution. Their team total is the sum of its players’ contributions.',
        ),
      ],
      completeRules: [
        RulebookSection(
          title: 'Target and red',
          summary: 'Select a shared target of 100, 200, 300 or a custom target, and choose whether a red is in play.',
        ),
        RulebookSection(
          title: 'Colour spots',
          summary: 'Potted non-yellow colours return to their original spots. A yellow pot asks the scorer whether to respot all colours or leave them off their spots.',
        ),
        RulebookSection(
          title: 'Misses and fouls',
          summary: 'A foul deducts at least 4 points, or the involved ball value if higher. A red miss deducts 10 points. A pot that would exceed the exact target is rejected; record the foul through the explicit Foul action.',
        ),
        RulebookSection(
          title: 'Match end and attribution',
          summary: 'Reaching the exact target ends the match. Each contribution remains attributed to its player; team scores are calculated from those contributions.',
        ),
        RulebookSection(
          title: 'Format status',
          summary: 'Team Century is a PotIQ team format, distinct from Century and from Standard Snooker. It is not presented as an official competition ruleset.',
        ),
      ],
    ),
  };

  static GameRulebook forMode(RulebookMode mode) => all[mode]!;
}
