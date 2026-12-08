import 'dart:math';

import 'package:cueiq_mobile/features/century/data/century_store.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/century/presentation/century_screens.dart';
import 'package:cueiq_mobile/features/live_match/presentation/dedicated_scoreboard_screen.dart';
import 'package:cueiq_mobile/features/live_match/presentation/local_mode_scoreboard_mappers.dart';
import 'package:cueiq_mobile/features/points/data/points_match_repository.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/points/domain/points_settlement.dart';
import 'package:cueiq_mobile/features/points/presentation/points_screens.dart';
import 'package:cueiq_mobile/features/shootout/data/shootout_audio_service.dart';
import 'package:cueiq_mobile/features/shootout/data/shootout_store.dart';
import 'package:cueiq_mobile/features/shootout/domain/shootout_game.dart';
import 'package:cueiq_mobile/features/shootout/presentation/shootout_screens.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/team_century/data/team_century_store.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';
import 'package:cueiq_mobile/features/team_century/presentation/team_century_screens.dart';
import 'package:cueiq_mobile/core/theme/potiq_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/points_test_random.dart';

void main() {
  final now = DateTime.utc(2026, 12, 6, 12);

  test('Points maps engine balances, T, frame score and planned target', () {
    final base = PointsGameState.start(
      id: 'points',
      createdBy: 'owner',
      players: const [('a', 'Ali'), ('b', 'Umer')],
      plannedFrames: 3,
      currencyCode: 'PKR',
      minorUnitsPerPoint: 2000,
      tDeductionPerPlayer: 5,
      now: now,
      seatRandom: PointsKeepSeatOrderRandom(),
    );
    final state = _copyPointsWithLedger(
      base,
      PointsSettlementState.start(
        players: const [
          PointsPlayerBank(id: 'a', displayName: 'Ali', balance: 20),
          PointsPlayerBank(id: 'b', displayName: 'Umer', balance: -20),
        ],
        tableBalance: 0,
      ),
      frameNumber: 4,
    );

    final model = LocalModeScoreboardMappers.points(state);
    expect(model.frameNumber, 4);
    expect(model.frameCount, 3);
    expect(model.frameCountQualifier, 'planned');
    expect(model.allowFrameNumberBeyondCount, isTrue);
    expect(model.players.map((player) => player.matchScore), [20, -20]);
    expect(model.players.every((player) => player.signedBalance), isTrue);
    expect(model.balances.single.value, 0);
  });

  testWidgets('Points scoreboard keeps sign colors for players and T', (
    tester,
  ) async {
    final base = PointsGameState.start(
      id: 'points-colors',
      createdBy: 'owner',
      players: const [('a', 'Ali'), ('b', 'Umer'), ('c', 'Zara')],
      plannedFrames: 1,
      currencyCode: 'PKR',
      minorUnitsPerPoint: 2000,
      tDeductionPerPlayer: 5,
      now: now,
      seatRandom: PointsKeepSeatOrderRandom(),
    );
    final state = _copyPointsWithLedger(
      base,
      PointsSettlementState.start(
        players: const [
          PointsPlayerBank(id: 'a', displayName: 'Ali', balance: 20),
          PointsPlayerBank(id: 'b', displayName: 'Umer', balance: -20),
          PointsPlayerBank(id: 'c', displayName: 'Zara', balance: 0),
        ],
        tableBalance: 0,
      ),
      frameNumber: 1,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: DedicatedScoreboardScreen(
          viewModel: LocalModeScoreboardMappers.points(state),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('+20')).style?.color,
      PotiqColors.emerald,
    );
    expect(
      tester.widget<Text>(find.text('−20')).style?.color,
      PotiqColors.danger,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scoreboard-player-score-c')))
          .style
          ?.color,
      PotiqColors.textSecondary,
    );
    expect(
      tester
          .widget<Text>(find.byKey(const Key('scoreboard-balance-T balance')))
          .style
          ?.color,
      PotiqColors.textSecondary,
    );
  });

  test('Century shows targets, score and the active player visit', () {
    final match = CenturyMatchState.start(
      id: 'century',
      createdBy: 'owner',
      players: const [
        (id: 'a', name: 'Ali', target: 100),
        (id: 'b', name: 'Umer', target: 100),
      ],
      targetMode: CenturyTargetMode.common,
      commonTarget: 100,
      redInPlay: true,
      now: now,
      random: Random(2),
    );
    final model = LocalModeScoreboardMappers.century(match);
    expect(model.progressLabel, 'Multi-player Century match');
    expect(model.players.map((player) => player.frameScore), [100, 100]);
    expect(model.currentPlayerId, match.currentPlayer?.id);
    expect(model.currentBreakLabel, 'Current visit');
  });

  test(
    'Team Century shows per-player contribution and authoritative team total',
    () {
      final match = TeamCenturyMatch.start(
        id: 'team-century',
        createdBy: 'owner',
        participants: const [
          (id: 'a', name: 'Ali', team: TeamCenturySide.a),
          (id: 'b', name: 'Umer', team: TeamCenturySide.b),
        ],
        teamAName: 'A',
        teamBName: 'B',
        target: 100,
        redInPlay: true,
        now: now,
      );
      final model = LocalModeScoreboardMappers.teamCentury(match);
      expect(model.players.map((player) => player.matchScore), [0, 0]);
      expect(model.players.map((player) => player.groupScore), [0, 0]);
      expect(model.players.map((player) => player.teamName), ['A', 'B']);
      expect(model.currentPlayerId, match.currentPlayer?.id);
    },
  );

  test('Shootout clocks use the engine timestamps and expose both clocks', () {
    final game = ShootoutEngine.start(
      id: 'shootout',
      createdBy: 'owner',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Ali',
          isGuest: true,
          guestId: 'ali',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Umer',
          isGuest: true,
          guestId: 'umer',
        ),
      ],
      now: now,
      durationMinutes: 15,
    );
    final model = LocalModeScoreboardMappers.shootout(game);
    expect(model.clocks.map((clock) => clock.label), [
      'Match clock',
      'Shot clock',
    ]);
    expect(model.clocks.first.deadline, now.add(const Duration(minutes: 15)));
    expect(model.clocks.last.deadline, now.add(ShootoutEngine.shotClock));
  });

  testWidgets('Points gameplay opens its read-only scoreboard', (tester) async {
    final state = PointsGameState.start(
      id: 'points-widget',
      createdBy: 'owner',
      players: const [('a', 'Ali'), ('b', 'Umer')],
      plannedFrames: 3,
      currencyCode: 'PKR',
      minorUnitsPerPoint: 2000,
      tDeductionPerPlayer: 5,
      now: now,
      seatRandom: PointsKeepSeatOrderRandom(),
    );
    await _expectScoreboardRoute(
      tester,
      PointsLiveScreen(match: state, store: _PointsRepo()),
      const Key('points-scoreboard'),
      'Points Mode',
    );
  });

  testWidgets('Century gameplay opens its read-only scoreboard', (
    tester,
  ) async {
    final state = CenturyMatchState.start(
      id: 'century-widget',
      createdBy: 'owner',
      players: const [
        (id: 'a', name: 'Ali', target: 100),
        (id: 'b', name: 'Umer', target: 100),
      ],
      targetMode: CenturyTargetMode.common,
      commonTarget: 100,
      redInPlay: true,
      now: now,
      random: Random(1),
    );
    await _expectScoreboardRoute(
      tester,
      CenturyLiveScreen(match: state, store: _CenturyRepo()),
      const Key('century-scoreboard'),
      'Century',
    );
  });

  testWidgets('Team Century gameplay opens its read-only scoreboard', (
    tester,
  ) async {
    final state = TeamCenturyMatch.start(
      id: 'team-widget',
      createdBy: 'owner',
      participants: const [
        (id: 'a', name: 'Ali', team: TeamCenturySide.a),
        (id: 'b', name: 'Umer', team: TeamCenturySide.b),
      ],
      teamAName: 'A',
      teamBName: 'B',
      target: 100,
      redInPlay: true,
      now: now,
    );
    await _expectScoreboardRoute(
      tester,
      TeamCenturyLiveScreen(match: state, store: _TeamCenturyRepo()),
      const Key('team-century-scoreboard'),
      'Team Century',
    );
  });

  testWidgets('Shootout gameplay opens its read-only scoreboard', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final state = ShootoutEngine.start(
      id: 'shootout-widget',
      createdBy: 'owner',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Ali',
          isGuest: true,
          guestId: 'ali',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Umer',
          isGuest: true,
          guestId: 'umer',
        ),
      ],
      now: now,
      durationMinutes: 15,
    );
    await _expectScoreboardRoute(
      tester,
      ShootoutLiveScreen(
        game: state,
        store: _ShootoutRepo(),
        audio: const SilentShootoutAudioService(),
        clock: () => now,
        playStartCue: false,
      ),
      const Key('shootout-scoreboard'),
      'Shootout',
    );
  });
}

