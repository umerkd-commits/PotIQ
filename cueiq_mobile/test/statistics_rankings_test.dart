import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:cueiq_mobile/features/statistics/rankings_repository.dart';
import 'package:cueiq_mobile/features/statistics/statistics_screen.dart';
import 'package:cueiq_mobile/features/statistics/verified_rankings_screen.dart';
import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/century/data/century_store.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/team_century/data/team_century_store.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/shootout/data/shootout_store.dart';
import 'package:cueiq_mobile/features/shootout/domain/shootout_game.dart';
import 'package:cueiq_mobile/features/home/home_screen.dart';
import 'package:cueiq_mobile/features/statistics/domain/mode_statistics.dart';

class _FakeRankingsRepository implements RankingsRepository {
  _FakeRankingsRepository({required this.configured});
  final bool configured;

  VerifiedRankingSnapshot _snapshot(PotIQRankingCategory category) =>
      VerifiedRankingSnapshot(
        configured: configured,
        verificationPending: false,
        category: category,
        threshold: 20,
        eligibleMatches: 3,
        overallEligibleMatches: 6,
        categoryCounts: const {},
        leaderboard: configured && category != PotIQRankingCategory.overall
            ? const [
                VerifiedRankingEntry(
                  rank: 1,
                  displayName: 'Verified player',
                  rating: 1016,
                  matchesPlayed: 20,
                  established: true,
                ),
              ]
            : const [],
        history: configured
            ? [
                VerifiedRatingHistoryEntry(
                  playedAt: DateTime.utc(2026, 12, 1),
                  before: 1000,
                  change: 16,
                  after: 1016,
                  matchesPlayed: 20,
                  established: true,
                ),
              ]
            : const [],
      );

  @override
  Future<VerifiedRankingSnapshot> loadLeaderboard(
    PotIQRankingCategory category,
  ) async => _snapshot(category);

  @override
  Future<VerifiedRankingSnapshot> loadMyHistory(
    PotIQRankingCategory category,
  ) async => _snapshot(category);
}

class _ErrorRankingsRepository implements RankingsRepository {
  _ErrorRankingsRepository(this.error);
  final RankingsRequestException error;

  @override
  Future<VerifiedRankingSnapshot> loadLeaderboard(
    PotIQRankingCategory category,
  ) async => throw error;

  @override
  Future<VerifiedRankingSnapshot> loadMyHistory(
    PotIQRankingCategory category,
  ) async => throw error;
}

class _MemoryCenturyRepository implements CenturyRepository {
  _MemoryCenturyRepository(this.matches);
  final List<CenturyMatchState> matches;

  @override
  Future<void> save(CenturyMatchState match) async => matches.add(match);

  @override
  Future<CenturyMatchState?> load(String id) async =>
      matches.where((match) => match.id == id).firstOrNull;

  @override
  Future<List<CenturyMatchState>> loadAll() async => matches;
}

class _MemoryTeamCenturyRepository implements TeamCenturyRepository {
  _MemoryTeamCenturyRepository(this.matches);
  final List<TeamCenturyMatch> matches;

  @override
  Future<void> save(TeamCenturyMatch match) async => matches.add(match);

  @override
  Future<TeamCenturyMatch?> load(String id) async =>
      matches.where((match) => match.id == id).firstOrNull;

  @override
  Future<List<TeamCenturyMatch>> loadAll() async => matches;
}

class _MemoryShootoutRepository implements ShootoutRepository {
  _MemoryShootoutRepository(this.games);
  final List<ShootoutGame> games;

  @override
  Future<ShootoutGame?> load(String id) async =>
      games.where((game) => game.match.id == id).firstOrNull;

  @override
  Future<List<ShootoutGame>> loadAll() async => games;

  @override
  Future<void> save(ShootoutGame game) async => games.add(game);
}

