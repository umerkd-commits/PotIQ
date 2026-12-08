import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/team_century/data/team_century_store.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';

void main() {
  group('Team Century', () {
    test(
      'supports only even player counts through eight and creates zipper order',
      () {
        for (final count in const [2, 4, 6, 8]) {
          final match = _start(count: count);
          expect(match.turnOrder, [
            for (var i = 0; i < count ~/ 2; i++) ...['a$i', 'b$i'],
          ]);
        }
        expect(() => _start(count: 3), throwsArgumentError);
        expect(() => _start(count: 5), throwsArgumentError);
        expect(
          () => TeamCenturyMatch.start(
            id: 'unequal',
            createdBy: 'owner',
            participants: const [
              (id: 'a', name: 'A', team: TeamCenturySide.a),
              (id: 'b', name: 'B', team: TeamCenturySide.a),
              (id: 'c', name: 'C', team: TeamCenturySide.a),
              (id: 'd', name: 'D', team: TeamCenturySide.b),
            ],
            teamAName: 'A',
            teamBName: 'B',
            target: 100,
            redInPlay: false,
          ),
          throwsArgumentError,
        );
      },
    );

    test('successful pots continue the same player and track individual contribution', () {
      var match = _start(count: 4);
      match = _apply(match, const TeamCenturyPot(CenturyBall.green));
      match = _apply(match, const TeamCenturyPot(CenturyBall.blue));
      expect(match.currentPlayer!.id, 'a0');
      expect(match.scoreFor(TeamCenturySide.a), 8);
      expect(match.playerById('a0')!.score, 8);
      expect(match.playerById('a0')!.pots[CenturyBall.green], 1);
      expect(match.playerById('a0')!.pots[CenturyBall.blue], 1);
    });

    test('miss rotates in fixed order without score change', () {
      var match = _start(count: 6);
      match = _apply(match, const TeamCenturyMiss());
      expect(match.currentPlayer!.id, 'b0');
      expect(match.scoreFor(TeamCenturySide.a), 0);
      expect(match.scoreFor(TeamCenturySide.b), 0);
    });

    test('foul applies max of four or involved ball and attributes it', () {
      var match = _start();
      match = _apply(
        match,
        const TeamCenturyFoul(ballInvolved: CenturyBall.blue),
      );
      expect(match.playerById('a0')!.score, -5);
      expect(match.playerById('a0')!.fouls, 1);
      expect(match.playerById('a0')!.deductions, 5);
      expect(match.currentPlayer!.id, 'b0');
      match = _apply(match, const TeamCenturyFoul());
      expect(match.playerById('b0')!.score, -4);
    });

    test('red miss deducts ten and leaves red available', () {
      var match = _start();
      match = _apply(match, const TeamCenturyRedMiss());
      expect(match.playerById('a0')!.score, -10);
      expect(match.redOnTable, isTrue);
      expect(match.currentPlayer!.id, 'b0');
    });

    test(
      'yellow choice persists table state and other colours remain respotted',
      () {
        var match = _start(target: 50);
        match = _apply(match, const TeamCenturyPot(CenturyBall.yellow));
        expect(match.pendingYellowDecision, isTrue);
        match = _apply(
          match,
          const TeamCenturyYellowDecision(respotColours: false),
        );
        expect(match.coloursOnTable, contains(CenturyBall.blue));
        expect(match.coloursOnTable, isNot(contains(CenturyBall.yellow)));
        expect(match.currentPlayer!.id, 'a0');
      },
    );

    test('target must be exact, winning pot ends immediately, overshoot is rejected', () {
      var match = _start(target: 5);
      match = _apply(match, const TeamCenturyPot(CenturyBall.blue));
      expect(match.winner, TeamCenturySide.a);
      expect(match.currentPlayer, isNull);
      expect(
        TeamCenturyEngine.apply(
          match,
          const TeamCenturyMiss(),
          eventId: 'blocked',
        ),
        isA<TeamCenturyRejected>(),
      );
      var overshoot = _start(target: 4);
      final rejected = TeamCenturyEngine.apply(
        overshoot,
        const TeamCenturyPot(CenturyBall.blue),
        eventId: 'overshoot',
      );
      expect(rejected, isA<TeamCenturyRejected>());
      expect(
        (rejected as TeamCenturyRejected).reason,
        contains('Record the foul'),
      );
      overshoot = _apply(
        overshoot,
        const TeamCenturyFoul(ballInvolved: CenturyBall.blue),
      );
      expect(overshoot.playerById('a0')!.score, -5);
    });

    test(
      'undo, replay and local recovery reproduce the same event projection',
      () async {
        var match = _start(count: 4, target: 5);
        match = _apply(match, const TeamCenturyPot(CenturyBall.blue));
        match = _apply(match, const TeamCenturyUndo());
        expect(match.winner, isNull);
        expect(match.scoreFor(TeamCenturySide.a), 0);
        final replayed = TeamCenturyEngine.replay(match);
        expect(replayed.turnIndex, match.turnIndex);
        expect(replayed.scoreFor(TeamCenturySide.a), 0);

        final root = await Directory.systemTemp.createTemp('team-century-test');
        try {
          final store = TeamCenturyStore(root: root);
          await store.save(match);
          final recovered = await store.load(match.id);
          expect(recovered!.events, hasLength(2));
          expect(recovered.winner, isNull);
          expect(recovered.scoreFor(TeamCenturySide.a), 0);
        } finally {
          await root.delete(recursive: true);
        }
      },
    );

    test(
      'event-entry shot timing survives undo, replay and local recovery',
      () async {
        final started = _start(count: 4);
        final start = started.createdAt;
        var match = started;
        for (final shot in [
          (const TeamCenturyPot(CenturyBall.green), 7000, 7),
          (const TeamCenturyMiss(), 1800, 9),
          (const TeamCenturyRedMiss(), 2100, 11),
          (const TeamCenturyFoul(ballInvolved: CenturyBall.blue), 2600, 14),
        ]) {
          final result = TeamCenturyEngine.apply(
            match,
            shot.$1,
            eventId: 'timed-${match.events.length}',
            now: start.add(Duration(seconds: shot.$3)),
            shotDurationMs: shot.$2,
          );
          match = (result as TeamCenturyAccepted).state;
        }

        expect(match.events.map((event) => event.shotDurationMs).toList(), [
          7000,
          1800,
          2100,
          2600,
        ]);
        final restored = TeamCenturyMatch.fromJson(match.toJson());
        expect(
          TeamCenturyEngine.replay(restored).events
              .map((event) => event.shotDurationMs)
              .toList(),
          [7000, 1800, 2100, 2600],
        );
        final undone = (TeamCenturyEngine.apply(
          restored,
          const TeamCenturyUndo(),
          eventId: 'undo-timing',
        ) as TeamCenturyAccepted).state;
        final replayedUndo = TeamCenturyEngine.replay(undone);
        expect(
          replayedUndo.effectiveEvents
              .map((event) => event.shotDurationMs)
              .toList(),
          [7000, 1800, 2100],
        );
        expect(replayedUndo.events.last.shotDurationMs, isNull);

        final root = await Directory.systemTemp.createTemp(
          'timed-team-century-',
        );
        try {
          final store = TeamCenturyStore(root: root);
          await store.save(undone);
          final recovered = await store.load(undone.id);
          expect(
            recovered!.events.map((event) => event.shotDurationMs).toList(),
            [7000, 1800, 2100, 2600, null],
          );
        } finally {
          await root.delete(recursive: true);
        }

        expect(
          TeamCenturyEngine.apply(
            started,
            const TeamCenturyYellowDecision(respotColours: true),
            eventId: 'invalid-timing-action',
            shotDurationMs: 1000,
          ),
          isA<TeamCenturyRejected>(),
        );
        expect(
          TeamCenturyEngine.apply(
            started,
            const TeamCenturyPot(CenturyBall.green),
            eventId: 'negative-duration',
            shotDurationMs: -1,
          ),
          isA<TeamCenturyRejected>(),
        );
      },
    );
  });
}

TeamCenturyMatch _start({int count = 2, int target = 100}) =>
    TeamCenturyMatch.start(
      id: 'match-$count-$target',
      createdBy: 'owner',
      participants: [
        for (var i = 0; i < count ~/ 2; i++) ...[
          (id: 'a$i', name: 'A$i', team: TeamCenturySide.a),
          (id: 'b$i', name: 'B$i', team: TeamCenturySide.b),
        ],
        if (count.isOdd) (id: 'extra', name: 'Extra', team: TeamCenturySide.a),
      ],
      teamAName: 'A',
      teamBName: 'B',
      target: target,
      redInPlay: true,
      now: DateTime.utc(2026),
    );

TeamCenturyMatch _apply(TeamCenturyMatch match, TeamCenturyAction action) {
  final result = TeamCenturyEngine.apply(
    match,
    action,
    eventId: 'e${match.events.length}',
  );
  if (result is TeamCenturyAccepted) return result.state;
  throw StateError((result as TeamCenturyRejected).reason);
}
