import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_table.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_v1_engine.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_v2_engine.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Quick scoring uses completed visits in V1 and per-pot attribution in V2',
    () {
      final v1Quick = const RecordQuickVisit(
        points: 20,
        tableState: QuickVisitTableState.redsRemain,
        redsRemaining: 10,
      );
      final v1 = DoublesV1Engine.apply(
        DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1),
        v1Quick,
      );
      final v2Start = DoublesMatch.start(mode: DoublesMode.v2, bestOf: 1);
      final v2Quick = DoublesTable.quickPotAction(
        v2Start.frame,
        SnookerBall.red,
      );
      final v2 = DoublesV2Engine.apply(v2Start, v2Quick);
      expect(v1, isA<DoublesApplyOk>());
      expect(v2, isA<DoublesApplyOk>());
      final v2After = (v2 as DoublesApplyOk).state;
      expect(v2After.frame.striker, 2);
      expect(v2After.frame.reds, 14);
      expect(v2After.frame.awaitingColour, isTrue);
      expect(v2After.contributions, [1, 0, 0, 0]);
      final falseBallAcknowledgement = DoublesV2Engine.apply(
        v2Start,
        const RecordQuickVisit(
          points: 1,
          pottedBall: SnookerBall.yellow,
          tableState: QuickVisitTableState.redsAwaitColour,
          redsRemaining: 14,
        ),
      );
      expect(falseBallAcknowledgement, isA<DoublesApplyRejected>());
    },
  );

  test(
    'final colour clearance advances on the first pot in both doubles modes',
    () {
      for (final mode in [DoublesMode.v1, DoublesMode.v2]) {
        var state = DoublesMatch.start(mode: mode, bestOf: 1);
        DoublesMatch apply(SnookerAction action) => ok(
          mode == DoublesMode.v1
              ? DoublesV1Engine.apply(state, action)
              : DoublesV2Engine.apply(state, action),
        );

        for (var red = 0; red < 15; red++) {
          state = apply(const PotBall(SnookerBall.red));
          state = apply(const PotBall(SnookerBall.yellow));
        }
        for (var index = 0; index < colourSequence.length; index++) {
          final ball = colourSequence[index];
          expect(state.frame.nextColourIndex, index);
          expect(DoublesTable.ballOnLabel(state.frame), ball.label);
          final before = state.frame.scores[0] + state.frame.scores[1];

          state = apply(PotBall(ball));

          expect(
            state.frame.scores[0] + state.frame.scores[1] - before,
            ball.points,
          );
          if (index < colourSequence.length - 1) {
            expect(state.frame.nextColourIndex, index + 1);
            expect(
              DoublesTable.ballOnLabel(state.frame),
              colourSequence[index + 1].label,
            );
          }
        }
      }
    },
  );

  test('V1 visits follow A1, B1, A2, B2 and a player keeps a break', () {
    var state = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 5);
    state = ok(DoublesV1Engine.apply(state, const PotBall(SnookerBall.red)));
    state = ok(DoublesV1Engine.apply(state, const PotBall(SnookerBall.black)));
    expect(state.frame.striker, 0);
    expect(state.frame.visitStarter, 0);
    expect(state.frame.scores, [8, 0]);
    expect(state.frame.currentBreak, 8);
    expect(state.contributions, [8, 0, 0, 0]);

    state = ok(DoublesV1Engine.apply(state, const MissedPot()));
    expect(state.frame.striker, 1);
    expect(DoublesRotation.role(state.frame.striker), 'B1');
    expect(state.breaks.single.playerSlot, 0);
    expect(state.breaks.single.points, 8);
    state = ok(DoublesV1Engine.apply(state, const SafetyShot()));
    expect(state.frame.striker, 2);
    expect(DoublesRotation.role(state.frame.striker), 'A2');
    state = ok(DoublesV1Engine.apply(state, const MissedPot()));
    expect(state.frame.striker, 3);
    expect(DoublesRotation.role(state.frame.striker), 'B2');
    state = ok(DoublesV1Engine.apply(state, const MissedPot()));
    expect(state.frame.striker, 0);
  });

  test(
    'tactical actions rotate a Doubles visit and escape foul scores once',
    () {
      final v1Start = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1);
      final laidV1 = ok(
        DoublesV1Engine.apply(v1Start, const MarkSnookerLaid()),
      );
      expect(laidV1.frame.striker, 1);
      expect(laidV1.frame.snookerInPlay, isTrue);
      final armedV1 = ok(
        DoublesV1Engine.apply(laidV1, const SetFlukeMarker(true)),
      );
      final escapedV1 = ok(
        DoublesV1Engine.apply(
          armedV1,
          const RecordEscapeAttempt(successful: true),
        ),
      );
      expect(escapedV1.frame.striker, 2);
      expect(escapedV1.frame.snookerInPlay, isFalse);
      expect(escapedV1.frame.flukeArmed, isFalse);

      final pottedWhileSnookeredV1 = ok(
        DoublesV1Engine.apply(laidV1, const PotBall(SnookerBall.red)),
      );
      expect(pottedWhileSnookeredV1.frame.striker, 1);
      expect(pottedWhileSnookeredV1.frame.snookerInPlay, isFalse);
      expect(pottedWhileSnookeredV1.frame.awaitingColour, isTrue);

      final v2Start = DoublesMatch.start(mode: DoublesMode.v2, bestOf: 1);
      final laidV2 = ok(
        DoublesV2Engine.apply(v2Start, const MarkSnookerLaid()),
      );
      final pottedWhileSnookeredV2 = ok(
        DoublesV2Engine.apply(laidV2, const PotBall(SnookerBall.red)),
      );
      expect(pottedWhileSnookeredV2.frame.striker, 3);
      expect(pottedWhileSnookeredV2.frame.snookerInPlay, isFalse);
      expect(pottedWhileSnookeredV2.frame.awaitingColour, isTrue);
      final failedV2 = ok(
        DoublesV2Engine.apply(
          laidV2,
          const DeclareFoul(
            kind: FoulKind.failedToHitBallOn,
            escapeAttempt: true,
          ),
        ),
      );
      expect(failedV2.frame.scores, [4, 0]);
      expect(failedV2.frame.striker, 2);
      expect(failedV2.frame.snookerInPlay, isTrue);
      expect(
        DoublesV2Engine.apply(
          v2Start,
          const DeclareFoul(
            kind: FoulKind.failedToHitBallOn,
            escapeAttempt: true,
          ),
        ),
        isA<DoublesApplyRejected>(),
      );
    },
  );

  test(
    'slots 0 and 2 score for Team A, and slots 1 and 3 score for Team B',
    () {
      expect(DoublesRotation.teamOf(0), 0);
      expect(DoublesRotation.teamOf(2), 0);
      expect(DoublesRotation.teamOf(1), 1);
      expect(DoublesRotation.teamOf(3), 1);
      expect(DoublesRotation.order, [0, 1, 2, 3]);

      var state = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 3);
      for (var slot = 0; slot < 4; slot++) {
        state = ok(
          DoublesV1Engine.apply(state, const PotBall(SnookerBall.red)),
        );
        state = ok(DoublesV1Engine.apply(state, const MissedPot()));
        expect(state.frame.striker, (slot + 1) % 4);
      }
      expect(DoublesTable.ballOnLabel(state.frame), 'Red');
      expect(state.frame.scores, [2, 2]);
      expect(state.contributions, [1, 1, 1, 1]);
      expect(state.breaks.map((entry) => entry.playerSlot), [0, 1, 2, 3]);

      state = ok(
        DoublesV1Engine.apply(
          state,
          const DeclareFoul(kind: FoulKind.failedToHitBallOn),
        ),
      );
      expect(state.frame.scores, [2, 6]);
      expect(state.contributions, [1, 1, 1, 1]);
      expect(state.frame.striker, 1);
    },
  );

  test('V2 teammates alternate after every pot and a miss brings in the next visit', () {
    var state = DoublesMatch.start(mode: DoublesMode.v2, bestOf: 3);
    state = ok(DoublesV2Engine.apply(state, const PotBall(SnookerBall.red)));
    expect(state.frame.striker, 2);
    expect(DoublesRotation.role(state.frame.striker), 'A2');
    expect(state.frame.visitStarter, 0);
    expect(state.breaks.single.points, 1);
    expect(state.breaks.single.playerSlot, 0);
    expect(state.frame.currentBreak, 0);

    state = ok(DoublesV2Engine.apply(state, const PotBall(SnookerBall.yellow)));
    expect(state.frame.striker, 0);
    expect(state.frame.scores, [3, 0]);
    expect(state.contributions, [1, 0, 2, 0]);
    expect(state.highestFor(2), 2);

    state = ok(DoublesV2Engine.apply(state, const MissedPot()));
    expect(state.frame.striker, 1);
    expect(DoublesRotation.role(state.frame.striker), 'B1');
    expect(state.frame.visitStarter, 1);
  });

  test('missed colours return both doubles modes to reds without changing rotation', () {
    for (final mode in DoublesMode.values) {
      final start = DoublesMatch.start(mode: mode, bestOf: 3);
      final firstPot = mode == DoublesMode.v1
          ? DoublesV1Engine.apply(start, const PotBall(SnookerBall.red))
          : DoublesV2Engine.apply(start, const PotBall(SnookerBall.red));
      final afterRed = ok(firstPot);
      final pottedColour = mode == DoublesMode.v1
          ? DoublesV1Engine.apply(afterRed, const PotBall(SnookerBall.yellow))
          : DoublesV2Engine.apply(afterRed, const PotBall(SnookerBall.yellow));
      final afterColour = ok(pottedColour);
      final missed = mode == DoublesMode.v1
          ? DoublesV1Engine.apply(afterColour, const MissedPot())
          : DoublesV2Engine.apply(afterColour, const MissedPot());
      final afterMiss = ok(missed);

      expect(DoublesTable.actualBallOn(afterMiss.frame), SnookerBall.red);
      expect(DoublesTable.ballOnLabel(afterMiss.frame), 'Red');
      expect(DoublesTable.canPot(afterMiss.frame, SnookerBall.red), isTrue);
      expect(DoublesTable.canPot(afterMiss.frame, SnookerBall.yellow), isFalse);
      expect(afterMiss.frame.striker, 1);
    }
  });

  test(
    'multiple reds are one physical shot and V2 rotates once after the shot',
    () {
      final start = DoublesMatch.start(mode: DoublesMode.v2, bestOf: 3);
      final after = ok(
        DoublesV2Engine.apply(
          start,
          const PotMultipleReds([
            PotAnnotation.fluke,
            PotAnnotation.intentional,
          ]),
        ),
      );
      expect(after.frame.scores, [2, 0]);
      expect(after.frame.contributions, [2, 0, 0, 0]);
      expect(after.frame.reds, 13);
      expect(after.frame.striker, 2);
      expect(after.frame.awaitingColour, isTrue);
    },
  );

  test('a rejected shot does not change the frame and a foul scores for the other team', () {
    final start = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1);
    final rejected = DoublesV1Engine.apply(
      start,
      const PotBall(SnookerBall.black),
    );
    expect(rejected, isA<DoublesApplyRejected>());
    expect((rejected as DoublesApplyRejected).reason, 'A red is on.');

    final fouled = ok(
      DoublesV1Engine.apply(
        start,
        const DeclareFoul(kind: FoulKind.failedToHitBallOn),
      ),
    );
    expect(fouled.frame.scores, [0, 4]);
    expect(fouled.contributions, [0, 0, 0, 0]);
    expect(fouled.frame.striker, 1);
    expect(DoublesRotation.teamOf(fouled.frame.striker), 1);
    expect(fouled.frame.pending, RefereeDecision.freeBall);
  });

  test('a free ball is not awarded while any colour can be nominated', () {
    var state = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1);
    state = ok(DoublesV1Engine.apply(state, const PotBall(SnookerBall.red)));
    state = ok(
      DoublesV1Engine.apply(
        state,
        const DeclareFoul(kind: FoulKind.inOff, cueBallOff: true),
      ),
    );
    expect(state.frame.pending, RefereeDecision.freeBall);
    final rejected = DoublesV1Engine.apply(
      state,
      const DecideFreeBall(awarded: true),
    );
    expect(rejected, isA<DoublesApplyRejected>());
    state = ok(
      DoublesV1Engine.apply(state, const DecideFreeBall(awarded: false)),
    );
    expect(state.frame.freeBall, isFalse);
  });

  test(
    'the losing team breaks the next frame without restarting the rotation',
    () {
      final start = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 9);
      final teamAConcedes = ok(
        DoublesV1Engine.apply(start, const ConcedeFrame(slot: 0)),
      );
      expect(teamAConcedes.frameNumber, 2);
      expect(teamAConcedes.framesWon, [0, 1]);
      expect(teamAConcedes.frame.breaker, 2);
      expect(DoublesRotation.role(teamAConcedes.frame.breaker), 'A2');

      final teamBConcedes = ok(
        DoublesV2Engine.apply(start, const ConcedeFrame(slot: 1)),
      );
      expect(teamBConcedes.frame.breaker, 1);
      expect(DoublesRotation.role(teamBConcedes.frame.breaker), 'B1');
      expect(teamBConcedes.framesWon, [1, 0]);
    },
  );

  test('re-spotted black, foul and miss, and stalemate follow the singles table rules', () {
    var tied = DoublesMatch.start(mode: DoublesMode.v2, bestOf: 3);
    tied = tied.copy(
      frame: tied.frame.copy(
        reds: 0,
        coloursPhase: true,
        nextColourIndex: 5,
        scores: const [10, 17],
      ),
    );
    tied = ok(DoublesV2Engine.apply(tied, const PotBall(SnookerBall.black)));
    expect(tied.frame.pending, RefereeDecision.respottedStriker);
    expect(tied.frame.scores, [17, 17]);
    tied = ok(DoublesV2Engine.apply(tied, const ChooseRespottedStriker(3)));
    expect(tied.frame.striker, 3);
    tied = ok(DoublesV2Engine.apply(tied, const MissedPot()));
    expect(tied.frame.striker, 0);

    var foulBlack = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 3);
    foulBlack = foulBlack.copy(
      frame: foulBlack.frame.copy(
        reds: 0,
        coloursPhase: true,
        nextColourIndex: 5,
        scores: const [17, 10],
      ),
    );
    foulBlack = ok(
      DoublesV1Engine.apply(
        foulBlack,
        const DeclareFoul(
          kind: FoulKind.ballOffTable,
          ballsPotted: [SnookerBall.black],
        ),
      ),
    );
    expect(foulBlack.frame.respottedBlack, isTrue);
    expect(foulBlack.frame.striker, 1);
    expect(foulBlack.frame.scores, [17, 17]);

    var miss = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1);
    miss = ok(
      DoublesV1Engine.apply(
        miss,
        const DeclareFoul(kind: FoulKind.failedToHitBallOn, andMiss: true),
      ),
    );
    expect(miss.frame.pending, RefereeDecision.missResolution);
    miss = ok(
      DoublesV1Engine.apply(
        miss,
        const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
      ),
    );
    expect(miss.frame.reds, 15);
    expect(miss.frame.striker, 0);
    expect(miss.frame.scores, [0, 4]);

    var stalled = DoublesMatch.start(mode: DoublesMode.v1, bestOf: 1);
    stalled = ok(
      DoublesV1Engine.apply(stalled, const PotBall(SnookerBall.red)),
    );
    stalled = ok(DoublesV1Engine.apply(stalled, const DeclareStalemate()));
    expect(stalled.frame.reds, 15);
    expect(stalled.frame.scores, [1, 0]);
    expect(stalled.frame.breaker, 0);
    expect(stalled.frame.contributions[0], 1);
  });

  test('match length allows 1 through 13 and rejects anything else', () {
    expect(
      DoublesMatch.start(mode: DoublesMode.v2, bestOf: 13).framesNeeded,
      7,
    );
    expect(
      () => DoublesMatch.start(mode: DoublesMode.v1, bestOf: 15),
      throwsArgumentError,
    );
  });
}

DoublesMatch ok(DoublesApplyResult result) {
  expect(result, isA<DoublesApplyOk>());
  return (result as DoublesApplyOk).state;
}
