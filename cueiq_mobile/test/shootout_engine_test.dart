import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cueiq_mobile/features/shootout/data/shootout_store.dart';
import 'package:cueiq_mobile/features/shootout/domain/shootout_game.dart';
import 'package:cueiq_mobile/features/statistics/domain/mode_statistics.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';

void main() {
  final start = DateTime.utc(2026, 12, 1);
  ShootoutGame fresh({int? minutes}) => ShootoutEngine.start(
    id: 'shootout-1',
    createdBy: 'owner',
    bestOf: 3,
    durationMinutes: minutes,
    now: start,
    players: const [
      MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
      MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
    ],
  );

  group('Shootout configuration and clocks', () {
    test('supports timed presets, custom positive duration, and unlimited', () {
      expect(ShootoutEngine.presets, [15, 20, 30]);
      expect(ShootoutEngine.validDuration(null), isTrue);
      expect(ShootoutEngine.validDuration(1), isTrue);
      expect(ShootoutEngine.validDuration(0), isFalse);
      expect(ShootoutEngine.validDuration(-1), isFalse);
      expect(fresh(minutes: 20).durationMinutes, 20);
      expect(fresh().durationMinutes, isNull);
      expect(() => fresh(minutes: 0), throwsArgumentError);
    });

    test(
      'each legal pot resets a 15-second clock while the break continues',
      () {
        final game = fresh(minutes: 15);
        expect(ShootoutEngine.remainingShotSeconds(game, start), 15);
        final potted = ShootoutEngine.commit(
          game,
          const PotBall(SnookerBall.red),
          now: start.add(const Duration(seconds: 10)),
        );
        expect(potted.accepted, isTrue);
        expect(potted.game.match.state.frame.scores, [1, 0]);
        expect(potted.game.match.state.frame.striker, 0);
        expect(
          potted.game.shotStartedAt,
          start.add(const Duration(seconds: 10)),
        );
        expect(
          ShootoutEngine.remainingShotSeconds(
            potted.game,
            start.add(const Duration(seconds: 10)),
          ),
          15,
        );

        final colour = ShootoutEngine.commit(
          potted.game,
          const PotBall(SnookerBall.yellow),
          now: start.add(const Duration(seconds: 20)),
        );
        expect(colour.accepted, isTrue);
        expect(colour.game.match.state.frame.striker, 0);
        expect(colour.game.match.state.frame.scores, [3, 0]);
        expect(
          colour.game.shotStartedAt,
          start.add(const Duration(seconds: 20)),
        );
        expect(
          ShootoutEngine.remainingShotSeconds(
            colour.game,
            start.add(const Duration(seconds: 20)),
          ),
          15,
        );
      },
    );

    test('final clearance advances after each first pot in Shootout', () {
      var game = fresh(minutes: 15);
      for (var red = 0; red < 15; red++) {
        game = ShootoutEngine.commit(
          game,
          const PotBall(SnookerBall.red),
          now: start,
        ).game;
        game = ShootoutEngine.commit(
          game,
          const PotBall(SnookerBall.yellow),
          now: start,
        ).game;
      }
      for (var index = 0; index < colourSequence.length; index++) {
        final ball = colourSequence[index];
        expect(game.match.state.frame.nextColourIndex, index);
        final before = game.match.state.frame.scores[0];
        final eventCount = game.match.events.length;
        final result = ShootoutEngine.commit(game, PotBall(ball), now: start);
        expect(result.accepted, isTrue);
        game = result.game;
        expect(game.match.events.length, eventCount + 1);
        if (index < colourSequence.length - 1) {
          expect(game.match.state.frame.scores[0] - before, ball.points);
          expect(game.match.state.frame.nextColourIndex, index + 1);
        }
      }
    });

    test('escape-only ends the visit; a pot escape keeps the shooter', () {
      final timed = fresh(minutes: 15);
      final snookered = ShootoutEngine.commit(
        timed,
        const MarkSnookerLaid(),
        now: start.add(const Duration(seconds: 1)),
      );
      expect(snookered.accepted, isTrue);
      expect(snookered.game.match.state.frame.striker, 1);
      expect(snookered.game.match.state.frame.snookerInPlay, isTrue);

      final escaped = ShootoutEngine.commit(
        snookered.game,
        const RecordEscapeAttempt(successful: true),
        now: start.add(const Duration(seconds: 2)),
      );
      expect(escaped.accepted, isTrue);
      expect(escaped.game.match.state.frame.striker, 0);
      expect(escaped.game.match.state.frame.snookerInPlay, isFalse);
      expect(escaped.game.shotStartedAt, start.add(const Duration(seconds: 2)));
      expect(escaped.game.match.startedAt, start);

      final unlimited = fresh();
      final unlimitedSnookered = ShootoutEngine.commit(
        unlimited,
        const MarkSnookerLaid(),
        now: start.add(const Duration(seconds: 1)),
      );
      final pottedEscape = ShootoutEngine.commit(
        unlimitedSnookered.game,
        const PotBall(SnookerBall.red),
        now: start.add(const Duration(seconds: 2)),
      );
      expect(pottedEscape.accepted, isTrue);
      expect(pottedEscape.game.match.state.frame.striker, 1);
      expect(pottedEscape.game.match.state.frame.snookerInPlay, isFalse);
      expect(pottedEscape.game.match.state.frame.scores, [0, 1]);
    });

    test(
      'a multi-red legal shot starts a fresh clock and survives recovery',
      () {
        final potted = ShootoutEngine.commit(
          fresh(),
          const PotMultipleReds([
            PotAnnotation.intentional,
            PotAnnotation.fluke,
          ]),
          now: start.add(const Duration(seconds: 8)),
        );
        expect(potted.accepted, isTrue);
        expect(potted.game.match.state.frame.striker, 0);
        expect(
          potted.game.shotStartedAt,
          start.add(const Duration(seconds: 8)),
        );
        final recovered = ShootoutGame.fromMetadata(
          potted.game.match,
          potted.game.metadataJson(),
        );
        expect(recovered.shotStartedAt, potted.game.shotStartedAt);
        expect(
          MatchBook.replay(
            recovered.match.bestOf,
            recovered.match.events,
          ).frame.scores,
          [2, 0],
        );
      },
    );

    test('miss resets shot clock when the next visit becomes active', () {
      final step = ShootoutEngine.commit(
        fresh(),
        const MissedPot(),
        now: start.add(const Duration(seconds: 6)),
      );
      expect(step.game.match.state.frame.striker, 1);
      expect(step.game.shotStartedAt, start.add(const Duration(seconds: 6)));
      expect(
        ShootoutEngine.remainingShotSeconds(
          step.game,
          start.add(const Duration(seconds: 6)),
        ),
        15,
      );
    });

    test('uses Standard Snooker foul values and preserves best-of frame completion', () {
      final foul = ShootoutEngine.commit(
        fresh(),
        const DeclareFoul(kind: FoulKind.failedToHitBallOn),
        now: start.add(const Duration(seconds: 2)),
      );
      expect(foul.accepted, isTrue);
      expect(foul.game.match.state.frame.scores, [0, 4]);
      expect(foul.game.match.state.frame.striker, 1);

      final frame = ShootoutEngine.commit(
        fresh(),
        const ConcedeFrame(slot: 0),
        now: start.add(const Duration(seconds: 4)),
      );
      expect(frame.accepted, isTrue);
      expect(frame.game.match.state.frameNumber, 2);
      expect(frame.game.match.state.framesWon, [0, 1]);
      expect(frame.game.shotStartedAt, start.add(const Duration(seconds: 4)));
      expect(frame.game.auditEvents.single.type, 'frame_completed');
    });

    test('timeout is a distinct audit event, ends visit without points, then transitions for three seconds', () {
      final expired = ShootoutEngine.reconcile(
        fresh(),
        start.add(const Duration(seconds: 15)),
      ).game;
      expect(expired.match.events, hasLength(1));
      expect(expired.match.events.single.action, isA<MissedPot>());
      expect(expired.timeoutEventIds, {expired.match.events.single.id});
      expect(expired.auditEvents.single.type, 'timeout');
      expect(expired.match.state.frame.scores, [0, 0]);
      expect(expired.match.state.frame.striker, 1);
      expect(expired.transitionUntil, start.add(const Duration(seconds: 18)));
      expect(expired.shotStartedAt, isNull);
      expect(
        ShootoutEngine.remainingShotSeconds(
          expired,
          start.add(const Duration(seconds: 15)),
        ),
        isNull,
      );
      final blocked = ShootoutEngine.commit(
        expired,
        const PotBall(SnookerBall.red),
        now: start.add(const Duration(seconds: 17)),
      );
      expect(blocked.accepted, isFalse);
      expect(blocked.game.match.events, hasLength(1));
      final next = ShootoutEngine.reconcile(
        expired,
        start.add(const Duration(seconds: 18)),
      ).game;
      expect(next.transitionUntil, isNull);
      expect(next.shotStartedAt, start.add(const Duration(seconds: 18)));
      expect(
        ShootoutEngine.remainingShotSeconds(
          next,
          start.add(const Duration(seconds: 18)),
        ),
        15,
      );
    });

    test('overall deadline wins over a shot expiry and freezes the score immediately', () {
      var game = fresh(minutes: 1);
      game = ShootoutEngine.commit(
        game,
        const MissedPot(),
        now: start.add(const Duration(seconds: 50)),
      ).game;
      final potted = ShootoutEngine.commit(
        game,
        const PotBall(SnookerBall.red),
        now: start.add(const Duration(seconds: 59)),
      );
      game = potted.game;
      final ended = ShootoutEngine.reconcile(
        game,
        start.add(const Duration(minutes: 1)),
      ).game;
      expect(ended.isComplete, isTrue);
      expect(ended.completionReason, 'overall_timeout');
      expect(ended.auditEvents.last.type, 'overall_expired');
      expect(ended.completedAt, start.add(const Duration(minutes: 1)));
      expect(ended.match.state.frame.scores, [0, 1]);
      expect(ended.match.events, hasLength(game.match.events.length));
      final after = ShootoutEngine.commit(
        ended,
        const PotBall(SnookerBall.yellow),
        now: start.add(const Duration(minutes: 1, seconds: 1)),
      );
      expect(after.accepted, isFalse);
      expect(after.game.match.state.frame.scores, [0, 1]);
    });

    test('deadline ends during transition without adding a second timeout', () {
      final timed = ShootoutEngine.start(
        id: 'short',
        createdBy: 'owner',
        bestOf: 3,
        durationMinutes: 1,
        now: start,
        players: fresh().match.players,
      );
      final transitioned = ShootoutEngine.reconcile(
        timed,
        start.add(const Duration(seconds: 15)),
      ).game;
      final ended = ShootoutEngine.reconcile(
        transitioned,
        start.add(const Duration(minutes: 1)),
      ).game;
      expect(ended.isComplete, isTrue);
      expect(ended.match.events, hasLength(1));
      expect(ended.transitionUntil, isNull);
    });

    test(
      'undo preserves the running shot deadline and cannot undo a timeout',
      () {
        final scored = ShootoutEngine.commit(
          fresh(),
          const PotBall(SnookerBall.red),
          now: start.add(const Duration(seconds: 2)),
        ).game;
        final undone = ShootoutEngine.undo(
          scored,
          now: start.add(const Duration(seconds: 10)),
        );
        expect(undone.accepted, isTrue);
        expect(
          undone.game.shotStartedAt,
          start.add(const Duration(seconds: 2)),
        );
        expect(
          ShootoutEngine.remainingShotSeconds(
            undone.game,
            start.add(const Duration(seconds: 10)),
          ),
          7,
        );
        final timedOut = ShootoutEngine.reconcile(
          fresh(),
          start.add(const Duration(seconds: 15)),
        ).game;
        final postTransition = ShootoutEngine.reconcile(
          timedOut,
          start.add(const Duration(seconds: 18)),
        ).game;
        final undoTimeout = ShootoutEngine.undo(
          postTransition,
          now: start.add(const Duration(seconds: 19)),
        );
        expect(undoTimeout.accepted, isFalse);
      },
    );
  });

  group('Shootout offline recovery', () {
    test('manual completed winner is counted correctly in Shootout stats', () {
      final started = ShootoutEngine.start(
        id: 'shootout-manual-result',
        createdBy: 'owner',
        bestOf: 3,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Winner',
            isGuest: false,
            userId: 'winner',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Opponent',
            isGuest: false,
            userId: 'opponent',
          ),
        ],
        now: start,
        durationMinutes: 15,
      );
      final scored = ShootoutEngine.commit(
        started,
        const PotBall(SnookerBall.red),
        now: start.add(const Duration(seconds: 1)),
      ).game;
      final completed = ShootoutEngine.finishManually(
        scored,
        start.add(const Duration(seconds: 2)),
      );

      expect(completed.match.state.matchWinner, isNull);
      expect(completed.resultWinnerSlot, 0);
      final winnerStats = ShootoutPersonalStatistics.fromGames(
        [completed],
        'user:winner',
      );
      final opponentStats = ShootoutPersonalStatistics.fromGames(
        [completed],
        'user:opponent',
      );
      expect(winnerStats.snooker.matchesWon, 1);
      expect(winnerStats.snooker.matchesLost, 0);
      expect(opponentStats.snooker.matchesWon, 0);
      expect(opponentStats.snooker.matchesLost, 1);
    });

    test('a tied manual Shootout result is recorded as a draw', () {
      final started = ShootoutEngine.start(
        id: 'shootout-manual-draw',
        createdBy: 'owner',
        bestOf: 3,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'A',
            isGuest: false,
            userId: 'a',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'B',
            isGuest: false,
            userId: 'b',
          ),
        ],
        now: start,
        durationMinutes: null,
      );
      final completed = ShootoutEngine.finishManually(
        started,
        start.add(const Duration(seconds: 1)),
      );

      expect(completed.resultWinnerSlot, isNull);
      final aStats = ShootoutPersonalStatistics.fromGames(
        [completed],
        'user:a',
      );
      final bStats = ShootoutPersonalStatistics.fromGames(
        [completed],
        'user:b',
      );
      expect(aStats.snooker.matchesPlayed, 1);
      expect(aStats.snooker.matchesWon, 0);
      expect(aStats.snooker.matchesLost, 0);
      expect(bStats.snooker.matchesWon, 0);
      expect(bStats.snooker.matchesLost, 0);
    });

    test(
      'recovers score, timer anchors, timeout audit and completed status',
      () async {
        final root = await Directory.systemTemp.createTemp(
          'potiq-shootout-test-',
        );
        addTearDown(() => root.delete(recursive: true));
        final store = ShootoutStore(root: root);
        final score = ShootoutEngine.commit(
          fresh(minutes: 20),
          const PotBall(SnookerBall.red),
          now: start.add(const Duration(seconds: 3)),
        ).game;
        await store.save(score);
        final restored = (await store.load(score.match.id))!;
        expect(restored.match.state.frame.scores, [1, 0]);
        expect(restored.shotStartedAt, start.add(const Duration(seconds: 3)));
        expect(
          ShootoutEngine.remainingShotSeconds(
            restored,
            start.add(const Duration(seconds: 5)),
          ),
          13,
        );
        final timeout = ShootoutEngine.reconcile(
          restored,
          start.add(const Duration(seconds: 18)),
        ).game;
        await store.save(timeout);
        final restoredTimeout = (await store.load(timeout.match.id))!;
        expect(restoredTimeout.timeoutEventIds, timeout.timeoutEventIds);
        expect(
          restoredTimeout.transitionUntil,
          start.add(const Duration(seconds: 21)),
        );
        final complete = ShootoutEngine.finishManually(
          restoredTimeout,
          start.add(const Duration(seconds: 19)),
        );
        await store.save(complete);
        expect((await store.load(complete.match.id))!.isComplete, isTrue);
        await File('${root.path}/matches/${complete.match.id}.json')
            .writeAsString('{broken');
        expect((await store.load(complete.match.id))!.isComplete, isTrue);
      },
    );
  });
}
