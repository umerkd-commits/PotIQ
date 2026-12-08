import 'snooker_ball.dart';

/// Physical outcomes the scorer declares. The engine applies the rule result.
sealed class SnookerAction {
  const SnookerAction();
}

class PotBall extends SnookerAction {
  const PotBall(
    this.ball, {
    this.alsoPottedBallOn = false,
    this.isFluke = false,
  });

  final SnookerBall ball;

  /// True when a nominated free ball and the actual ball on were both potted.
  final bool alsoPottedBallOn;

  /// Audit annotation only; it never changes the scoring transition.
  final bool isFluke;
}

enum PotAnnotation { intentional, fluke }

/// Several reds potted on one physical stroke. One action/event represents the
/// shot; the list preserves the scorer's annotation for each individual red.
class PotMultipleReds extends SnookerAction {
  const PotMultipleReds(this.annotations);

  final List<PotAnnotation> annotations;
}

/// Records the scorer's fluke marker. A later accepted non-pot action clears it.
class SetFlukeMarker extends SnookerAction {
  const SetFlukeMarker(this.enabled);

  final bool enabled;
}

/// Marks the already-recorded first physical shot as the opening break-off.
class MarkBreakOff extends SnookerAction {
  const MarkBreakOff(this.openingEventId);

  final String openingEventId;
}

/// Records that the current player has laid a snooker. This is an audit event
/// and does not score points or move the turn.
class MarkSnookerLaid extends SnookerAction {
  const MarkSnookerLaid();
}

/// Records one escape attempt against the currently tracked snooker.
/// A failed attempt leaves that snooker active; a successful escape closes it.
class RecordEscapeAttempt extends SnookerAction {
  const RecordEscapeAttempt({required this.successful});

  final bool successful;
}

enum QuickVisitTableState {
  redsRemain,
  redsAwaitColour,
  anyColour,
  colourClearance,
}

/// Records a completed visit total in Doubles V1, or one acknowledged pot in
/// Doubles V2. V2 includes [pottedBall] so the engine can validate ball-on and
/// attribute every event to the player whose turn it is. No pot sequence is
/// fabricated for an aggregate V1 visit.
class RecordQuickVisit extends SnookerAction {
  const RecordQuickVisit({
    required this.points,
    required this.tableState,
    this.redsRemaining,
    this.nextColourIndex,
    this.pottedBall,
  });

  final int points;
  final QuickVisitTableState tableState;
  final int? redsRemaining;

  /// Index in the standard yellow-to-black clearance sequence.
  final int? nextColourIndex;

  /// Used by Doubles Alternate Shot to audit one acknowledged pot per event.
  /// Aggregate visit records leave this unset.
  final SnookerBall? pottedBall;
}

/// Selects the simple numerical scoreboard for a Standard Snooker match.
/// This is persisted in the same event stream as scoring so restoration and
/// shared event replay retain the chosen scoring interface.
class SetQuickScoring extends SnookerAction {
  const SetQuickScoring(this.enabled);

  final bool enabled;
}

/// Adds a scorer-entered total directly to one side without changing turns,
/// table state, breaks, or ball-by-ball statistics.
class QuickAddPoints extends SnookerAction {
  const QuickAddPoints({required this.side, required this.points});

  final int side;
  final int points;
}

/// Records a simple foul total against [offenderSide], awarding it to their
/// opponent without requiring ball-specific information.
class QuickFoul extends SnookerAction {
  const QuickFoul({required this.offenderSide, required this.points});

  final int offenderSide;
  final int points;
}

/// Manually ends a Quick Scoring frame with the scorer-selected winner.
class EndQuickFrame extends SnookerAction {
  const EndQuickFrame(this.winnerSide);

  final int winnerSide;
}

class SafetyShot extends SnookerAction {
  const SafetyShot();
}

/// A legal shot that did not score: the ball on was missed or left.
///
/// Under the WPBSA rules this is the same table result as a safety. It is
/// stored separately so missed pots are not counted as safety shots.
class MissedPot extends SnookerAction {
  const MissedPot();
}

enum FoulKind {
  failedToHitBallOn,
  inOff,
  wrongBall,
  ballNotOnPotted,
  ballOffTable,
  cueBallOffTable,
  pushStroke,
  doubleHit,
  jumpShot,
  feetOffFloor,
  ballNotAtRest,
  touchingBall,
  playedOutOfTurn,
}

class DeclareFoul extends SnookerAction {
  const DeclareFoul({
    required this.kind,
    this.ballInvolved,
    this.cueBallOff = false,
    this.objectBallsOff = const [],
    this.ballsPotted = const [],
    this.andMiss = false,
    this.automaticPenalty,
    this.confirmedPenalty,
    this.freeBallTaken,
    this.escapeAttempt = false,
  });

  final FoulKind kind;
  final SnookerBall? ballInvolved;
  final bool cueBallOff;
  final List<SnookerBall> objectBallsOff;
  final List<SnookerBall> ballsPotted;
  final bool andMiss;

  /// Audit value calculated from the incident before any manual override.
  final int? automaticPenalty;

  /// Final incident value confirmed by the scorer, when it differs from the
  /// automatic calculation.
  final int? confirmedPenalty;

  /// The incoming player's free-ball decision, recorded with the foul.
  final bool? freeBallTaken;

  /// The foul resulted from an unsuccessful attempt to escape an active
  /// snooker. The foul penalty is still recorded once by this action.
  final bool escapeAttempt;
}

enum MissChoice {
  opponentPlaysLie,
  strikerPlaysAgain,
  replaceAndStrikerPlaysAgain,
}

class ResolveMiss extends SnookerAction {
  const ResolveMiss(this.choice);

  final MissChoice choice;
}

class DecideFreeBall extends SnookerAction {
  const DecideFreeBall({required this.awarded});

  final bool awarded;
}

class NominateFreeBall extends SnookerAction {
  const NominateFreeBall(this.ball);

  final SnookerBall ball;
}

class DeclareTouchingBall extends SnookerAction {
  const DeclareTouchingBall(this.ball);

  final SnookerBall ball;
}

class AccidentalMovement extends SnookerAction {
  const AccidentalMovement({required this.isFoul, this.ball});

  final bool isFoul;
  final SnookerBall? ball;
}

class DeclareStalemate extends SnookerAction {
  const DeclareStalemate();
}

class ConcedeFrame extends SnookerAction {
  const ConcedeFrame({this.slot});

  /// The player giving up the frame. Null concedes for the player at the table.
  final int? slot;
}

class ChooseRespottedStriker extends SnookerAction {
  const ChooseRespottedStriker(this.slot);

  final int slot;
}

enum RefereeDecision {
  none,
  missResolution,
  freeBall,
  nominateFreeBall,
  respottedStriker,
}
