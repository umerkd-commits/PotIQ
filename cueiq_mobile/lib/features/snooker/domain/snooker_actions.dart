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
  });

  final FoulKind kind;
  final SnookerBall? ballInvolved;
  final bool cueBallOff;
  final List<SnookerBall> objectBallsOff;
  final List<SnookerBall> ballsPotted;
  final bool andMiss;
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
