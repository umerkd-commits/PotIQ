import 'dart:io';
import 'dart:math';

import 'package:cueiq_mobile/features/century/data/century_store.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('starts with randomized fixed order and validates setup', () {
    final match = _start(random: Random(7));
    expect(match.turnOrder, hasLength(3));
    expect(match.turnOrder.toSet(), {'a', 'b', 'c'});
    expect(
      match.initialSnapshot['rulesVersion'],
      CenturyMatchState.rulesVersion,
    );
    expect(
      () => CenturyMatchState.start(
        id: 'bad',
        createdBy: 'a',
        players: const [(id: 'a', name: 'A', target: 10)],
        targetMode: CenturyTargetMode.common,
        commonTarget: 100,
        redInPlay: false,
      ),
      throwsArgumentError,
    );
    expect(
      () => CenturyMatchState.start(
        id: 'too-many',
        createdBy: 'a',
        players: [
          for (var i = 0; i < 11; i++) (id: 'p$i', name: 'P$i', target: 100),
        ],
        targetMode: CenturyTargetMode.common,
        commonTarget: 100,
        redInPlay: false,
      ),
      throwsArgumentError,
    );
  });

  test('colour pots continue visits and yellow requires recorded choice', () {
    var match = _start();
    match = _accept(match, const CenturyPot(CenturyBall.yellow));
    expect(match.currentVisitPoints, 2);
    expect(match.currentPlayer?.id, isNotNull);
    expect(match.pendingYellowDecision, isTrue);
    expect(
      CenturyEngine.apply(match, const CenturyMiss(), eventId: 'blocked'),
      isA<CenturyRejected>(),
    );
    match = _accept(match, const CenturyYellowDecision(respotColours: false));
    expect(match.coloursOnTable, hasLength(5));
    expect(match.coloursOnTable, isNot(contains(CenturyBall.yellow)));
    expect(match.coloursOnTable, contains(CenturyBall.blue));
    expect(match.currentVisitPoints, 2);
    expect(match.events.last.type, 'yellow_respot_decision');
    expect(match.events.last.actorId, match.events[0].actorId);
  });

  test(
    'miss rotates without score penalty and foul applies max four or ball',
    () {
      var match = _start();
      final offender = match.currentPlayer!.id;
      final next =
          match.turnOrder[(match.turnIndex + 1) % match.turnOrder.length];
      match = _accept(match, const CenturyMiss());
      expect(match.currentPlayer?.id, next);
      expect(match.playerById(offender)?.score, 0);
      match = _accept(
        match,
        const CenturyFoul(ballInvolved: CenturyBall.yellow),
      );
      expect(match.playerById(next)?.score, -4);
      final third = match.currentPlayer!.id;
      expect(third, isNot(next));
      match = _accept(
        match,
        const CenturyFoul(ballInvolved: CenturyBall.black),
      );
      expect(match.playerById(third)?.score, -7);
      expect(match.currentPlayer?.id, offender);
    },
  );

  test('red miss deducts ten; absent red has no red action', () {
    var match = _start(red: true);
    final player = match.currentPlayer!.id;
    match = _accept(match, const CenturyRedMiss());
    expect(match.playerById(player)?.score, -10);
    expect(match.redOnTable, isTrue);
    expect(match.currentPlayer?.id, isNot(player));
    final noRed = _start(red: false);
    expect(
      CenturyEngine.apply(noRed, const CenturyRedMiss(), eventId: 'x'),
      isA<CenturyRejected>(),
    );
    expect(
      CenturyEngine.apply(
        noRed,
        const CenturyPot(CenturyBall.red),
        eventId: 'y',
      ),
      isA<CenturyRejected>(),
    );
  });

  test('a successful red scores ten and keeps the same visit', () {
    var match = _start();
    final player = match.currentPlayer!.id;
    match = _accept(match, const CenturyPot(CenturyBall.red));
    expect(match.playerById(player)?.score, 10);
    expect(match.currentPlayer?.id, player);
    expect(match.redOnTable, isFalse);
    expect(
      CenturyEngine.apply(
        match,
        const CenturyPot(CenturyBall.red),
        eventId: 'second-red',
      ),
      isA<CenturyRejected>(),
    );
  });

  test('non-yellow colours return to their original spot after every pot', () {
    var match = _start();
    match = _accept(match, const CenturyPot(CenturyBall.blue));
    expect(match.currentPlayer?.id, match.turnOrder.first);
    expect(match.playerById(match.turnOrder.first)?.score, 5);
    expect(match.coloursOnTable, contains(CenturyBall.blue));
    match = _accept(match, const CenturyPot(CenturyBall.blue));
    expect(match.playerById(match.turnOrder.first)?.score, 10);
    expect(match.coloursOnTable, contains(CenturyBall.blue));
  });

  test(
    'last player remaining after other targets complete loses automatically',
    () {
      var match = CenturyMatchState.start(
        id: 'last-player',
        createdBy: 'a',
        players: const [
          (id: 'a', name: 'A', target: 2),
          (id: 'b', name: 'B', target: 100),
        ],
        targetMode: CenturyTargetMode.individual,
        redInPlay: false,
        random: Random(3),
      );
      final completingPlayer = match.currentPlayer!.id;
      final lastPlayer = match.turnOrder.firstWhere(
        (id) => id != completingPlayer,
      );
      match = _accept(match, const CenturyPot(CenturyBall.yellow));
      expect(match.matchEnded, isTrue);
      expect(match.loserId, lastPlayer);
      expect(match.events.last.type, 'target_reached_match_end');
      expect(match.pendingYellowDecision, isTrue);
      match = _accept(match, const CenturyYellowDecision(respotColours: false));
      expect(match.matchEnded, isTrue);
      expect(match.pendingYellowDecision, isFalse);
    },
  );

  test(
    'exact target removes player from future turns and overshoot is rejected',
    () {
      var match = _start(target: 2);
      final scorer = match.currentPlayer!.id;
      match = _accept(match, const CenturyPot(CenturyBall.yellow));
      expect(match.playerById(scorer)?.completed, isTrue);
      expect(match.currentPlayer?.id, isNot(scorer));
      match = _accept(match, const CenturyYellowDecision(respotColours: true));
      expect(match.coloursOnTable, hasLength(6));
      final rejection = CenturyEngine.apply(
        match,
        const CenturyPot(CenturyBall.green),
        eventId: 'overshoot',
      );
      expect(rejection, isA<CenturyRejected>());
    },
  );

  test('undo and replay restore score, table, turn and event ordering', () {
    var match = _start();
    match = _accept(match, const CenturyPot(CenturyBall.green));
    match = _accept(match, const CenturyMiss());
    expect(match.currentPlayer?.id, isNot(match.events.first.actorId));
    match = _accept(match, const CenturyUndo());
    expect(match.currentPlayer?.id, match.events.first.actorId);
    expect(match.playerById(match.events.first.actorId!)?.score, 3);
    expect(match.coloursOnTable, contains(CenturyBall.green));
    final replayed = CenturyEngine.replay(match);
    expect(replayed.currentPlayer?.id, match.currentPlayer?.id);
    expect(
      replayed.events.map((event) => event.id),
      match.events.map((event) => event.id),
    );
  });

  test(
    'event-entry shot timing survives undo, replay and local recovery',
    () async {
      final started = _start(id: 'timed-century');
      final start = started.createdAt;
      var match = started;
      for (final shot in [
        (const CenturyPot(CenturyBall.green), 8000, 8),
        (const CenturyMiss(), 2500, 11),
        (const CenturyRedMiss(), 2600, 14),
        (const CenturyFoul(ballInvolved: CenturyBall.blue), 3200, 17),
      ]) {
        final result = CenturyEngine.apply(
          match,
          shot.$1,
          eventId: 'timed-${match.events.length}',
          now: start.add(Duration(seconds: shot.$3)),
          shotDurationMs: shot.$2,
        );
        match = (result as CenturyAccepted).state;
      }

      expect(match.events.map((event) => event.shotDurationMs).toList(), [
        8000,
        2500,
        2600,
        3200,
      ]);
      final restored = CenturyMatchState.fromJson(match.toJson());
      expect(
        CenturyEngine.replay(restored).events
            .map((event) => event.shotDurationMs)
            .toList(),
        [8000, 2500, 2600, 3200],
      );
      final undone = _accept(restored, const CenturyUndo());
      final replayedUndo = CenturyEngine.replay(undone);
      expect(
        replayedUndo.effectiveEvents
            .map((event) => event.shotDurationMs)
            .toList(),
        [8000, 2500, 2600],
      );
      expect(replayedUndo.events.last.shotDurationMs, isNull);

      final root = await Directory.systemTemp.createTemp('timed-century-');
      addTearDown(() => root.delete(recursive: true));
      final store = CenturyStore(root: root);
      await store.save(undone);
      final recovered = await store.load(undone.id);
      expect(recovered!.events.map((event) => event.shotDurationMs).toList(), [
        8000,
        2500,
        2600,
        3200,
        null,
      ]);

      expect(
        CenturyEngine.apply(
          started,
          const CenturyYellowDecision(respotColours: true),
          eventId: 'invalid-timing-action',
          shotDurationMs: 1000,
        ),
        isA<CenturyRejected>(),
      );
      expect(
        CenturyEngine.apply(
          started,
          const CenturyPot(CenturyBall.green),
          eventId: 'negative-duration',
          shotDurationMs: -1,
        ),
        isA<CenturyRejected>(),
      );
    },
  );

  test(
    'local save recovers completed events as the authoritative projection',
    () async {
      final root = await Directory.systemTemp.createTemp('potiq-century-test-');
      addTearDown(() => root.delete(recursive: true));
      final store = CenturyStore(root: root);
      var match = _start(id: 'recover');
      match = _accept(match, const CenturyPot(CenturyBall.yellow));
      match = _accept(match, const CenturyYellowDecision(respotColours: false));
      match = _accept(match, const CenturyUndo());
      match = _accept(match, const CenturyUndo());
      await store.save(match);
      final restored = await store.load('recover');
      expect(restored, isNotNull);
      expect(
        restored!.events.map((event) => event.id),
        match.events.map((event) => event.id),
      );
      expect(restored.playerById(match.events.first.actorId!)?.score, 0);
      expect(restored.pendingYellowDecision, isFalse);
      expect(await store.loadAll(), hasLength(1));
    },
  );
}

CenturyMatchState _start({
  String id = 'test',
  int target = 100,
  bool red = true,
  Random? random,
}) => CenturyMatchState.start(
  id: id,
  createdBy: 'a',
  players: [
    (id: 'a', name: 'A', target: target),
    (id: 'b', name: 'B', target: target),
    (id: 'c', name: 'C', target: target),
  ],
  targetMode: CenturyTargetMode.common,
  commonTarget: target,
  redInPlay: red,
  now: DateTime.utc(2026),
  random: random ?? Random(4),
);

CenturyMatchState _accept(CenturyMatchState state, CenturyAction action) {
  final result = CenturyEngine.apply(
    state,
    action,
    eventId: 'event-${state.events.length}',
    now: DateTime.utc(2026, 1, 1, 0, 0, state.events.length),
  );
  if (result case CenturyAccepted(:final state)) return state;
  throw StateError((result as CenturyRejected).reason);
}
