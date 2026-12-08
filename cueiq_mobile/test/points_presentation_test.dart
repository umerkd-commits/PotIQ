import 'package:cueiq_mobile/features/points/data/points_match_repository.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/points/domain/points_settlement.dart';
import 'package:cueiq_mobile/features/points/presentation/points_screens.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/points_test_random.dart';

void main() {
  testWidgets(
    'Points shot timer counts up and saves elapsed physical-shot time',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final startedAt = DateTime.utc(2026, 12, 7, 10);
      var now = startedAt;
      final store = _MemoryPointsStore();
      final match = PointsGameState.start(
        id: 'points-shot-timer',
        createdBy: 'a',
        players: const [('a', 'A'), ('b', 'B')],
        plannedFrames: 2,
        currencyCode: 'AED',
        minorUnitsPerPoint: 100,
        tDeductionPerPlayer: 0,
        now: startedAt,
        seatRandom: PointsKeepSeatOrderRandom(),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PointsLiveScreen(
            match: match,
            store: store,
            runShotClockTicker: true,
            clock: () => now,
          ),
        ),
      );

      final timer = find.byKey(const Key('points-shot-time'));
      final list = find.byType(ListView).first;
      for (
        var attempt = 0;
        attempt < 10 && timer.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(list, const Offset(0, -300));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(timer, findsOneWidget);
      expect(find.text('Shot timer'), findsOneWidget);
      expect(find.text('00:00'), findsOneWidget);
      now = startedAt.add(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('00:02'), findsOneWidget);

      await tester.ensureVisible(find.byKey(const Key('points-ball-red')));
      await tester.tap(find.byKey(const Key('points-ball-red')));
      await tester.pump();

      expect(store.lastSaved?.events.last.shotDurationMs, 2000);
      expect(find.text('00:00'), findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('00:01'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'live scoreboard uses fixed seats and shows frame settlement separately from bank',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final match = _scoredCurrentFrame();
      await tester.pumpWidget(
        MaterialApp(
          home: PointsLiveScreen(match: match, store: _MemoryPointsStore()),
        ),
      );

      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('01'),
        ),
        findsOneWidget,
      );
      expect(find.text('Umair'), findsOneWidget);
      expect(find.text('Current frame · fixed seat order'), findsOneWidget);
      expect(find.textContaining('Frame score 28'), findsOneWidget);
      expect(find.textContaining('Frame score 27'), findsOneWidget);
      expect(find.textContaining('−9'), findsOneWidget);
      expect(find.textContaining('+3'), findsOneWidget);
      expect(find.textContaining('−8'), findsOneWidget);
      expect(find.textContaining('−26'), findsOneWidget);
      expect(find.textContaining('+40'), findsOneWidget);
      expect(find.textContaining('+500'), findsOneWidget);
      expect(find.textContaining('Frame net'), findsNWidgets(4));
      expect(find.textContaining('Session'), findsNWidgets(4));
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('Umair'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-4')),
          matching: find.text('Usama'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.textContaining('At table'),
        ),
        findsOneWidget,
      );
      expect(
        find.text('Table Bank (T) · 10 point deduction per player'),
        findsOneWidget,
      );
      expect(find.text('Running settlement'), findsNothing);

      await _scrollToKey(tester, 'points-see-bank-balance');
      await tester.tap(find.byKey(const Key('points-see-bank-balance')));
      await tester.pumpAndSettle();
      expect(find.text('Table Bank'), findsOneWidget);
      expect(find.textContaining('+500'), findsOneWidget);
      expect(find.textContaining('−250'), findsOneWidget);
      expect(find.text('Current total net position'), findsOneWidget);
      expect(find.textContaining('+40'), findsNothing);

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      final fixedSeatHeading = find.text('Current frame · fixed seat order');
      for (
        var attempt = 0;
        attempt < 10 && fixedSeatHeading.evaluate().isEmpty;
        attempt++
      ) {
        await tester.drag(find.byType(ListView).first, const Offset(0, 400));
        await tester.pumpAndSettle();
      }
      expect(fixedSeatHeading, findsOneWidget);
    },
  );

  testWidgets('all Points Mode scoring controls show the correct ball icon', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final match = PointsGameState.start(
      id: 'icons',
      createdBy: 'a',
      players: const [('a', 'A'), ('b', 'B')],
      plannedFrames: 1,
      currencyCode: 'PKR',
      minorUnitsPerPoint: 2000,
      tDeductionPerPlayer: 0,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PointsLiveScreen(match: match, store: _MemoryPointsStore()),
      ),
    );

    for (final ball in SnookerBall.values) {
      final button = find.byKey(Key('points-ball-${ball.name}'));
      expect(button, findsOneWidget);
      final material = tester.widget<Material>(
        find.descendant(of: button, matching: find.byType(Material)),
      );
      expect(material.color, ballColor(ball));
      expect(
        find.descendant(
          of: button,
          matching: find.text('${ball.label}\n${ball.points}'),
        ),
        findsOneWidget,
      );
    }
  });

  testWidgets('history uses each frame ranking and its recorded money rate', (
    tester,
  ) async {
    final match = _historicalMatch();
    await tester.pumpWidget(
      MaterialApp(home: PointsMatchDetailScreen(match: match)),
    );

    expect(find.text('Frame 1 · PKR 20.00 per point'), findsOneWidget);
    expect(find.text('Frame 2 · PKR 5.00 per point'), findsOneWidget);
    final frameOneRank = find.byKey(const Key('points-frame-1-rank-1'));
    final frameTwoRank = find.byKey(const Key('points-frame-2-rank-1'));
    expect(
      find.descendant(of: frameOneRank, matching: find.text('1. Umair')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: frameTwoRank, matching: find.text('1. Umer')),
      findsOneWidget,
    );
    expect(find.textContaining('Frame T credit +15'), findsOneWidget);
    expect(find.textContaining('Frame T credit +30'), findsOneWidget);
    final trendUmer = find.byKey(const Key('points-trend-rank-umer'));
    await tester.scrollUntilVisible(
      trendUmer,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: trendUmer, matching: find.text('1. Umer')),
      findsOneWidget,
    );
  });
}

