import 'dart:io';

import 'package:cueiq_mobile/features/points/domain/points_settlement.dart';
import 'package:cueiq_mobile/features/points/data/points_store.dart';
import 'package:cueiq_mobile/features/points/presentation/points_balance_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('current frame calculation includes each player T deduction', () {
    final calculation = PointsFrameCalculation.calculate(
      previousPlayerOrder: const ['umair', 'umer', 'zaheer', 'usama'],
      frameScores: const {'umair': 28, 'umer': 27, 'zaheer': 14, 'usama': 12},
      tDeductionPerPlayer: 10,
    );

    expect(calculation.playerOrder, ['umair', 'umer', 'zaheer', 'usama']);
    expect(calculation.circularDifferences, {
      'umair': 1,
      'umer': 13,
      'zaheer': 2,
      'usama': -16,
    });
    expect(calculation.playerSettlement, {
      'umair': -9,
      'umer': 3,
      'zaheer': -8,
      'usama': -26,
    });
    expect(calculation.tableCredit, 40);
  });

  test('frame calculation ranks by score and preserves previous tie order', () {
    final calculation = PointsFrameCalculation.calculate(
      previousPlayerOrder: const ['b', 'a', 'c'],
      frameScores: const {'a': 10, 'b': 10, 'c': 1},
      tDeductionPerPlayer: 0,
    );

    expect(calculation.playerOrder, ['b', 'a', 'c']);
    expect(calculation.circularDifferences, {'b': 0, 'a': 9, 'c': -9});
  });

  test('circular differences include last player compared with first', () {
    final start = PointsSettlementState.start(
      players: [_player('A'), _player('B'), _player('C'), _player('D')],
    );

    final settled = _accepted(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 50, 'B': 40, 'C': 30, 'D': 20},
        tDeductionPerPlayer: 0,
      ),
    );

    expect(settled.history.single.circularDifferences, {
      'A': 10,
      'B': 10,
      'C': 10,
      'D': -30,
    });
    expect(settled.activePlayers.map((player) => player.balance), [
      10,
      10,
      10,
      -30,
    ]);
    expect(settled.combinedBalance, 0);
  });

  test(
    'settles foul-adjusted negative frame scores through the same circle',
    () {
      final settled = _accepted(
        PointsSettlementEngine.settleFrame(
          PointsSettlementState.start(
            players: [_player('A'), _player('B'), _player('C')],
          ),
          frameScores: const {'A': -3, 'B': 0, 'C': 0},
          tDeductionPerPlayer: 0,
        ),
      );

      expect(settled.history.single.playerOrder, ['B', 'C', 'A']);
      expect(settled.history.single.circularDifferences, {
        'B': 0,
        'C': 3,
        'A': -3,
      });
      expect(settled.combinedBalance, 0);
    },
  );

  test('T is charged to active players and credited with the frame rate', () {
    final start = PointsSettlementState.start(
      players: [_player('A'), _player('B'), _player('C'), _player('D')],
    );

    final first = _accepted(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 50, 'B': 40, 'C': 30, 'D': 20},
        tDeductionPerPlayer: 5,
      ),
    );
    final second = _accepted(
      PointsSettlementEngine.settleFrame(
        first,
        frameScores: const {'A': 10, 'B': 10, 'C': 10, 'D': 10},
        tDeductionPerPlayer: 3,
      ),
    );

    expect(first.activePlayers.map((player) => player.balance), [5, 5, 5, -35]);
    expect(first.tableBalance, 20);
    expect(second.history.map((frame) => frame.tDeductionPerPlayer), [5, 3]);
    expect(second.tableBalance, 32);
    expect(second.combinedBalance, 0);
  });

  test('frame order ranks by score and preserves prior order for ties', () {
    final start = PointsSettlementState.start(
      players: [_player('A'), _player('B'), _player('C'), _player('D')],
    );
    final first = _accepted(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 10, 'B': 30, 'C': 20, 'D': 40},
        tDeductionPerPlayer: 0,
      ),
    );
    expect(first.activePlayers.map((player) => player.id), [
      'D',
      'B',
      'C',
      'A',
    ]);

    final second = _accepted(
      PointsSettlementEngine.settleFrame(
        first,
        frameScores: const {'A': 10, 'B': 10, 'C': 10, 'D': 5},
        tDeductionPerPlayer: 0,
      ),
    );
    expect(second.history.last.playerOrder, ['B', 'C', 'A', 'D']);
  });

  test('supports twelve players while preserving zero-sum settlement', () {
    final players = [
      for (var index = 0; index < 12; index++) _player('$index'),
    ];
    final start = PointsSettlementState.start(players: players);
    final scores = {
      for (var index = 0; index < 12; index++) '$index': index * 5,
    };

    final settled = _accepted(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: scores,
        tDeductionPerPlayer: 2,
      ),
    );

    expect(settled.activePlayers, hasLength(12));
    expect(
      settled.history.single.circularDifferences.values.reduce((a, b) => a + b),
      0,
    );
    expect(settled.combinedBalance, 0);
  });

  test('historical money rates are retained in one currency', () {
    final start = PointsSettlementState.start(
      players: [_player('A'), _player('B')],
    );
    final pkr = _accepted(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 50, 'B': 10},
        tDeductionPerPlayer: 0,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 2000,
      ),
    );
    final secondFrame = _accepted(
      PointsSettlementEngine.settleFrame(
        pkr,
        frameScores: const {'A': 10, 'B': 30},
        tDeductionPerPlayer: 0,
        currencyCode: 'PKR',
        minorUnitsPerPoint: 100,
      ),
    );

    expect(pkr.history.single.moneyDifferences, {'A': 80000, 'B': -80000});
    expect(secondFrame.history.last.moneyDifferences, {'B': 2000, 'A': -2000});
    expect(secondFrame.monetaryTotalsByCurrency['PKR'], {
      'A': 78000,
      'B': -78000,
    });
    expect(secondFrame.monetaryTotalsByCurrency.keys, ['PKR']);
    expect(secondFrame.combinedBalance, 0);

    expect(
      PointsSettlementEngine.settleFrame(
        secondFrame,
        frameScores: const {'A': 20, 'B': 10},
        tDeductionPerPlayer: 0,
        currencyCode: 'AED',
        minorUnitsPerPoint: 100,
      ),
      isA<PointsSettlementRejected>(),
    );
  });

  testWidgets('balance text uses signed green, red and neutral treatments', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Column(
          children: [
            PointsBalanceText(value: 12),
            PointsBalanceText(value: -3),
            PointsBalanceText(value: 0),
            PointsBalanceText(
              value: -4000,
              currencyCode: 'PKR',
              minorUnits: true,
            ),
          ],
        ),
      ),
    );
    expect(find.text('+12'), findsOneWidget);
    expect(find.text('−3'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('−PKR 40.00'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('+12')).style!.color,
      PointsBalanceText.positiveColor,
    );
    expect(
      tester.widget<Text>(find.text('−3')).style!.color,
      PointsBalanceText.negativeColor,
    );
    expect(
      tester.widget<Text>(find.text('0')).style!.color,
      PointsBalanceText.neutralColor,
    );
  });

  test(
    'local snapshots preserve history and recover from a damaged primary',
    () async {
      final root = await Directory.systemTemp.createTemp('potiq-points-test-');
      try {
        final store = PointsStore(root: root);
        final start = PointsSettlementState.start(
          players: [_player('A'), _player('B')],
        );
        final first = _accepted(
          PointsSettlementEngine.settleFrame(
            start,
            frameScores: const {'A': 50, 'B': 10},
            tDeductionPerPlayer: 2,
            currencyCode: 'PKR',
            minorUnitsPerPoint: 2000,
          ),
        );
        await store.save('session', first);
        final loaded = await store.load('session');
        expect(loaded!.activePlayers.map((p) => p.balance), [38, -42]);
        expect(loaded.history.single.moneyDifferences, {
          'A': 80000,
          'B': -80000,
        });

        final second = _accepted(
          PointsSettlementEngine.settleFrame(
            first,
            frameScores: const {'A': 10, 'B': 30},
            tDeductionPerPlayer: 1,
            currencyCode: 'PKR',
            minorUnitsPerPoint: 100,
          ),
        );
        await store.save('session', second);
        await File('${root.path}/session.json').writeAsString('{damaged');
        final recovered = await store.load('session');
        expect(recovered!.history, hasLength(1));
        expect(recovered.history.single.currencyCode, 'PKR');
      } finally {
        await root.delete(recursive: true);
      }
    },
  );

  test('rejects incomplete frame scores and negative T deductions', () {
    final start = PointsSettlementState.start(
      players: [_player('A'), _player('B')],
    );

    expect(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 10},
        tDeductionPerPlayer: 0,
      ),
      isA<PointsSettlementRejected>(),
    );
    expect(
      PointsSettlementEngine.settleFrame(
        start,
        frameScores: const {'A': 10, 'B': 0},
        tDeductionPerPlayer: -1,
      ),
      isA<PointsSettlementRejected>(),
    );
  });
}

PointsPlayerBank _player(String id) =>
    PointsPlayerBank(id: id, displayName: id, balance: 0);

PointsSettlementState _accepted(PointsSettlementResult result) {
  expect(result, isA<PointsSettlementAccepted>());
  return (result as PointsSettlementAccepted).state;
}
