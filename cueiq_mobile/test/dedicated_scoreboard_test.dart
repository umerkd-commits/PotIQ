import 'package:cueiq_mobile/features/live_match/presentation/dedicated_scoreboard_screen.dart';
import 'package:cueiq_mobile/features/live_match/presentation/scoreboard_mappers.dart';
import 'package:cueiq_mobile/core/theme/potiq_colors.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/presentation/live_match_screen.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

ScoreboardViewModel _model() => ScoreboardViewModel(
  matchTitle: 'Standard Snooker',
  frameNumber: 2,
  frameCount: 5,
  players: const [
    ScoreboardPlayer(
      id: 'a',
      name: 'Umer Durrani',
      matchScore: 1,
      frameScore: 56,
    ),
    ScoreboardPlayer(id: 'b', name: 'Ali Khan', matchScore: 0, frameScore: 24),
  ],
  currentPlayerId: 'a',
  currentBreak: 42,
  pointsRemaining: 147,
  maximumPointsRemaining: 147,
  clockRemaining: const Duration(minutes: 1, seconds: 5),
  clockLabel: 'Shot clock',
);

void main() {
  test('Standard Snooker mapper keeps display model tied to engine state', () {
    final match = MatchBook.start(
      id: 'match',
      createdBy: 'owner',
      bestOf: 3,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Player A',
          isGuest: true,
          guestId: 'a',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Player B',
          isGuest: true,
          guestId: 'b',
        ),
      ],
    );

    final model = ScoreboardMappers.standardSnooker(match);
    expect(model.matchTitle, 'Standard Snooker');
    expect(model.frameNumber, 1);
    expect(model.frameCount, 3);
    expect(model.currentPlayerId, 'guest:a');
    expect(model.players.map((player) => player.frameScore), [0, 0]);
    expect(model.recentShots, isEmpty);
  });

  test('recent shots use active events and omit the undone physical shot', () {
    var match = MatchBook.start(
      id: 'recent-shot-match',
      createdBy: 'owner',
      bestOf: 1,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Player A',
          isGuest: true,
          guestId: 'a',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Player B',
          isGuest: true,
          guestId: 'b',
        ),
      ],
    );
    for (var index = 0; index < 6; index++) {
      match = MatchBook.commit(
        match,
        const SafetyShot(),
        now: DateTime.utc(2026, 1, 1, 0, 0, index),
        shotDurationMs: 1250,
      ).match!;
    }
    match = MatchBook.undo(match).match!;

    final recent = ScoreboardMappers.standardSnooker(match).recentShots;
    expect(recent, hasLength(5));
    expect(recent.first.playerName, 'Player A');
    expect(recent.first.description, 'Safety');
    expect(recent.first.duration, const Duration(milliseconds: 1250));
  });

  test(
    'Doubles mapper renders team and individual contribution separately',
    () {
      final match = DoublesBook.start(
        id: 'doubles',
        createdBy: 'owner',
        mode: DoublesMode.v1,
        bestOf: 3,
        frameId: 'frame',
        startedAt: DateTime.utc(2026),
        players: [
          for (var slot = 0; slot < 4; slot++)
            DoublesPlayer(
              slot: slot,
              displayName: 'Player $slot',
              isGuest: true,
              guestId: 'p$slot',
            ),
        ],
      );

      final model = ScoreboardMappers.doubles(match);
      expect(model.matchTitle, 'Doubles Snooker V1');
      expect(model.currentPlayerId, 'guest:p0');
      expect(model.players.map((player) => player.teamName), [
        'Team A',
        'Team B',
        'Team A',
        'Team B',
      ]);
      expect(model.players.map((player) => player.matchScore), [0, 0, 0, 0]);
    },
  );

  test('Doubles recent shots retain recorded timing and undo removes them', () {
    final match = DoublesBook.start(
      id: 'doubles-timed-shot',
      createdBy: 'owner',
      mode: DoublesMode.v2,
      bestOf: 3,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: [
        for (var slot = 0; slot < 4; slot++)
          DoublesPlayer(
            slot: slot,
            displayName: 'Player $slot',
            isGuest: true,
            guestId: 'p$slot',
          ),
      ],
    );
    final scored = DoublesBook.commit(
      match,
      const SafetyShot(),
      now: DateTime.utc(2026, 1, 1),
      shotDurationMs: 4200,
    ).match!;

    final recent = ScoreboardMappers.doubles(scored).recentShots;
    expect(recent, hasLength(1));
    expect(recent.single.duration, const Duration(milliseconds: 4200));

    final undone = DoublesBook.undo(scored).match!;
    expect(ScoreboardMappers.doubles(undone).recentShots, isEmpty);
  });

  test('scoreboard model rejects invalid frames and duplicate players', () {
    expect(
      () => ScoreboardViewModel(
        matchTitle: 'Match',
        frameNumber: 0,
        frameCount: 1,
        players: const [ScoreboardPlayer(id: 'a', name: 'A', matchScore: 0)],
      ),
      throwsArgumentError,
    );
    expect(
      () => ScoreboardViewModel(
        matchTitle: 'Match',
        frameNumber: 1,
        frameCount: 1,
        players: const [
          ScoreboardPlayer(id: 'a', name: 'A', matchScore: 0),
          ScoreboardPlayer(id: 'a', name: 'B', matchScore: 0),
        ],
      ),
      throwsArgumentError,
    );
  });

  testWidgets('read-only scoreboard renders supplied match state', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(home: DedicatedScoreboardScreen(viewModel: _model())),
    );
    expect(find.text('Standard Snooker'), findsNWidgets(2));
    expect(find.text('READ ONLY'), findsNWidgets(2));
    expect(find.text('Umer Durrani'), findsWidgets);
    expect(find.textContaining('Frame score  56'), findsOneWidget);
    expect(find.text('Current break'), findsOneWidget);
    expect(find.text('42'), findsOneWidget);
    expect(find.text('Points remaining'), findsOneWidget);
    expect(find.text('Shot clock'), findsOneWidget);
    expect(find.text('01:05'), findsOneWidget);
    expect(find.text('Last 5 shots'), findsOneWidget);
    expect(find.text('No shots recorded yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Standard Snooker gameplay opens its separate scoreboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final match = MatchBook.start(
      id: 'match',
      createdBy: 'owner',
      bestOf: 1,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Player A',
          isGuest: true,
          guestId: 'a',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Player B',
          isGuest: true,
          guestId: 'b',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(
          match: match,
          repository: MemoryMatchRepository(),
        ),
      ),
    );
    await tester.tap(find.byKey(LiveMatchScreen.scoreboardKey));
    await tester.pumpAndSettle();
    expect(find.byType(DedicatedScoreboardScreen), findsOneWidget);
    expect(find.text('READ ONLY'), findsNWidgets(2));
    expect(find.text('Player A'), findsWidgets);
  });

  testWidgets('team labels are displayed when supplied', (tester) async {
    final model = ScoreboardViewModel(
      matchTitle: 'Doubles',
      frameNumber: 1,
      frameCount: 3,
      players: const [
        ScoreboardPlayer(
          id: 'a',
          name: 'Player A',
          matchScore: 1,
          teamName: 'Team Emerald',
        ),
        ScoreboardPlayer(
          id: 'b',
          name: 'Player B',
          matchScore: 0,
          teamName: 'Team Onyx',
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(home: DedicatedScoreboardScreen(viewModel: model)),
    );
    expect(find.text('Team Emerald'), findsOneWidget);
    expect(find.text('Team Onyx'), findsOneWidget);
  });

  testWidgets('Points scoreboard displays signed banks and recent shots', (
    tester,
  ) async {
    final model = ScoreboardViewModel(
      matchTitle: 'Points Mode',
      frameNumber: 2,
      frameCount: 3,
      players: const [
        ScoreboardPlayer(
          id: 'plus',
          name: 'Positive',
          matchScore: 5,
          signedBalance: true,
          matchScoreLabel: 'Bank balance (pts)',
        ),
        ScoreboardPlayer(
          id: 'minus',
          name: 'Negative',
          matchScore: -35,
          signedBalance: true,
          matchScoreLabel: 'Bank balance (pts)',
        ),
        ScoreboardPlayer(
          id: 'zero',
          name: 'Level',
          matchScore: 0,
          signedBalance: true,
          matchScoreLabel: 'Bank balance (pts)',
        ),
      ],
      balances: const [
        ScoreboardBalance(
          label: 'T balance',
          value: 20,
          unit: 'pts',
          signAware: true,
        ),
      ],
      recentShots: const [
        ScoreboardRecentShot(
          description: 'Potted Red · Fluke',
          playerName: 'Positive',
          duration: Duration(seconds: 4),
        ),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(home: DedicatedScoreboardScreen(viewModel: model)),
    );
    expect(find.text('+5'), findsOneWidget);
    expect(find.text('−35'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);
    expect(find.text('+20 pts'), findsOneWidget);
    expect(find.text('Last 5 shots'), findsOneWidget);
    expect(find.text('Potted Red · Fluke'), findsOneWidget);
    expect(find.text('4s'), findsOneWidget);
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scoreboard-player-score-plus')))
          .style
          ?.color,
      PotiqColors.emerald,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scoreboard-player-score-minus')))
          .style
          ?.color,
      PotiqColors.danger,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scoreboard-player-score-zero')))
          .style
          ?.color,
      PotiqColors.textSecondary,
    );
  });
}