PointsGameState _scoredCurrentFrame() {
  final base = PointsGameState.start(
    id: 'frame-scoreboard',
    createdBy: 'umair',
    players: const [
      ('umair', 'Umair'),
      ('umer', 'Umer'),
      ('zaheer', 'Zaheer'),
      ('usama', 'Usama'),
    ],
    plannedFrames: 3,
    currencyCode: 'PKR',
    minorUnitsPerPoint: 2000,
    tDeductionPerPlayer: 10,
    seatRandom: PointsKeepSeatOrderRandom(),
  );
  final ledger = PointsSettlementState.start(
    players: const [
      PointsPlayerBank(id: 'usama', displayName: 'Usama', balance: -100),
      PointsPlayerBank(id: 'zaheer', displayName: 'Zaheer', balance: -150),
      PointsPlayerBank(id: 'umer', displayName: 'Umer', balance: -250),
      PointsPlayerBank(id: 'umair', displayName: 'Umair', balance: 500),
    ],
  );
  return PointsGameState.fromJson({
    ...base.toJson(),
    'frameScores': const {'umair': 12, 'umer': 14, 'zaheer': 27, 'usama': 28},
    'settlement': ledger.toJson(),
  });
}

PointsGameState _historicalMatch() {
  final base = PointsGameState.start(
    id: 'historical-ranks',
    createdBy: 'umair',
    players: const [('umair', 'Umair'), ('umer', 'Umer'), ('zaheer', 'Zaheer')],
    plannedFrames: 3,
    currencyCode: 'PKR',
    minorUnitsPerPoint: 2000,
    tDeductionPerPlayer: 5,
    seatRandom: PointsKeepSeatOrderRandom(),
  );
  var ledger = base.settlement;
  ledger = (PointsSettlementEngine.settleFrame(
    ledger,
    frameScores: const {'umair': 50, 'umer': 40, 'zaheer': 10},
    tDeductionPerPlayer: 5,
    currencyCode: 'PKR',
    minorUnitsPerPoint: 2000,
  ) as PointsSettlementAccepted).state;
  ledger = (PointsSettlementEngine.settleFrame(
    ledger,
    frameScores: const {'umair': 20, 'umer': 70, 'zaheer': 15},
    tDeductionPerPlayer: 10,
    currencyCode: 'PKR',
    minorUnitsPerPoint: 500,
  ) as PointsSettlementAccepted).state;
  return PointsGameState.fromJson({
    ...base.toJson(),
    'settlement': ledger.toJson(),
    'frameNumber': 3,
    'frameBoundary': true,
  });
}

class _MemoryPointsStore implements PointsMatchRepository {
  PointsGameState? lastSaved;

  @override
  Future<void> save(PointsGameState match) async {
    lastSaved = match;
  }

  @override
  Future<PointsGameState?> load(String id) async => null;

  @override
  Future<List<PointsGameState>> loadAll() async => const [];
}

Future<void> _scrollToKey(WidgetTester tester, String key) async {
  final target = find.byKey(Key(key));
  for (var attempt = 0; attempt < 10 && target.evaluate().isEmpty; attempt++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
  }
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
}
