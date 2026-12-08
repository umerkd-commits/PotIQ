import 'dart:math';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/century/data/century_store.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/century/presentation/century_screens.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Century setup saves players, target, red setting and random order',
    (tester) async {
      _setTallView(tester);
      final store = _MemoryCenturyRepository();
      const account = PlayerAccount(
        id: 'owner',
        email: 'owner@example.test',
        displayName: 'Owner',
        username: 'owner',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () =>
                      Navigator.of(context).push<CenturyMatchState>(
                        MaterialPageRoute(
                          builder: (_) => CenturySetupScreen(
                            account: account,
                            profiles: MemoryMatchRepository(),
                            store: store,
                          ),
                        ),
                      ),
                  child: const Text('Open Century setup'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Century setup'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('century-player-1')),
        'Guest One',
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.byKey(CenturySetupScreen.startKey),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(CenturySetupScreen.startKey));
      await tester.pumpAndSettle();

      final saved = (await store.loadAll()).single;
      expect(saved.players.map((player) => player.name), [
        'Owner',
        'Guest One',
      ]);
      expect(saved.players.map((player) => player.target), [100, 100]);
      expect(saved.targetMode, CenturyTargetMode.common);
      expect(saved.commonTarget, 100);
      expect(saved.redInPlay, isTrue);
      expect(saved.turnOrder.toSet(), {'owner', saved.players.last.id});
    },
  );

  testWidgets('live scoring persists a pot and prompts for yellow respot', (
    tester,
  ) async {
    _setTallView(tester);
    final store = _MemoryCenturyRepository();
    var match = _match();
    await store.save(match);
    await tester.pumpWidget(
      MaterialApp(
        home: CenturyLiveScreen(match: match, store: store),
      ),
    );
    expect(find.byKey(const Key('century-ball-red')), findsNothing);
    expect(find.byKey(const Key('century-red-miss')), findsNothing);
    expect(find.byType(SnookerBallVisual), findsNWidgets(6));
    expect(find.text('Yellow'), findsOneWidget);
    expect(find.text('+2'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('century-ball-blue')),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('century-ball-blue')));
    await tester.pumpAndSettle();
    match = (await store.load(match.id))!;
    expect(match.playerById(match.events.last.actorId!)?.score, 5);
    expect(match.coloursOnTable, contains(CenturyBall.blue));

    await tester.scrollUntilVisible(
      find.byKey(const Key('century-ball-yellow')),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('century-ball-yellow')));
    await tester.pumpAndSettle();
    expect(find.text('Yellow potted'), findsOneWidget);
    await tester.tap(find.text("Don't Respot"));
    await tester.pumpAndSettle();
    match = (await store.load(match.id))!;
    expect(match.pendingYellowDecision, isFalse);
    expect(match.coloursOnTable, isNot(contains(CenturyBall.yellow)));
    expect(match.coloursOnTable, contains(CenturyBall.blue));
    expect(match.events.last.type, 'yellow_respot_decision');
  });

  testWidgets('Century event timer counts up and records pot elapsed time', (
    tester,
  ) async {
    _setTallView(tester);
    final match = _match(id: 'century-event-timer');
    final startedAt = match.createdAt;
    var now = startedAt;
    final store = _MemoryCenturyRepository();
    await store.save(match);
    await tester.pumpWidget(
      MaterialApp(
        home: CenturyLiveScreen(
          match: match,
          store: store,
          runEventTimerTicker: true,
          clock: () => now,
        ),
      ),
    );

    await tester.ensureVisible(
      find.byKey(const Key('century-event-entry-time')),
    );
    expect(find.text('Event-entry elapsed · 00:00'), findsOneWidget);
    now = startedAt.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Event-entry elapsed · 00:03'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('century-ball-blue')));
    await tester.tap(find.byKey(const Key('century-ball-blue')));
    await tester.pump();
    final saved = (await store.load(match.id))!;
    expect(saved.events.last.shotDurationMs, 3000);
    expect(find.text('Event-entry elapsed · 00:00'), findsOneWidget);
    now = now.add(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Event-entry elapsed · 00:01'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      MaterialApp(home: CenturyMatchDetailScreen(match: saved)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Event-entry elapsed 00:03'), findsOneWidget);
  });

  testWidgets('Century red ball visual is present only when enabled', (
    tester,
  ) async {
    _setTallView(tester);
    final match = _match(id: 'red-enabled', redInPlay: true);
    final store = _MemoryCenturyRepository();
    await store.save(match);
    await tester.pumpWidget(
      MaterialApp(
        home: CenturyLiveScreen(match: match, store: store),
      ),
    );
    expect(find.byKey(const Key('century-ball-red')), findsOneWidget);
    expect(find.byType(SnookerBallVisual), findsNWidgets(7));
    expect(find.text('Red'), findsOneWidget);
    expect(find.text('+10'), findsOneWidget);
  });

  testWidgets('Century history reopens its saved completed results', (
    tester,
  ) async {
    _setTallView(tester);
    final store = _MemoryCenturyRepository();
    var match = _match(id: 'history');
    match = _accept(match, const CenturyEndMatch());
    await store.save(match);
    await tester.pumpWidget(
      MaterialApp(home: CenturyHistoryScreen(store: store)),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 Century matches'), findsNothing);
    expect(find.textContaining('A 0/100'), findsOneWidget);
    await tester.tap(find.byKey(const Key('century-history-history')));
    await tester.pumpAndSettle();
    expect(find.text('Completed match'), findsOneWidget);
    expect(find.text('Match ended manually'), findsOneWidget);
    expect(find.textContaining('Century loser'), findsNothing);
  });

  testWidgets('last-player target completion opens the result screen', (
    tester,
  ) async {
    _setTallView(tester);
    final store = _MemoryCenturyRepository();
    final match = _match(id: 'automatic-result', target: 5);
    await store.save(match);
    await tester.pumpWidget(
      MaterialApp(
        home: CenturyLiveScreen(match: match, store: store),
      ),
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('century-ball-blue')),
      250,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.byKey(const Key('century-ball-blue')));
    await tester.pumpAndSettle();
    expect(find.text('Completed match'), findsOneWidget);
    expect(find.textContaining('Century loser'), findsOneWidget);
    expect(find.textContaining('Score 5 · Target 5'), findsOneWidget);
  });
}

class _MemoryCenturyRepository implements CenturyRepository {
  final Map<String, CenturyMatchState> _matches = {};

  @override
  Future<void> save(CenturyMatchState match) async =>
      _matches[match.id] = match;

  @override
  Future<CenturyMatchState?> load(String id) async => _matches[id];

  @override
  Future<List<CenturyMatchState>> loadAll() async => _matches.values.toList();
}

CenturyMatchState _match({
  String id = 'flow',
  int target = 100,
  bool redInPlay = false,
}) => CenturyMatchState.start(
  id: id,
  createdBy: 'owner',
  players: [
    (id: 'a', name: 'A', target: target),
    (id: 'b', name: 'B', target: target),
  ],
  targetMode: CenturyTargetMode.common,
  commonTarget: target,
  redInPlay: redInPlay,
  random: Random(1),
);

CenturyMatchState _accept(CenturyMatchState state, CenturyAction action) {
  final result = CenturyEngine.apply(
    state,
    action,
    eventId: 'flow-${state.events.length}',
  );
  if (result case CenturyAccepted(:final state)) return state;
  throw StateError((result as CenturyRejected).reason);
}

void _setTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}