PointsGameState _copyPointsWithLedger(
  PointsGameState source,
  PointsSettlementState settlement, {
  required int frameNumber,
}) => PointsGameState(
  id: source.id,
  createdBy: source.createdBy,
  createdAt: source.createdAt,
  plannedFrames: source.plannedFrames,
  participants: source.participants,
  seatOrder: source.seatOrder,
  seatNumbers: source.seatNumbers,
  settlement: settlement,
  frameNumber: frameNumber,
  frameScores: source.frameScores,
  turnOrder: source.turnOrder,
  turnIndex: source.turnIndex,
  table: source.table,
  frameBoundary: source.frameBoundary,
  matchEnded: source.matchEnded,
  currencyCode: source.currencyCode,
  minorUnitsPerPoint: source.minorUnitsPerPoint,
  tDeductionPerPlayer: source.tDeductionPerPlayer,
  departures: source.departures,
  events: source.events,
  initialSnapshot: source.initialSnapshot,
);

Future<void> _expectScoreboardRoute(
  WidgetTester tester,
  Widget screen,
  Key actionKey,
  String title,
) async {
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pumpAndSettle();
  expect(find.byKey(actionKey), findsOneWidget);
  await tester.tap(find.byKey(actionKey));
  await tester.pumpAndSettle();
  expect(find.byType(DedicatedScoreboardScreen), findsOneWidget);
  expect(find.text(title), findsWidgets);
  expect(find.text('READ ONLY'), findsNWidgets(2));
}

class _PointsRepo implements PointsMatchRepository {
  @override
  Future<void> save(PointsGameState match) async {}
  @override
  Future<PointsGameState?> load(String id) async => null;
  @override
  Future<List<PointsGameState>> loadAll() async => const [];
}

class _CenturyRepo implements CenturyRepository {
  @override
  Future<void> save(CenturyMatchState match) async {}
  @override
  Future<CenturyMatchState?> load(String id) async => null;
  @override
  Future<List<CenturyMatchState>> loadAll() async => const [];
}

class _TeamCenturyRepo implements TeamCenturyRepository {
  @override
  Future<void> save(TeamCenturyMatch match) async {}
  @override
  Future<TeamCenturyMatch?> load(String id) async => null;
  @override
  Future<List<TeamCenturyMatch>> loadAll() async => const [];
}

class _ShootoutRepo implements ShootoutRepository {
  @override
  Future<void> save(ShootoutGame game) async {}
  @override
  Future<ShootoutGame?> load(String id) async => null;
  @override
  Future<List<ShootoutGame>> loadAll() async => const [];
}
