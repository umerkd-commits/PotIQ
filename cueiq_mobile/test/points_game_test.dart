import 'dart:io';

import 'package:cueiq_mobile/features/points/data/points_store.dart';
import 'package:cueiq_mobile/features/points/domain/points_club_bill.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/points_test_random.dart';

void main() {
  test(
    'successful pot keeps visit and a miss rotates through active players',
    () {
      var match = _start();
      match = _accepted(
        PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
      ).state;
      expect(match.currentPlayer.id, 'a');
      expect(match.frameScores['a'], 1);
      expect(match.events.last.action, isA<PotBall>());
      final openingShot = match.openingShotEventId!;
      match = _accepted(
        PointsGameEngine.commit(match, MarkBreakOff(openingShot)),
      ).state;
      expect(match.breakOffMarked, isTrue);
      expect(match.events.last.playerId, 'a');

      match = _accepted(PointsGameEngine.commit(match, const MissedPot()))
          .state;
      expect(match.currentPlayer.id, 'b');
      match = _accepted(PointsGameEngine.commit(match, const MissedPot()))
          .state;
      expect(match.currentPlayer.id, 'c');
      expect(match.frameScores['a'], 1);
      expect(match.frameScores['b'], 0);
    },
  );

  test('ordinary foul reduces only the offender final frame score', () {
    final start = _start();
    final withPoints = _accepted(
      PointsGameEngine.commit(start, const PotBall(SnookerBall.red)),
    ).state;
    final match = _accepted(
      PointsGameEngine.commit(
        withPoints,
        const DeclareFoul(
          kind: FoulKind.failedToHitBallOn,
          automaticPenalty: 4,
          confirmedPenalty: 4,
          freeBallTaken: false,
        ),
      ),
    ).state;

    expect(match.currentPlayer.id, 'b');
    expect(match.frameScores, {'a': -3, 'b': 0, 'c': 0});
    expect(match.settlement.activePlayers.map((p) => p.balance), [0, 0, 0]);
    expect(match.events.last.details['automaticFoulValue'], 4);
    expect(match.events.last.details['confirmedFoulValue'], 4);
    expect(match.events.last.details['frameScoreChanges'], {'a': -4});
    expect(
      match.events.last.details.containsKey('unallocatedRecipient'),
      isFalse,
    );
  });

  test(
    'snookered player changes on a failed escape foul without double debit',
    () {
      var match = _accepted(
        PointsGameEngine.commit(_start(), const MarkSnookerLaid()),
      ).state;
      expect(match.currentPlayer.id, 'b');
      expect(match.table.snookerInPlay, isTrue);

      match = _accepted(
        PointsGameEngine.commit(
          match,
          const DeclareFoul(
            kind: FoulKind.failedToHitBallOn,
            escapeAttempt: true,
            confirmedPenalty: 4,
            freeBallTaken: false,
          ),
        ),
      ).state;

      expect(match.frameScores['b'], -4);
      expect(
        match.events.where((event) => event.action is DeclareFoul),
        hasLength(1),
      );
      expect(match.events.last.details['confirmedFoulValue'], 4);
      expect(match.table.snookerInPlay, isTrue);
      expect(
        PointsGameEngine.replayEvents(match).frameScores,
        match.frameScores,
      );
    },
  );

  test(
    'multiple red shot preserves per-red intentional and fluke annotations',
    () {
      var match = _accepted(
        PointsGameEngine.commit(
          _start(),
          const PotMultipleReds([
            PotAnnotation.intentional,
            PotAnnotation.fluke,
            PotAnnotation.fluke,
          ]),
        ),
      ).state;
      expect(match.table.reds, 12);
      expect(match.frameScores['a'], 3);
      expect(match.events.last.action, isA<PotMultipleReds>());
      expect((match.events.last.action! as PotMultipleReds).annotations, [
        PotAnnotation.intentional,
        PotAnnotation.fluke,
        PotAnnotation.fluke,
      ]);
      match = _accepted(PointsGameEngine.undo(match)).state;
      expect(match.frameScores['a'], 0);
      expect(match.table.reds, 15);
      expect(PointsGameEngine.replayEvents(match).table.reds, 15);
    },
  );

  test(
    'replay preserves original foul and debits giver for replay pot then miss',
    () {
      var match = _start();
      match = _accepted(
        PointsGameEngine.commit(
          match,
          const DeclareFoul(
            kind: FoulKind.failedToHitBallOn,
            andMiss: true,
            ballsPotted: [SnookerBall.red],
            automaticPenalty: 4,
            confirmedPenalty: 4,
            freeBallTaken: false,
          ),
        ),
      ).state;
      expect(match.table.pending, RefereeDecision.missResolution);
      match = _accepted(
        PointsGameEngine.commit(
          match,
          const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
        ),
      ).state;
      expect(match.events.last.type, 'foul_decision');
      expect(match.currentPlayer.id, 'a');
      expect(match.table.reds, 14);
      expect(match.replayGiverId, 'b');
      expect(match.replayPotterId, 'a');
      expect(match.frameScores['a'], -4);

      match = _accepted(
        PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
      ).state;
      expect(match.frameScores['a'], -4);
      expect(match.replayPotPoints, 1);
      match = _accepted(PointsGameEngine.commit(match, const MissedPot()))
          .state;
      expect(match.frameScores['b'], -1);
      expect(match.frameScores['a'], -4);
      expect(match.replayGiverId, isNull);

      final replayed = PointsGameEngine.replayEvents(match);
      expect(replayed.frameScores, match.frameScores);
      expect(replayed.table.reds, 13);
      expect(replayed.settlement.combinedBalance, 0);
    },
  );

  test('a replay foul credits its giver and undo restores replay state', () {
    var match = _accepted(
      PointsGameEngine.commit(
        _start(),
        const DeclareFoul(
          kind: FoulKind.failedToHitBallOn,
          andMiss: true,
          confirmedPenalty: 4,
          freeBallTaken: false,
        ),
      ),
    ).state;
    match = _accepted(
      PointsGameEngine.commit(
        match,
        const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
      ),
    ).state;
    match = _accepted(
      PointsGameEngine.commit(
        match,
        const DeclareFoul(
          kind: FoulKind.failedToHitBallOn,
          confirmedPenalty: 6,
          freeBallTaken: false,
        ),
      ),
    ).state;
    expect(match.frameScores['a'], -4);
    expect(match.frameScores['b'], 6);
    expect(match.events.last.details['replayFoul'], isTrue);
    expect(match.events.last.details['replayGiverId'], 'b');

    final undone = _accepted(PointsGameEngine.undo(match)).state;
    expect(undone.frameScores['b'], 0);
    expect(undone.replayGiverId, 'b');
    final reopened = PointsGameState.fromJson(undone.toJson());
    expect(PointsGameEngine.replayEvents(reopened).frameScores, {
      'a': -4,
      'b': 0,
      'c': 0,
    });
  });

  test(
    'rate changes, joins and departures are restricted to frame boundaries',
    () {
      final start = _start();
      expect(
        PointsGameEngine.changeRates(
          start,
          currencyCode: 'AED',
          minorUnitsPerPoint: 100,
          tDeductionPerPlayer: 2,
        ),
        isA<PointsGameRejected>(),
      );
      expect(
        PointsGameEngine.join(start, id: 'd', name: 'D'),
        isA<PointsGameRejected>(),
      );
      expect(
        PointsGameEngine.leave(start, playerId: 'c'),
        isA<PointsGameRejected>(),
      );
    },
  );

  test(
    'fixed randomized seats survive history, departure, and a later join',
    () {
      for (final count in [2, 12]) {
        final match = PointsGameState.start(
          id: 'seats-$count',
          createdBy: 'owner',
          players: [for (var i = 0; i < count; i++) ('p$i', 'P$i')],
          plannedFrames: 3,
          currencyCode: 'PKR',
          minorUnitsPerPoint: 2000,
          tDeductionPerPlayer: 0,
          seatRandom: PointsShuffleSeatRandom(),
        );
        expect(match.seatOrder, hasLength(count));
        expect(match.seatOrder.toSet(), hasLength(count));
        expect(match.currentPlayer.id, match.seatOrder.first);
        expect(
          PointsGameState.fromJson(match.toJson()).seatOrder,
          match.seatOrder,
        );
      }

      var match = _finishFrame(_start());
      final originalSeats = match.seatOrder;
      match = _accepted(PointsGameEngine.leave(match, playerId: 'b')).state;
      match = _accepted(PointsGameEngine.join(match, id: 'd', name: 'D')).state;
      expect(match.seatOrder, [...originalSeats, 'd']);
      expect(match.seatOrder[1], 'b'); // Leavers keep their original position.
      expect(match.seatNumbers['d'], match.seatNumbers['b']);
      expect(
        match.participants
            .where((participant) => participant.active)
            .map((participant) => match.seatNumbers[participant.id])
            .toSet(),
        hasLength(3),
      );
      expect(
        match.participants.singleWhere((p) => p.id == 'b').active,
        isFalse,
      );

      match = _accepted(PointsGameEngine.startNextFrame(match)).state;
      expect(match.currentPlayer.id, 'a'); // Previous frame's highest scorer.
      expect(match.seatOrder, [...originalSeats, 'd']);
      expect(PointsGameEngine.replayEvents(match).seatOrder, match.seatOrder);
    },
  );

  test('opening order is randomized once and reused by reload and replay', () {
    for (var count = 2; count <= 12; count++) {
      final random = PointsCountingSeatRandom();
      final inputOrder = [for (var i = 0; i < count; i++) 'p$i'];
      final match = PointsGameState.start(
        id: 'single-shuffle-$count',
        createdBy: 'owner',
        players: [for (final id in inputOrder) (id, id)],
        plannedFrames: 3,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 2000,
        tDeductionPerPlayer: 0,
        seatRandom: random,
      );
      expect(random.nextIntCalls, count - 1);
      expect(match.seatOrder.toSet(), hasLength(count));
      expect(match.seatOrder, isNot(inputOrder));

      final scored = _accepted(
        PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
      ).state;
      final reopened = PointsGameState.fromJson(scored.toJson());
      final replayed = PointsGameEngine.replayEvents(reopened);
      expect(reopened.seatOrder, match.seatOrder);
      expect(replayed.seatOrder, match.seatOrder);
      expect(reopened.seatNumbers, match.seatNumbers);
      expect(random.nextIntCalls, count - 1);

      final legacyJson = Map<String, Object?>.from(match.toJson())
        ..remove('seatNumbers');
      expect(PointsGameState.fromJson(legacyJson).seatOrder, match.seatOrder);
    }
  });

  test('physical shot timing persists through reload, undo, and replay', () {
    final startedAt = DateTime.utc(2026, 12, 7, 10);
    var match = PointsGameState.start(
      id: 'timed-points',
      createdBy: 'a',
      players: const [('a', 'A'), ('b', 'B')],
      plannedFrames: 2,
      currencyCode: 'AED',
      minorUnitsPerPoint: 100,
      tDeductionPerPlayer: 0,
      now: startedAt,
      seatRandom: PointsKeepSeatOrderRandom(),
    );
    final firstShotAt = startedAt.add(const Duration(seconds: 9));
    match = _accepted(
      PointsGameEngine.commit(
        match,
        const PotBall(SnookerBall.red),
        eventId: 'timed-red',
        now: firstShotAt,
        shotDurationMs: 9000,
      ),
    ).state;
    final secondShotAt = firstShotAt.add(const Duration(seconds: 4));
    match = _accepted(
      PointsGameEngine.commit(
        match,
        const SafetyShot(),
        eventId: 'timed-safety',
        now: secondShotAt,
        shotDurationMs: 4000,
      ),
    ).state;

    expect(match.events.map((event) => event.shotDurationMs).toList(), [
      9000,
      4000,
    ]);
    final restored = PointsGameState.fromJson(match.toJson());
    expect(restored.events.last.shotDurationMs, 4000);
    expect(
      PointsGameEngine.replayEvents(restored).events
          .map((event) => event.shotDurationMs)
          .toList(),
      [9000, 4000],
    );

    final undone = _accepted(
      PointsGameEngine.undo(
        restored,
        eventId: 'undo-timed-safety',
        now: secondShotAt.add(const Duration(seconds: 1)),
      ),
    ).state;
    final replayedUndo = PointsGameEngine.replayEvents(undone);
    expect(
      replayedUndo.events
          .firstWhere((event) => event.id == 'timed-red')
          .shotDurationMs,
      9000,
    );
    expect(
      replayedUndo.events
          .firstWhere((event) => event.id == 'timed-safety')
          .shotDurationMs,
      4000,
    );
    expect(
      replayedUndo.events.lastWhere((event) => event.isUndo).shotDurationMs,
      isNull,
    );

    expect(
      PointsGameEngine.commit(
        match,
        const SetFlukeMarker(true),
        shotDurationMs: 1000,
      ),
      isA<PointsGameRejected>(),
    );
    expect(
      PointsGameEngine.commit(
        match,
        const PotBall(SnookerBall.red),
        shotDurationMs: -1,
      ),
      isA<PointsGameRejected>(),
    );
    expect(() => restored.seatOrder.add('mutated'), throwsUnsupportedError);
  });

  test(
    'a full roster reuses a vacant seat without renumbering active players',
    () {
      final match = PointsGameState.start(
        id: 'full-roster-seat-reuse',
        createdBy: 'owner',
        players: [for (var i = 0; i < 12; i++) ('p$i', 'P$i')],
        plannedFrames: 2,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 2000,
        tDeductionPerPlayer: 0,
        seatRandom: PointsKeepSeatOrderRandom(),
      );
      final boundary = _finishFrame(match);
      final leaverId = boundary.seatOrder[6];
      final vacatedSeat = boundary.seatNumbers[leaverId];
      final unchangedSeats = {
        for (final participant in boundary.participants)
          if (participant.id != leaverId)
            participant.id: boundary.seatNumbers[participant.id],
      };
      final departed = _accepted(
        PointsGameEngine.leave(boundary, playerId: leaverId),
      ).state;
      final joined = _accepted(
        PointsGameEngine.join(departed, id: 'replacement', name: 'Replacement'),
      ).state;

      expect(joined.seatNumbers['replacement'], vacatedSeat);
      for (final entry in unchangedSeats.entries) {
        expect(joined.seatNumbers[entry.key], entry.value);
      }
      expect(
        joined.participants
            .where((participant) => participant.active)
            .map((participant) => joined.seatNumbers[participant.id])
            .toSet(),
        hasLength(12),
      );
      final legacyJoined = Map<String, Object?>.from(joined.toJson())
        ..remove('seatNumbers');
      final restoredLegacy = PointsGameState.fromJson(legacyJoined);
      expect(
        restoredLegacy.participants
            .where((participant) => participant.active)
            .map((participant) => restoredLegacy.seatNumbers[participant.id])
            .toSet(),
        hasLength(12),
      );
    },
  );

  test('previous frame leader opens even when old rotation would choose another player', () {
    var match = _start();
    match = _accepted(PointsGameEngine.commit(match, const MissedPot())).state;
    match = _accepted(PointsGameEngine.commit(match, const MissedPot())).state;
    match = _finishFrame(match); // Player c now scores the frame high.
    expect(match.settlement.activePlayers.first.id, 'c');
    final nextFrame = _accepted(PointsGameEngine.startNextFrame(match)).state;
    expect(nextFrame.currentPlayer.id, 'c');
    expect(nextFrame.seatOrder, ['a', 'b', 'c']);
  });

  test(
    'Points final clearance records one pot and advances on first input',
    () {
      var match = _start();
      for (var red = 0; red < 15; red++) {
        match = _accepted(
          PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
        ).state;
        match = _accepted(
          PointsGameEngine.commit(match, const PotBall(SnookerBall.yellow)),
        ).state;
      }
      expect(match.table.nextColourIndex, 0);
      for (var index = 0; index < colourSequence.length; index++) {
        final ball = colourSequence[index];
        final playerId = match.currentPlayer.id;
        final before = match.frameScores[playerId]!;
        final eventCount = match.events.length;
        match = _accepted(PointsGameEngine.commit(match, PotBall(ball))).state;
        expect(match.events.length, eventCount + 1);
        if (index < colourSequence.length - 1) {
          expect(match.frameScores[playerId]! - before, ball.points);
          expect(match.table.nextColourIndex, index + 1);
          expect(match.currentPlayer.id, playerId);
        }
      }
      expect(match.frameBoundary, isTrue);
    },
  );

  test('a complete multi-player frame settles, retains frame rates, then allows roster changes', () {
    var match = _start();
    for (var red = 0; red < 15; red++) {
      match = _accepted(
        PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
      ).state;
      match = _accepted(
        PointsGameEngine.commit(match, const PotBall(SnookerBall.yellow)),
      ).state;
    }
    for (final colour in const [
      SnookerBall.yellow,
      SnookerBall.green,
      SnookerBall.brown,
      SnookerBall.blue,
      SnookerBall.pink,
      SnookerBall.black,
    ]) {
      match = _accepted(PointsGameEngine.commit(match, PotBall(colour))).state;
    }
    expect(match.frameBoundary, isTrue);
    expect(match.settlement.history, hasLength(1));
    expect(match.settlement.history.single.currencyCode, 'PKR');
    expect(match.settlement.history.single.tDeductionPerPlayer, 0);
    expect(match.settlement.combinedBalance, 0);
    expect(
      PointsGameEngine.endMatch(
        match,
        clubBillMinorUnits: 1000,
        currencyCode: 'AED',
      ),
      isA<PointsGameRejected>(),
    );

    expect(
      PointsGameEngine.changeRates(
        match,
        currencyCode: 'AED',
        minorUnitsPerPoint: 100,
        tDeductionPerPlayer: 2,
      ),
      isA<PointsGameRejected>(),
    );

    match = _accepted(
      PointsGameEngine.changeRates(
        match,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 100,
        tDeductionPerPlayer: 2,
      ),
    ).state;
    expect(match.hasChangedTableBankRate, isTrue);
    expect(
      PointsGameEngine.changeRates(
        match,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 150,
        tDeductionPerPlayer: 3,
      ),
      isA<PointsGameRejected>(),
    );
    // Monetary point value remains independently configurable at boundaries.
    match = _accepted(
      PointsGameEngine.changeRates(
        match,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 150,
        tDeductionPerPlayer: 2,
      ),
    ).state;
    match = _accepted(PointsGameEngine.leave(match, playerId: 'c')).state;
    expect(match.departures.single.playerId, 'c');
    expect(match.moneyTotalsByCurrency['PKR']!['c'], 0);
    expect(
      match.moneyTotalsByCurrency['PKR']!['_departed_settlements'],
      match.departures.single.moneyByCurrency['PKR'],
    );
    expect(match.participants.where((p) => p.id == 'c').single.active, isFalse);
    final clubBillBalances = <String, int>{
      for (final player in match.settlement.activePlayers)
        player.id: match.moneyTotalsByCurrency['PKR']?[player.id] ?? 0,
    };
    expect(clubBillBalances.keys, isNot(contains('c')));
    match = _accepted(PointsGameEngine.join(match, id: 'd', name: 'D')).state;
    match = _accepted(PointsGameEngine.startNextFrame(match)).state;
    expect(match.currentPlayer.id, isNot('c'));
    expect(match.currencyCode, 'PKR');
    expect(match.tDeductionPerPlayer, 2);
    expect(match.settlement.activePlayers.map((p) => p.id), contains('d'));
    expect(match.settlement.combinedBalance, 0);
  });

  test(
    'match snapshots restore live table, history and event ordering',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'potiq-points-game-',
      );
      try {
        final store = PointsMatchStore(root: directory);
        var match = _start();
        match = _accepted(
          PointsGameEngine.commit(match, const SetFlukeMarker(true)),
        ).state;
        await store.save(match);
        match = _accepted(
          PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
        ).state;
        await store.save(match);
        await File('${directory.path}/matches/${match.id}.json')
            .writeAsString('{damaged');
        final reopened = await store.load(match.id);
        expect(reopened!.events, hasLength(1));
        expect(reopened.table.flukeArmed, isTrue);
        expect(reopened.frameScores['a'], 0);
        expect(
          PointsGameEngine.replayEvents(reopened).table.flukeArmed,
          isTrue,
        );
      } finally {
        await directory.delete(recursive: true);
      }
    },
  );

  test('club bill discounts equally and reconciles the amount owed', () {
    final result = const PointsClubBillAllocator().allocate(
      const PointsClubBillInput(
        currencyCode: 'AED',
        billMinorUnits: 45000,
        playerMoneyBalances: {'a': -10000, 'b': -20000, 'c': -30000},
      ),
    );
    expect(result, isA<PointsClubBillAllocationComplete>());
    final allocation = result as PointsClubBillAllocationComplete;
    expect(allocation.amountDueByPlayer, {'a': 5000, 'b': 15000, 'c': 25000});
    expect(allocation.totalDiscount, 15000);
    expect(allocation.playerDetails['a']!.originalDeficit, 10000);
    expect(allocation.playerDetails['a']!.discount, 5000);
    expect(allocation.amountDueByPlayer.values.reduce((a, b) => a + b), 45000);
  });

  test('club bill caps discounts and redistributes remaining discount', () {
    final allocation = PointsClubBillAllocator().allocate(
      const PointsClubBillInput(
        currencyCode: 'AED',
        billMinorUnits: 1000,
        playerMoneyBalances: {
          'a': -1000,
          'b': -10000,
          'c': -10000,
          'winner': 50000,
          'zero': 0,
        },
      ),
    ) as PointsClubBillAllocationComplete;
    expect(allocation.totalDiscount, 20000);
    expect(allocation.creditsApplied, 0);
    expect(allocation.playerDetails['a']!.discount, 1000);
    expect(allocation.amountDueByPlayer, {'a': 0, 'b': 500, 'c': 500});
    expect(allocation.payableByPlayer, {'b': 500, 'c': 500});
    expect(allocation.amountDueByPlayer.keys, isNot(contains('winner')));
    expect(allocation.amountDueByPlayer.keys, isNot(contains('zero')));
  });

  test('approved two-player example caps A at zero and redistributes to B', () {
    final allocation = PointsClubBillAllocator().allocate(
      const PointsClubBillInput(
        currencyCode: 'AED',
        billMinorUnits: 400,
        playerMoneyBalances: {'a': -100, 'b': -700, 'positive': 5000},
      ),
    ) as PointsClubBillAllocationComplete;

    expect(allocation.amountDueByPlayer, {'a': 0, 'b': 400});
    expect(allocation.payableByPlayer, {'b': 400});
    expect(allocation.totalDiscount, 400);
    expect(allocation.creditsApplied, 0);
  });

  test(
    'bill above the negative pool is disclosed without charging creditors',
    () {
      final allocation = PointsClubBillAllocator().allocate(
        const PointsClubBillInput(
          currencyCode: 'AED',
          billMinorUnits: 900,
          playerMoneyBalances: {
            'a': -200,
            'b': -500,
            'winner': 10000,
            'zero': 0,
          },
        ),
      ) as PointsClubBillAllocationComplete;

      expect(allocation.totalDeficits, 700);
      expect(allocation.totalShortfall, 200);
      expect(allocation.amountDueByPlayer, {'a': 200, 'b': 500});
      expect(allocation.payableByPlayer, {'a': 200, 'b': 500});
      expect(
        allocation.playerDetails.values.every((row) => row.shortfall == 0),
        isTrue,
      );
      expect(allocation.payableByPlayer.keys, isNot(contains('winner')));
      expect(allocation.payableByPlayer.keys, isNot(contains('zero')));
    },
  );

  test('no negative players receive no fallback bill allocation', () {
    final allocation = PointsClubBillAllocator().allocate(
      const PointsClubBillInput(
        currencyCode: 'AED',
        billMinorUnits: 900,
        playerMoneyBalances: {'winner': 10000, 'zero': 0},
      ),
    );

    expect(allocation, isA<PointsClubBillAllocationPending>());
    expect(
      (allocation as PointsClubBillAllocationPending).reason,
      contains('invariant violation'),
    );
  });

  test('final bill allocation persists, replays, undoes, and leaves history intact', () async {
    final directory = await Directory.systemTemp.createTemp(
      'potiq-points-bill-',
    );
    try {
      final store = PointsMatchStore(root: directory);
      final frame = _finishFrame(_start());
      final historyBalances = frame.moneyTotalsByCurrency;
      final ended = _accepted(
        PointsGameEngine.endMatch(
          frame,
          clubBillMinorUnits: 1000,
          currencyCode: 'PKR',
        ),
      ).state;
      expect(ended.clubBillAllocation, isA<PointsClubBillAllocationComplete>());
      final allocation =
          ended.clubBillAllocation! as PointsClubBillAllocationComplete;
      expect(allocation.payableByPlayer, {'c': 1000});
      expect(ended.moneyTotalsByCurrency, historyBalances);
      expect(PointsGameEngine.replayEvents(ended).toJson(), ended.toJson());

      await store.save(ended);
      final reopened = await store.load(ended.id);
      expect(
        reopened!.clubBillAllocation?.toJson(),
        ended.clubBillAllocation?.toJson(),
      );
      expect(
        PointsGameEngine.replayEvents(reopened).clubBillAllocation?.toJson(),
        allocation.toJson(),
      );

      final undone = _accepted(PointsGameEngine.undo(reopened)).state;
      expect(undone.matchEnded, isFalse);
      expect(undone.clubBillMinorUnits, isNull);
      expect(undone.clubBillAllocation, isNull);
      expect(undone.moneyTotalsByCurrency, historyBalances);
      expect(
        PointsGameEngine.replayEvents(undone).moneyTotalsByCurrency,
        historyBalances,
      );
    } finally {
      await directory.delete(recursive: true);
    }
  });

  test('final club-bill allocation survives JSON round trip separately', () {
    final allocation = PointsClubBillAllocator().allocate(
      const PointsClubBillInput(
        currencyCode: 'AED',
        billMinorUnits: 400,
        playerMoneyBalances: {'a': -100, 'b': -700},
      ),
    ) as PointsClubBillAllocationComplete;

    final reopened = PointsClubBillAllocation.fromJson(allocation.toJson());
    expect(reopened, isA<PointsClubBillAllocationComplete>());
    final restored = reopened as PointsClubBillAllocationComplete;
    expect(restored.amountDueByPlayer, allocation.amountDueByPlayer);
    expect(restored.playerDetails['a']!.originalDeficit, 100);
    expect(restored.playerDetails['a']!.amountDue, 0);
    expect(restored.playerDetails['b']!.amountDue, 400);
  });

  test(
    'club bill ignores positive credits and does not allocate shortfall',
    () {
      final allocation = PointsClubBillAllocator().allocate(
        const PointsClubBillInput(
          currencyCode: 'AED',
          billMinorUnits: 45000,
          playerMoneyBalances: {
            'a': -10000,
            'b': -20000,
            'c': -30000,
            'credit': 10000,
          },
        ),
      ) as PointsClubBillAllocationComplete;
      expect(allocation.creditsApplied, 0);
      expect(allocation.amountDueByPlayer['a'], closeTo(5000, 1));
      expect(allocation.amountDueByPlayer['b'], 15000);
      expect(allocation.amountDueByPlayer['c'], closeTo(25000, 1));
      expect(
        allocation.amountDueByPlayer.values.reduce((a, b) => a + b),
        45000,
      );

      final shortfall = PointsClubBillAllocator().allocate(
        const PointsClubBillInput(
          currencyCode: 'AED',
          billMinorUnits: 75000,
          playerMoneyBalances: {'a': -10000, 'b': -20000, 'c': -30000},
        ),
      ) as PointsClubBillAllocationComplete;
      expect(shortfall.totalShortfall, 15000);
      expect(shortfall.amountDueByPlayer, {'a': 10000, 'b': 20000, 'c': 30000});
    },
  );
}