void main() {
  testWidgets(
    'device statistics are labeled as informational, not eligibility',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StatisticsScreen(
            account: const PlayerAccount(
              id: 'player-1',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            matches: MemoryMatchRepository(),
            doubles: MemoryDoublesRepository(),
            hasPremiumAccess: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Your Performance'), findsOneWidget);
      expect(find.text('Performance progression'), findsWidgets);
      expect(find.text('Break milestones'), findsWidgets);
      expect(find.text('Standard'), findsOneWidget);
      expect(find.text('Century'), findsOneWidget);
      expect(find.text('Team Century'), findsOneWidget);
      expect(find.text('Shootout'), findsOneWidget);
      expect(find.text('Points'), findsOneWidget);
      await tester.ensureVisible(find.text('Century'));
      await tester.tap(find.text('Century'));
      await tester.pumpAndSettle();
      expect(find.text('Target progress'), findsOneWidget);
      expect(find.text('Matches'), findsOneWidget);
    },
  );

  testWidgets(
    'Premium dashboard shows event-derived fluke, tactical, and shot timing data',
    (tester) async {
      final matches = MemoryMatchRepository();
      var match = await matches.startMatch(
        createdBy: 'player-1',
        bestOf: 3,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Player One',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(slot: 1, displayName: 'Guest', isGuest: true),
        ],
      );
      match = (await matches.commit(
        match,
        const PotBall(SnookerBall.red, isFluke: true),
        shotDurationMs: 1500,
      )).match!;
      await matches.commit(match, const SafetyShot(), shotDurationMs: 2500);

      await tester.pumpWidget(
        MaterialApp(
          home: StatisticsScreen(
            account: const PlayerAccount(
              id: 'player-1',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            matches: matches,
            doubles: MemoryDoublesRepository(),
            hasPremiumAccess: true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Fluke and tactical play'), findsWidgets);
      expect(find.text('Fluked pots'), findsOneWidget);
      expect(find.text('Safety shots'), findsOneWidget);
      expect(find.text('Recorded action timing'), findsOneWidget);
      expect(find.text('Timed events'), findsOneWidget);
      expect(find.text('Average'), findsOneWidget);
      expect(find.text('Median'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Shootout dashboard attributes completed result to the account player',
    (tester) async {
      final start = DateTime.utc(2026, 12, 1);
      var game = ShootoutEngine.start(
        id: 'shootout-stats-owner',
        createdBy: 'player-1',
        bestOf: 1,
        durationMinutes: null,
        now: start,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Player One',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(slot: 1, displayName: 'Guest', isGuest: true),
        ],
      );
      game = ShootoutEngine.commit(
        game,
        const ConcedeFrame(slot: 1),
        now: start.add(const Duration(seconds: 1)),
      ).game;
      final shootout = _MemoryShootoutRepository([game]);

      await tester.pumpWidget(
        MaterialApp(
          home: StatisticsScreen(
            account: const PlayerAccount(
              id: 'player-1',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            matches: MemoryMatchRepository(),
            doubles: MemoryDoublesRepository(),
            shootoutStore: shootout,
            hasPremiumAccess: true,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Shootout'));
      await tester.tap(find.text('Shootout'));
      await tester.pumpAndSettle();

      expect(find.text('1 wins · 0 losses'), findsOneWidget);
      expect(find.text('No completed results yet.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Century dashboards show only recorded action timing', (
    tester,
  ) async {
    var century = CenturyMatchState.start(
      id: 'century-timing',
      createdBy: 'player-1',
      players: const [
        (id: 'player-1', name: 'Player One', target: 2),
        (id: 'guest', name: 'Guest', target: 2),
      ],
      targetMode: CenturyTargetMode.individual,
      redInPlay: false,
      random: math.Random(4),
    );
    final centuryScorer = century.currentPlayer!.id;
    final centuryPot = CenturyEngine.apply(
      century,
      const CenturyPot(CenturyBall.yellow),
      eventId: 'century-pot',
      now: DateTime.utc(2026, 12, 1),
      shotDurationMs: 1250,
    );
    century = (centuryPot as CenturyAccepted).state;
    expect(century.matchEnded, isTrue);
    expect(
      CenturyPersonalStatistics.fromMatches([
        century,
      ], centuryScorer).timedActions,
      1,
    );
    var team = TeamCenturyMatch.start(
      id: 'team-century-timing',
      createdBy: centuryScorer,
      participants: [
        (id: centuryScorer, name: 'Player One', team: TeamCenturySide.a),
        (id: 'opponent', name: 'Opponent', team: TeamCenturySide.b),
      ],
      teamAName: 'A',
      teamBName: 'B',
      target: 2,
      redInPlay: false,
    );
    final teamPot = TeamCenturyEngine.apply(
      team,
      const TeamCenturyPot(CenturyBall.yellow),
      eventId: 'team-pot',
      now: DateTime.utc(2026, 12, 2),
      shotDurationMs: 2500,
    );
    team = (teamPot as TeamCenturyAccepted).state;
    expect(team.matchEnded, isTrue);
    expect(
      TeamCenturyPersonalStatistics.fromMatches([
        team,
      ], centuryScorer).timedActions,
      1,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: StatisticsScreen(
          account: PlayerAccount(
            id: centuryScorer,
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          matches: MemoryMatchRepository(),
          doubles: MemoryDoublesRepository(),
          centuryStore: _MemoryCenturyRepository([century]),
          teamCenturyStore: _MemoryTeamCenturyRepository([team]),
          hasPremiumAccess: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Century'));
    await tester.tap(find.text('Century'));
    await tester.pumpAndSettle();
    expect(find.text('Century action timing'), findsOneWidget);
    expect(find.text('1.3s'), findsWidgets);

    await tester.ensureVisible(find.text('Team Century'));
    await tester.tap(find.text('Team Century'));
    await tester.pumpAndSettle();
    expect(find.text('Team Century action timing'), findsOneWidget);
    expect(find.text('2.5s'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Doubles dashboard shows scorer-recorded action timing', (
    tester,
  ) async {
    final doubles = MemoryDoublesRepository();
    var match = await doubles.startMatch(
      createdBy: 'player-1',
      mode: DoublesMode.v1,
      bestOf: 3,
      players: [
        for (var slot = 0; slot < 4; slot++)
          DoublesPlayer(
            slot: slot,
            displayName: 'Player $slot',
            isGuest: false,
            userId: slot == 0 ? 'player-1' : 'player-$slot',
          ),
      ],
    );
    match = (await doubles.commit(
      match,
      const PotBall(SnookerBall.red),
      shotDurationMs: 1500,
    )).match!;
    match = (await doubles.commit(
      match,
      const PotBall(SnookerBall.black),
      shotDurationMs: 2500,
    )).match!;

    await tester.pumpWidget(
      MaterialApp(
        home: StatisticsScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          matches: MemoryMatchRepository(),
          doubles: doubles,
          hasPremiumAccess: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final v1Chip = find.text('Doubles V1').first;
    await tester.ensureVisible(v1Chip);
    await tester.tap(v1Chip);
    await tester.pumpAndSettle();

    expect(find.text('Recorded action timing'), findsOneWidget);
    expect(find.text('Timed events'), findsOneWidget);
    expect(find.text('1.5s'), findsOneWidget);
    expect(find.text('2.5s'), findsOneWidget);
    expect(
      find.textContaining('not precision physical-shot measurement'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('Doubles timing explains when no event durations are recorded', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: StatisticsScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          matches: MemoryMatchRepository(),
          doubles: MemoryDoublesRepository(),
          hasPremiumAccess: true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    final v1Chip = find.text('Doubles V1').first;
    await tester.ensureVisible(v1Chip);
    await tester.tap(v1Chip);
    await tester.pumpAndSettle();

    expect(find.text('Recorded action timing'), findsOneWidget);
    expect(
      find.text(
        'No scorer-recorded timing values are available in this Doubles history yet.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Free statistics expose only basic Standard and Doubles metrics',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: StatisticsScreen(
            account: const PlayerAccount(
              id: 'player-free',
              email: 'free@example.test',
              displayName: 'Free Player',
              username: 'free_player',
            ),
            matches: MemoryMatchRepository(),
            doubles: MemoryDoublesRepository(),
            hasPremiumAccess: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Basic Standard Snooker and Doubles statistics'),
        findsOneWidget,
      );
      expect(find.text('Completed matches by mode'), findsNothing);
      expect(find.text('Your Performance'), findsNothing);
      expect(find.text('Highest break'), findsNothing);
      expect(find.text('View Rankings'), findsNothing);
    },
  );

  testWidgets('Home ranking indicator uses verified eligibility count', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.invalid',
            displayName: 'Player One',
            username: 'playerone',
          ),
          matches: MemoryMatchRepository(),
          hasPremiumAccess: true,
          verifiedSnookerEligibleMatches: 7,
        ),
      ),
    );

    expect(find.text('Snooker ranking eligibility'), findsOneWidget);
    expect(find.text('7 / 20'), findsOneWidget);
  });

  testWidgets('does not fabricate ratings when server policy is unconfigured', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VerifiedRankingsScreen(
          repository: _FakeRankingsRepository(configured: false),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('has not approved an initial rating or K-factor'),
      findsOneWidget,
    );
    expect(find.text('Verified player'), findsNothing);
  });

  testWidgets('rankings explains a verified Premium access denial', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VerifiedRankingsScreen(
          repository: _ErrorRankingsRepository(
            const RankingsRequestException(
              'Rankings require an active verified Premium entitlement.',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Rankings require an active verified Premium entitlement.'),
      findsOneWidget,
    );
  });

  testWidgets('rankings distinguishes service failure from entitlement denial', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VerifiedRankingsScreen(
          repository: _ErrorRankingsRepository(
            const RankingsRequestException(
              'The verified rankings service is temporarily unavailable.',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('The verified rankings service is temporarily unavailable.'),
      findsOneWidget,
    );
    expect(
      find.text('Rankings require an active verified Premium entitlement.'),
      findsNothing,
    );
  });

  testWidgets('renders verified category leaderboard and own rating history', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: VerifiedRankingsScreen(
          repository: _FakeRankingsRepository(configured: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Verified player'), findsOneWidget);
    expect(find.text('Your rating history'), findsOneWidget);
    expect(find.text('+16.0'), findsOneWidget);
  });

  testWidgets(
    'overall displays eligibility without inventing a cross-mode rating',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: VerifiedRankingsScreen(
            repository: _FakeRankingsRepository(configured: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Overall eligibility'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Overall tracks eligibility only'),
        findsOneWidget,
      );
      expect(find.text('Verified player'), findsNothing);
    },
  );
}
