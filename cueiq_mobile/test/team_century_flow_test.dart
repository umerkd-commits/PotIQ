import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:cueiq_mobile/features/team_century/data/team_century_store.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';
import 'package:cueiq_mobile/features/team_century/presentation/team_century_screens.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('setup saves four assigned players and shared match settings', (
    tester,
  ) async {
    _setTallView(tester);
    final store = _MemoryTeamCenturyRepository();
    const account = PlayerAccount(
      id: 'owner',
      email: 'owner@example.test',
      displayName: 'Owner',
      username: 'owner',
    );
    await tester.pumpWidget(
      MaterialApp(
        home: TeamCenturySetupScreen(
          account: account,
          profiles: MemoryMatchRepository(),
          store: store,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('team-century-count-4')));
    await tester.pumpAndSettle();
    for (var i = 1; i < 4; i++) {
      await tester.enterText(
        find.byKey(Key('team-century-player-$i')),
        'Player $i',
      );
    }
    await tester.ensureVisible(
      find.byKey(const Key('team-century-confirm-start')),
    );
    await tester.tap(find.byKey(const Key('team-century-confirm-start')));
    await tester.pumpAndSettle();
    final saved = (await store.loadAll()).single;
    expect(saved.players, hasLength(4));
    expect(saved.target, 100);
    expect(saved.redInPlay, isTrue);
    expect(saved.turnOrder.map((id) => saved.playerById(id)!.name), [
      'Owner',
      'Player 1',
      'Player 2',
      'Player 3',
    ]);
    expect(
      saved.players.where((p) => p.team == TeamCenturySide.a),
      hasLength(2),
    );
    expect(
      saved.players.where((p) => p.team == TeamCenturySide.b),
      hasLength(2),
    );
  });

  testWidgets(
    'team ball controls use shared visuals and winning score saves history',
    (tester) async {
      _setTallView(tester);
      final store = _MemoryTeamCenturyRepository();
      final match = _match(target: 5, red: false);
      await store.save(match);
      await tester.pumpWidget(
        MaterialApp(
          home: TeamCenturyLiveScreen(match: match, store: store),
        ),
      );
      expect(find.byType(SnookerBallVisual), findsNWidgets(6));
      expect(find.text('Yellow'), findsOneWidget);
      expect(find.text('+2'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('team-century-ball-blue')),
        250,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.tap(find.byKey(const Key('team-century-ball-blue')));
      await tester.pumpAndSettle();
      final completed = (await store.load(match.id))!;
      expect(completed.winner, TeamCenturySide.a);
      expect(completed.scoreFor(TeamCenturySide.a), 5);
      expect(completed.playerById('a0')!.pots[CenturyBall.blue], 1);
      expect(find.text('Team A wins at 5 points'), findsOneWidget);
    },
  );

  testWidgets(
    'Team Century event timer counts up and records pot elapsed time',
    (tester) async {
      _setTallView(tester);
      final match = _match();
      final startedAt = match.createdAt;
      var now = startedAt;
      final store = _MemoryTeamCenturyRepository();
      await store.save(match);
      await tester.pumpWidget(
        MaterialApp(
          home: TeamCenturyLiveScreen(
            match: match,
            store: store,
            runEventTimerTicker: true,
            clock: () => now,
          ),
        ),
      );

      await tester.ensureVisible(
        find.byKey(const Key('team-century-event-entry-time')),
      );
      expect(find.text('Event-entry elapsed · 00:00'), findsOneWidget);
      now = startedAt.add(const Duration(seconds: 4));
      await tester.pump(const Duration(seconds: 4));
      expect(find.text('Event-entry elapsed · 00:04'), findsOneWidget);

      await tester.ensureVisible(
        find.byKey(const Key('team-century-ball-green')),
      );
      await tester.tap(find.byKey(const Key('team-century-ball-green')));
      await tester.pump();
      final saved = (await store.load(match.id))!;
      expect(saved.events.last.shotDurationMs, 4000);
      expect(find.text('Event-entry elapsed · 00:00'), findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Event-entry elapsed · 00:01'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(home: TeamCenturyDetailScreen(match: saved)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Event-entry elapsed 00:04'), findsOneWidget);
    },
  );
}

class _MemoryTeamCenturyRepository implements TeamCenturyRepository {
  final _matches = <String, TeamCenturyMatch>{};
  @override
  Future<void> save(TeamCenturyMatch match) async => _matches[match.id] = match;
  @override
  Future<TeamCenturyMatch?> load(String id) async => _matches[id];
  @override
  Future<List<TeamCenturyMatch>> loadAll() async => _matches.values.toList();
}

TeamCenturyMatch _match({int target = 100, bool red = true}) =>
    TeamCenturyMatch.start(
      id: 'team-flow',
      createdBy: 'owner',
      participants: const [
        (id: 'a0', name: 'A0', team: TeamCenturySide.a),
        (id: 'b0', name: 'B0', team: TeamCenturySide.b),
      ],
      teamAName: 'Team A',
      teamBName: 'Team B',
      target: target,
      redInPlay: red,
    );

void _setTallView(WidgetTester tester) {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
}
