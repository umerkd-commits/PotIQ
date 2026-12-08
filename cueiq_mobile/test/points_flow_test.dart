import 'package:cueiq_mobile/features/points/data/points_match_repository.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/points/presentation/points_screens.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/points_test_random.dart';

void main() {
  testWidgets(
    'Points match setup, live scoring, undo and local save work end to end',
    (tester) async {
      final store = _MemoryPointsStore();
      await tester.pumpWidget(
        MaterialApp(
          home: PointsModeScreen(
            accountId: 'owner',
            displayName: 'A',
            store: store,
            seatRandom: PointsKeepSeatOrderRandom(),
            runShotClockTicker: false,
          ),
        ),
      );

      await tester.tap(find.text('Start Points match'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Player 2'), 'B');
      await tester.pumpAndSettle();
      await _scrollToText(tester, 'Create match');
      await tester.tap(find.text('Create match'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('A'),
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
      await _scrollToKey(tester, 'points-ball-red');
      await tester.tap(find.byKey(const Key('points-ball-red')));
      await tester.pumpAndSettle();
      expect(store.matches.values.single.frameScores['owner'], 1);
      await _scrollLiveListToTop(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const Key('points-undo')));
      await tester.pumpAndSettle();
      expect(store.matches.values.single.frameScores['owner'], 0);
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );

      await _scrollToKey(tester, 'points-ball-red');
      await tester.tap(find.byKey(const Key('points-ball-red')));
      await tester.pumpAndSettle();
      await _scrollLiveListToTop(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('points-undo')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-1')),
          matching: find.text('A'),
        ),
        findsOneWidget,
      );

      await _scrollToText(tester, 'Foul');
      await tester.tap(find.text('Foul'));
      await tester.pumpAndSettle();
      expect(
        find.text('Automatically calculated foul value: 4'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Confirm foul decision'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm foul decision'));
      await tester.pumpAndSettle();
      await _scrollLiveListToTop(tester);
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-2')),
          matching: find.text('B'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('points-live-seat-2')),
          matching: find.textContaining('At table'),
        ),
        findsOneWidget,
      );

      final matches = await store.loadAll();
      expect(matches, hasLength(1));
      expect(matches.single.events.any((event) => event.isUndo), isTrue);
      expect(matches.single.frameScores['owner'], -4);
      expect(matches.single.events.last.details['confirmedFoulValue'], 4);
    },
  );

  testWidgets(
    'submitting final club bill completes and preserves match history',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final store = _MemoryPointsStore();
      final match = _completedFrameMatch();
      final balancesBefore = {
        for (final player in match.settlement.activePlayers)
          player.id: player.balance,
        'T': match.settlement.tableBalance,
      };
      await tester.pumpWidget(
        MaterialApp(
          home: PointsLiveScreen(match: match, store: store),
        ),
      );

      await _scrollToText(tester, 'End match and enter club bill');
      await tester.tap(find.text('End match and enter club bill'));
      await tester.pumpAndSettle();
      // The final bill field is inside the dialog and needs no list scrolling.
      await tester.enterText(
        find.byKey(const Key('points-final-bill-field')),
        '50',
      );
      await tester.tap(find.text('Enter bill'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Actual bill: PKR 50.00'), findsOneWidget);
      expect(find.text('Negative balance pool'), findsOneWidget);
      expect(find.text('Player payable total'), findsOneWidget);
      expect(
        find.textContaining('Table Bank (T) is separate from the club bill.'),
        findsOneWidget,
      );
      expect(store.saveCount, 1);
      final completed = store.matches.values.single;
      expect(completed.matchEnded, isTrue);
      expect(completed.clubBillMinorUnits, 5000);
      expect(completed.clubBillAllocation, isNotNull);
      expect(
        completed.events.where((event) => event.type == 'match_ended'),
        hasLength(1),
      );
      expect(completed.settlement.history, hasLength(1));
      expect({
        for (final player in completed.settlement.activePlayers)
          player.id: player.balance,
        'T': completed.settlement.tableBalance,
      }, balancesBefore);

      await tester.tap(find.byTooltip('Match history'));
      await tester.pumpAndSettle();
      expect(find.text('Points match details'), findsOneWidget);
      expect(find.text('Actual club bill · PKR'), findsOneWidget);
      expect(find.text('Final club bill · PKR'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('points-history-final-settlement')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Final settlement'), findsOneWidget);
      expect(find.text('Actual bill: PKR 50.00'), findsOneWidget);
      expect(
        find.byKey(const Key('points-final-open-history')),
        findsOneWidget,
      );
      expect(store.saveCount, 1);
      expect((await store.loadAll()).single.matchEnded, isTrue);

      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push<void>(
            MaterialPageRoute<void>(
              builder: (_) => PointsHistoryScreen(store: store),
            ),
          );
      await tester.pumpAndSettle();
      expect(find.textContaining('Complete'), findsOneWidget);
      await tester.tap(find.textContaining('Complete'));
      await tester.pumpAndSettle();
      expect(find.text('Points match details'), findsOneWidget);
      expect(store.saveCount, 1);
    },
  );
}

Future<void> _scrollToText(WidgetTester tester, String text) async {
  final target = find.text(text);
  for (var attempt = 0; attempt < 10 && target.evaluate().isEmpty; attempt++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -350));
    await tester.pumpAndSettle();
  }
  expect(target, findsOneWidget);
  await tester.drag(find.byType(ListView).first, const Offset(0, -350));
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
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

Future<void> _scrollLiveListToTop(WidgetTester tester) async {
  final list = find.byType(ListView).first;
  for (var attempt = 0; attempt < 5; attempt++) {
    await tester.drag(list, const Offset(0, 500));
    await tester.pumpAndSettle();
  }
}

class _MemoryPointsStore implements PointsMatchRepository {
  final matches = <String, PointsGameState>{};
  int saveCount = 0;
  @override
  Future<void> save(PointsGameState match) async {
    saveCount++;
    matches[match.id] = match;
  }

  @override
  Future<PointsGameState?> load(String id) async => matches[id];
  @override
  Future<List<PointsGameState>> loadAll() async => matches.values.toList();
}

PointsGameState _completedFrameMatch() {
  var match = PointsGameState.start(
    id: 'completed-points-match',
    createdBy: 'owner',
    players: const [('owner', 'Owner'), ('guest', 'Guest')],
    plannedFrames: 1,
    currencyCode: 'PKR',
    minorUnitsPerPoint: 100,
    tDeductionPerPlayer: 0,
    seatRandom: PointsKeepSeatOrderRandom(),
  );
  for (var red = 0; red < 15; red++) {
    match = (PointsGameEngine.commit(
      match,
      const PotBall(SnookerBall.red),
    ) as PointsGameAccepted).state;
    match = (PointsGameEngine.commit(
      match,
      const PotBall(SnookerBall.yellow),
    ) as PointsGameAccepted).state;
  }
  for (final colour in const [
    SnookerBall.yellow,
    SnookerBall.green,
    SnookerBall.brown,
    SnookerBall.blue,
    SnookerBall.pink,
    SnookerBall.black,
  ]) {
    match = (PointsGameEngine.commit(
      match,
      PotBall(colour),
    ) as PointsGameAccepted).state;
  }
  return match;
}