PointsGameState _finishFrame(PointsGameState state) {
  var match = state;
  for (var red = 0; red < 15; red++) {
    match = _accepted(
      PointsGameEngine.commit(match, const PotBall(SnookerBall.red)),
    ).state;
    match = _accepted(
      PointsGameEngine.commit(match, const PotBall(SnookerBall.yellow)),
    ).state;
  }
  for (final colour in const [
    SnookerBall.yellow,
    SnookerBall.green,
    SnookerBall.brown,
    SnookerBall.blue,
    SnookerBall.pink,
    SnookerBall.black,
  ]) {
    match = _accepted(PointsGameEngine.commit(match, PotBall(colour))).state;
  }
  return match;
}

PointsGameState _start() => PointsGameState.start(
  id: 'match',
  createdBy: 'owner',
  players: const [('a', 'A'), ('b', 'B'), ('c', 'C')],
  plannedFrames: 1,
  currencyCode: 'PKR',
  minorUnitsPerPoint: 2000,
  tDeductionPerPlayer: 0,
  now: DateTime.utc(2026),
  seatRandom: PointsKeepSeatOrderRandom(),
);

PointsGameAccepted _accepted(PointsGameResult result) {
  expect(result, isA<PointsGameAccepted>());
  return result as PointsGameAccepted;
}
