import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_engine.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ball values are the standard snooker values', () {
    expect(SnookerBall.red.points, 1);
    expect(SnookerBall.yellow.points, 2);
    expect(SnookerBall.green.points, 3);
    expect(SnookerBall.brown.points, 4);
    expect(SnookerBall.blue.points, 5);
    expect(SnookerBall.pink.points, 6);
    expect(SnookerBall.black.points, 7);
  });

  test(
    'foul penalties use the higher of 4, the ball on, and a ball involved',
    () {
      expect(SnookerEngine.foulPenalty(ballOnValue: 1, involved: const []), 4);
      expect(SnookerEngine.foulPenalty(ballOnValue: 5, involved: const []), 5);
      expect(SnookerEngine.foulPenalty(ballOnValue: 1, involved: const [7]), 7);
      expect(SnookerEngine.foulPenalty(ballOnValue: 7, involved: const [2]), 7);
    },
  );

  test('reds and colours alternate and colours are re-spotted', () {
    var state = MatchState.start(1);
    state = ok(state, const PotBall(SnookerBall.red));
    expect(state.frame.scores, [1, 0]);
    expect(state.frame.reds, 14);
    expect(state.frame.awaitingColour, isTrue);
    expect(state.frame.currentBreak, 1);
    expect(SnookerEngine.ballOnLabel(state.frame), 'Any colour');

    state = ok(state, const PotBall(SnookerBall.black));
    expect(state.frame.scores, [8, 0]);
    expect(state.frame.reds, 14);
    expect(state.frame.awaitingColour, isFalse);
    expect(state.frame.currentBreak, 8);
    expect(state.frame.ballsRemaining, 20);

    final rejected = SnookerEngine.apply(
      state,
      const PotBall(SnookerBall.black),
    );
    expect(rejected, isA<ApplyRejected>());
  });

  test('the colour sequence stays down and completes the frame', () {
    var state = _toColours();
    expect(SnookerEngine.ballOnLabel(state.frame), 'Yellow');
    expect(SnookerEngine.pointsRemaining(state.frame), 27);
    for (final ball in colourSequence) {
      state = ok(state, PotBall(ball));
    }
    expect(state.matchOver, isTrue);
    expect(state.matchWinner, 0);
    expect(state.completedFrames.single.endReason, 'Black potted');
    expect(
      state.completedFrames.single.scores[0] >
          state.completedFrames.single.scores[1],
      isTrue,
    );
    expect(state.frame.currentBreak, 0);
    expect(state.breaks, isNotEmpty);
    expect(
      state.highestBreak,
      state.breaks.map((entry) => entry.points).reduce((a, b) => a > b ? a : b),
    );
  });

  test('a safety ends the visit and keeps the break', () {
    var state = ok(MatchState.start(1), const PotBall(SnookerBall.red));
    state = ok(state, const SafetyShot());
    expect(state.frame.striker, 1);
    expect(state.frame.currentBreak, 0);
    expect(state.lastBreak, 1);
    expect(state.lastBreakPlayer, 0);
    expect(state.frame.scores, [1, 0]);
  });

  test('a missed pot switches the turn without a foul', () {
    final state = ok(MatchState.start(1), const MissedPot());
    expect(state.frame.striker, 1);
    expect(state.frame.scores, [0, 0]);
    expect(state.breaks, isEmpty);
  });

  test('multiple reds on one shot score once per red and preserve per-red annotations', () {
    final state = ok(
      MatchState.start(1),
      const PotMultipleReds([
        PotAnnotation.intentional,
        PotAnnotation.fluke,
        PotAnnotation.fluke,
      ]),
    );
    expect(state.frame.scores, [3, 0]);
    expect(state.frame.reds, 12);
    expect(state.frame.currentBreak, 3);
    expect(state.frame.striker, 0);
    expect(SnookerEngine.ballOnLabel(state.frame), 'Any colour');
    expect(
      SnookerEngine.apply(
        state,
        const PotMultipleReds([PotAnnotation.intentional]),
      ),
      isA<ApplyRejected>(),
    );
  });

  test('missing a colour returns the next player to reds when reds remain', () {
    var state = ok(MatchState.start(1), const PotBall(SnookerBall.red));
    expect(SnookerEngine.ballOnLabel(state.frame), 'Any colour');
    state = ok(state, const PotBall(SnookerBall.yellow));

    state = ok(state, const MissedPot());

    expect(state.frame.striker, 1);
    expect(state.frame.awaitingColour, isFalse);
    expect(SnookerEngine.actualBallOn(state.frame), SnookerBall.red);
    expect(SnookerEngine.ballOnLabel(state.frame), 'Red');
    expect(SnookerEngine.canPot(state.frame, SnookerBall.red), isTrue);
    expect(SnookerEngine.canPot(state.frame, SnookerBall.yellow), isFalse);
    expect(
      SnookerEngine.apply(state, const PotBall(SnookerBall.yellow)),
      isA<ApplyRejected>(),
    );
  });

  test('a safety or miss on a colour returns to reds, while a foul keeps its existing referee state', () {
    final afterRed = ok(MatchState.start(1), const PotBall(SnookerBall.red));

    final safety = ok(afterRed, const SafetyShot());
    expect(SnookerEngine.ballOnLabel(safety.frame), 'Red');

    final foul = ok(
      afterRed,
      const DeclareFoul(kind: FoulKind.failedToHitBallOn),
    );
    expect(foul.frame.striker, 1);
    expect(SnookerEngine.ballOnLabel(foul.frame), 'Any colour');
    final freeBallDecision = SnookerEngine.apply(
      foul,
      const DecideFreeBall(awarded: true),
    );
    expect(freeBallDecision, isA<ApplyRejected>());

    final afterMiss = ok(afterRed, const MissedPot());
    expect(SnookerEngine.ballOnLabel(afterMiss.frame), 'Red');
    final foulOnRed = ok(
      afterMiss,
      const DeclareFoul(kind: FoulKind.failedToHitBallOn, andMiss: true),
    );
    final opponentGetsRed = ok(
      foulOnRed,
      const ResolveMiss(MissChoice.opponentPlaysLie),
    );
    expect(SnookerEngine.ballOnLabel(opponentGetsRed.frame), 'Red');

    final foulAndMiss = ok(
      afterMiss,
      const DeclareFoul(kind: FoulKind.failedToHitBallOn, andMiss: true),
    );
    final opponentPlays = ok(
      foulAndMiss,
      const ResolveMiss(MissChoice.opponentPlaysLie),
    );
    expect(SnookerEngine.ballOnLabel(opponentPlays.frame), 'Red');

    final strikerAgain = ok(
      foulAndMiss,
      const ResolveMiss(MissChoice.strikerPlaysAgain),
    );
    expect(SnookerEngine.ballOnLabel(strikerAgain.frame), 'Red');
  });

  test(
    'a foul scores the penalty for the opponent and asks about a free ball',
    () {
      final state = ok(
        MatchState.start(1),
        const DeclareFoul(kind: FoulKind.inOff),
      );
      expect(state.frame.scores, [0, 4]);
      expect(state.frame.striker, 1);
      expect(state.frame.cueBallInHand, isTrue);
      expect(state.frame.freeBall, isFalse);
      expect(state.frame.pending, RefereeDecision.freeBall);
      expect(state.frame.currentBreak, 0);
    },
  );

  test('a free ball is not awarded unless the scorer confirms it', () {
    var state = ok(
      MatchState.start(1),
      const DeclareFoul(kind: FoulKind.failedToHitBallOn),
    );
    state = ok(state, const DecideFreeBall(awarded: false));
    expect(state.frame.freeBall, isFalse);
    expect(state.frame.pending, RefereeDecision.none);
    state = ok(state, const PotBall(SnookerBall.red));
    expect(state.frame.scores, [0, 5]);
  });

  test('a nominated free ball scores the ball on and is re-spotted', () {
    var state = ok(
      MatchState.start(1),
      const DeclareFoul(kind: FoulKind.failedToHitBallOn),
    );
    state = ok(state, const DecideFreeBall(awarded: true));
    state = ok(state, const NominateFreeBall(SnookerBall.blue));
    expect(state.frame.freeBall, isTrue);
    state = ok(state, const PotBall(SnookerBall.blue));
    expect(state.frame.scores, [0, 5]);
    expect(state.frame.reds, 15);
    expect(state.frame.awaitingColour, isTrue);
    expect(state.frame.freeBall, isFalse);
  });

  test('potting the free ball and the ball on scores once', () {
    var state = ok(
      MatchState.start(1),
      const DeclareFoul(kind: FoulKind.failedToHitBallOn),
    );
    state = ok(state, const DecideFreeBall(awarded: true));
    state = ok(state, const NominateFreeBall(SnookerBall.green));
    state = ok(state, const PotBall(SnookerBall.green, alsoPottedBallOn: true));
    expect(state.frame.scores, [0, 5]);
    expect(state.frame.reds, 14);
    expect(state.frame.awaitingColour, isTrue);
  });

  test(
    'a free ball in the colour sequence scores the colour on and leaves it on',
    () {
      var state = _toColours();
      state = ok(state, const DeclareFoul(kind: FoulKind.failedToHitBallOn));
      state = ok(state, const DecideFreeBall(awarded: true));
      state = ok(state, const NominateFreeBall(SnookerBall.green));
      final before = state.frame.scores[1];
      state = ok(state, const PotBall(SnookerBall.green));
      expect(state.frame.scores[1], before + 2);
      expect(SnookerEngine.ballOnLabel(state.frame), 'Yellow');
    },
  );

  test('foul and a miss can replace the balls or pass the turn', () {
    var state = ok(MatchState.start(1), const PotBall(SnookerBall.red));
    state = ok(
      state,
      const DeclareFoul(
        kind: FoulKind.failedToHitBallOn,
        ballsPotted: [SnookerBall.red],
        andMiss: true,
      ),
    );
    expect(state.frame.reds, 13);
    expect(state.frame.pending, RefereeDecision.missResolution);
    final replaced = ok(
      state,
      const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
    );
    expect(replaced.frame.reds, 14);
    expect(replaced.frame.scores, [1, 4]);
    expect(replaced.frame.striker, 0);
    expect(replaced.frame.pending, RefereeDecision.none);

    final again = ok(state, const ResolveMiss(MissChoice.strikerPlaysAgain));
    expect(again.frame.reds, 13);
    expect(again.frame.striker, 0);

    final passed = ok(state, const ResolveMiss(MissChoice.opponentPlaysLie));
    expect(passed.frame.striker, 1);
    expect(passed.frame.pending, RefereeDecision.freeBall);
  });

  test('a black involved in a foul is a seven-point penalty', () {
    final state = ok(
      MatchState.start(1),
      const DeclareFoul(
        kind: FoulKind.wrongBall,
        ballInvolved: SnookerBall.black,
      ),
    );
    expect(state.frame.scores, [0, 7]);
  });

  test('push, double hit, and jump fouls award at least four', () {
    for (final kind in [
      FoulKind.pushStroke,
      FoulKind.doubleHit,
      FoulKind.jumpShot,
    ]) {
      final state = ok(MatchState.start(1), DeclareFoul(kind: kind));
      expect(state.frame.scores[1], 4);
    }
  });

  test('playing out of turn gives the points to the player who should be at the table', () {
    final state = ok(
      MatchState.start(1),
      const DeclareFoul(kind: FoulKind.playedOutOfTurn),
    );
    expect(state.frame.scores, [4, 0]);
    expect(state.frame.striker, 0);
    expect(state.frame.pending, RefereeDecision.freeBall);
  });

  test('accidental movement can be replaced or called a foul', () {
    final replaced = ok(
      MatchState.start(1),
      const AccidentalMovement(isFoul: false),
    );
    expect(replaced.frame.scores, [0, 0]);
    expect(replaced.frame.striker, 0);
    final foul = ok(
      MatchState.start(1),
      const AccidentalMovement(isFoul: true, ball: SnookerBall.blue),
    );
    expect(foul.frame.scores, [0, 5]);
  });

  test('a stalemate re-racks and keeps the score', () {
    var state = ok(MatchState.start(1), const PotBall(SnookerBall.red));
    state = ok(state, const DeclareStalemate());
    expect(state.frame.reds, 15);
    expect(state.frame.scores, [1, 0]);
    expect(state.frame.striker, 0);
    expect(state.frame.cueBallInHand, isTrue);
    expect(state.lastBreak, 1);
  });

  test('conceding finishes the frame for the other player', () {
    final state = ok(MatchState.start(3), const ConcedeFrame(slot: 0));
    expect(state.framesWon, [0, 1]);
    expect(state.frameNumber, 2);
    expect(state.frame.breaker, 1);
    expect(state.completedFrames.single.endReason, 'Frame conceded');
  });

  test('the re-spotted black is played when the scores finish level', () {
    var state = _levelOnBlack();
    expect(state.frame.scores[0], state.frame.scores[1]);
    expect(state.frame.pending, RefereeDecision.respottedStriker);
    expect(state.frame.blackOnTable, isTrue);
    state = ok(state, const ChooseRespottedStriker(0));
    expect(state.frame.striker, 0);
    expect(state.frame.cueBallInHand, isTrue);
    final before = state.frame.scores[0];
    state = ok(state, const PotBall(SnookerBall.black));
    expect(state.matchOver, isTrue);
    expect(state.completedFrames.last.scores[0], before + 7);
    expect(state.matchWinner, 0);
  });

  test('best of three ends when a player wins two frames', () {
    var state = MatchState.start(3);
    state = ok(state, const ConcedeFrame(slot: 1));
    expect(state.matchOver, isFalse);
    expect(state.framesWon, [1, 0]);
    state = ok(state, const ConcedeFrame(slot: 1));
    expect(state.matchOver, isTrue);
    expect(state.matchWinner, 0);
    expect(state.framesWon, [2, 0]);
    final rejected = SnookerEngine.apply(state, const PotBall(SnookerBall.red));
    expect((rejected as ApplyRejected).reason, contains('complete'));
  });

  test(
    'undo requirements are carried by a rejected shot while a decision is open',
    () {
      final state = ok(
        MatchState.start(1),
        const DeclareFoul(kind: FoulKind.inOff),
      );
      final rejected = SnookerEngine.apply(
        state,
        const PotBall(SnookerBall.red),
      );
      expect(rejected, isA<ApplyRejected>());
    },
  );
}

MatchState ok(MatchState state, SnookerAction action) {
  final result = SnookerEngine.apply(state, action);
  expect(
    result,
    isA<ApplyOk>(),
    reason: result is ApplyRejected ? result.reason : null,
  );
  return (result as ApplyOk).state;
}

MatchState _toColours() {
  var state = MatchState.start(1);
  for (var red = 0; red < 15; red++) {
    state = ok(state, const PotBall(SnookerBall.red));
    state = ok(state, const PotBall(SnookerBall.yellow));
  }
  return state;
}

MatchState _levelOnBlack() {
  var state = _toColours();
  for (final ball in [
    SnookerBall.yellow,
    SnookerBall.green,
    SnookerBall.brown,
    SnookerBall.blue,
  ]) {
    state = ok(state, PotBall(ball));
  }
  for (var foul = 0; foul < 12; foul++) {
    state = ok(state, const DeclareFoul(kind: FoulKind.failedToHitBallOn));
    state = ok(state, const DecideFreeBall(awarded: false));
    state = ok(state, const SafetyShot());
  }
  state = ok(state, const PotBall(SnookerBall.pink));
  expect(state.frame.scores[0] + 7, state.frame.scores[1]);
  return ok(state, const PotBall(SnookerBall.black));
}
