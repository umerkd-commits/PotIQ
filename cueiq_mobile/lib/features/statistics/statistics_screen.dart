import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import '../authentication/auth_repository.dart';
import '../century/data/century_store.dart';
import '../century/domain/century_game.dart';
import '../doubles/data/doubles_repository.dart';
import '../doubles/data/doubles_records.dart';
import '../doubles/domain/doubles_stats.dart';
import '../doubles/domain/doubles_state.dart';
import '../points/data/points_match_repository.dart';
import '../points/domain/points_game.dart';
import '../shootout/data/shootout_store.dart';
import '../shootout/domain/shootout_game.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/domain/snooker_stats.dart';
import '../team_century/data/team_century_store.dart';
import '../team_century/domain/team_century_game.dart';
import 'domain/mode_statistics.dart';
import 'rankings_repository.dart';
import 'verified_rankings_screen.dart';

/// Account-scoped statistics computed from records already available to this
/// device. This deliberately does not claim to be a global leaderboard.
class StatisticsScreen extends StatefulWidget {
  const StatisticsScreen({
    super.key,
    required this.account,
    required this.matches,
    required this.doubles,
    this.pointsStore,
    this.centuryStore,
    this.teamCenturyStore,
    this.shootoutStore,
    this.rankingsRepository,
    this.hasPremiumAccess = false,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final DoublesRepository doubles;
  final PointsMatchRepository? pointsStore;
  final CenturyRepository? centuryStore;
  final TeamCenturyRepository? teamCenturyStore;
  final ShootoutRepository? shootoutStore;
  final RankingsRepository? rankingsRepository;
  final bool hasPremiumAccess;

  @override
  State<StatisticsScreen> createState() => _StatisticsScreenState();
}

class _StatisticsScreenState extends State<StatisticsScreen> {
  int? _dateRangeDays;
  _PerformanceMode _selectedMode = _PerformanceMode.standard;
  late Future<_StatisticsData> _data = _load();

  Future<_StatisticsData> _load() async {
    final id = widget.account.id;
    final standard = await _safe(() => widget.matches.listMatches(id));
    final v1 = await _safe(
      () => widget.doubles.listMatches(id, DoublesMode.v1),
    );
    final v2 = await _safe(
      () => widget.doubles.listMatches(id, DoublesMode.v2),
    );
    final points = widget.pointsStore == null
        ? const <PointsGameState>[]
        : await _safe<PointsGameState>(widget.pointsStore!.loadAll);
    final century = widget.centuryStore == null
        ? const <CenturyMatchState>[]
        : await _safe<CenturyMatchState>(widget.centuryStore!.loadAll);
    final teamCentury = widget.teamCenturyStore == null
        ? const <TeamCenturyMatch>[]
        : await _safe<TeamCenturyMatch>(widget.teamCenturyStore!.loadAll);
    final shootout = widget.shootoutStore == null
        ? const <ShootoutGame>[]
        : await _safe<ShootoutGame>(widget.shootoutStore!.loadAll);
    final rankingProgress = <VerifiedRankingSnapshot>[];
    if (widget.hasPremiumAccess && widget.rankingsRepository != null) {
      for (final category in const [
        PotIQRankingCategory.standardSnooker,
        PotIQRankingCategory.doublesV1,
        PotIQRankingCategory.doublesV2,
      ]) {
        try {
          rankingProgress.add(
            await widget.rankingsRepository!.loadMyHistory(category),
          );
        } catch (_) {
          // Progress depends on verified server history; never infer it locally.
        }
      }
    }
    final standardMatches = standard ?? const <SnookerMatch>[];
    final v1Matches = v1 ?? const <DoublesMatchRecord>[];
    final v2Matches = v2 ?? const <DoublesMatchRecord>[];

    final standardCompleted = standardMatches
        .where((m) => m.state.matchOver && m.players.any((p) => p.userId == id))
        .toList();
    final v1Completed = v1Matches
        .where((m) => m.state.matchOver && m.players.any((p) => p.userId == id))
        .toList();
    final v2Completed = v2Matches
        .where((m) => m.state.matchOver && m.players.any((p) => p.userId == id))
        .toList();
    final centuryCompleted = (century ?? const <CenturyMatchState>[])
        .where((m) => m.matchEnded && m.playerById(id) != null)
        .toList();
    final teamCompleted = (teamCentury ?? const <TeamCenturyMatch>[])
        .where((m) => m.matchEnded && m.players.any((p) => p.id == id))
        .toList();
    final pointsCompleted = (points ?? const <PointsGameState>[])
        .where((m) => m.matchEnded && m.participants.any((p) => p.id == id))
        .toList();
    final shootoutCompleted = (shootout ?? const <ShootoutGame>[])
        .where(
          (m) => m.isComplete && m.match.players.any((p) => p.userId == id),
        )
        .toList();

    return _StatisticsData(
      standard: standard,
      v1: v1,
      v2: v2,
      standardCompleted: standardCompleted.length,
      v1Completed: v1Completed.length,
      v2Completed: v2Completed.length,
      centuryCompleted: centuryCompleted.length,
      teamCompleted: teamCompleted.length,
      pointsCompleted: pointsCompleted.length,
      shootoutCompleted: shootoutCompleted.length,
      hasError:
          standard == null ||
          v1 == null ||
          v2 == null ||
          points == null ||
          century == null ||
          teamCentury == null ||
          shootout == null,
      centuryStats: CenturyPersonalStatistics.fromMatches(
        century ?? const <CenturyMatchState>[],
        id,
      ),
      teamCenturyStats: TeamCenturyPersonalStatistics.fromMatches(
        teamCentury ?? const <TeamCenturyMatch>[],
        id,
      ),
      pointsStats: PointsPersonalStatistics.fromMatches(
        points ?? const <PointsGameState>[],
        id,
      ),
      shootoutStats: ShootoutPersonalStatistics.fromGames(
        shootout ?? const <ShootoutGame>[],
        'user:$id',
      ),
      rankingProgress: rankingProgress,
      centuryMatches: century ?? const <CenturyMatchState>[],
      teamCenturyMatches: teamCentury ?? const <TeamCenturyMatch>[],
      pointsMatches: points ?? const <PointsGameState>[],
      shootoutGames: shootout ?? const <ShootoutGame>[],
    );
  }

  Future<List<T>?> _safe<T>(Future<List<T>> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Statistics')),
    body: PotiqPageBackground(
      child: FutureBuilder<_StatisticsData>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data == null) {
            return const Center(child: Text('Statistics could not be loaded.'));
          }
          final data = snapshot.data!;
          final cutoff = _dateRangeDays == null
              ? null
              : DateTime.now().subtract(Duration(days: _dateRangeDays!));
          final standardInRange = (data.standard ?? const <SnookerMatch>[])
              .where(
                (match) => cutoff == null || !match.startedAt.isBefore(cutoff),
              )
              .toList();
          final v1InRange = (data.v1 ?? const <DoublesMatchRecord>[])
              .where(
                (match) => cutoff == null || !match.startedAt.isBefore(cutoff),
              )
              .toList();
          final v2InRange = (data.v2 ?? const <DoublesMatchRecord>[])
              .where(
                (match) => cutoff == null || !match.startedAt.isBefore(cutoff),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
            children: [
              if (widget.hasPremiumAccess) ...[
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => VerifiedRankingsScreen(
                        repository: widget.rankingsRepository,
                      ),
                    ),
                  ),
                  icon: const Icon(Icons.leaderboard_outlined),
                  label: const Text('View Rankings'),
                ),
                const SizedBox(height: 12),
              ] else
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text('Basic Standard Snooker and Doubles statistics'),
                ),
              if (data.hasError)
                _Notice(
                  text: 'Some account history could not be loaded. Retry to refresh.',
                  onRetry: () => setState(() => _data = _load()),
                ),
              if (widget.hasPremiumAccess) ...[
                Text(
                  'Your Performance',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(
                  '${_selectedMode.label.toUpperCase()} · ${_dateRangeDays == null ? 'ALL TIME' : 'LAST $_dateRangeDays DAYS'}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: PotiqColors.textSecondary,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final mode in _PerformanceMode.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(mode.label),
                            selected: _selectedMode == mode,
                            onSelected: (_) =>
                                setState(() => _selectedMode = mode),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final range in <(String, int?)>[
                      ('30 days', 30),
                      ('90 days', 90),
                      ('All time', null),
                    ])
                      ChoiceChip(
                        label: Text(range.$1),
                        selected: _dateRangeDays == range.$2,
                        onSelected: (_) =>
                            setState(() => _dateRangeDays = range.$2),
                      ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 4, bottom: 12),
                  child: Text(
                    'Date range applies to Standard and Doubles records. Other mode records are shown all time.',
                  ),
                ),
                if (_selectedMode == _PerformanceMode.standard &&
                    data.standard != null)
                  _SnookerPerformanceDashboard(
                    title: 'Standard Snooker',
                    matches: standardInRange,
                    userId: widget.account.id,
                  ),
                if (_selectedMode == _PerformanceMode.doublesV1 &&
                    data.v1 != null)
                  _DoublesPerformanceDashboard(
                    title: 'Doubles V1',
                    matches: v1InRange,
                    userId: widget.account.id,
                  ),
                if (_selectedMode == _PerformanceMode.doublesV2 &&
                    data.v2 != null)
                  _DoublesPerformanceDashboard(
                    title: 'Doubles V2',
                    matches: v2InRange,
                    userId: widget.account.id,
                  ),
                if (_selectedMode.index <= _PerformanceMode.doublesV2.index)
                  _RankingEligibilityGrid(progress: data.rankingProgress),
                if (_selectedMode.index >= _PerformanceMode.century.index)
                  _LocalModePerformanceDashboard(
                    mode: _selectedMode,
                    data: data,
                    userId: widget.account.id,
                  ),
                const SizedBox(height: 12),
              ],
              if (data.standard != null)
                _StandardCard(
                  stats: PlayerStatistics.fromMatches(
                    widget.hasPremiumAccess ? standardInRange : data.standard!,
                    'user:${widget.account.id}',
                  ),
                  premium: widget.hasPremiumAccess,
                ),
              if (data.v1 != null)
                if (widget.hasPremiumAccess)
                  _DoublesCard(
                    title: 'Doubles Snooker V1',
                    stats: DoublesStatistics.fromMatches(
                      v1InRange,
                      widget.account.id,
                    ),
                  )
                else
                  _DoublesBasicCard(
                    title: 'Doubles Snooker V1',
                    matches: data.v1!,
                    userId: widget.account.id,
                  ),
              if (data.v2 != null)
                if (widget.hasPremiumAccess)
                  _DoublesCard(
                    title: 'Doubles Snooker V2',
                    stats: DoublesStatistics.fromMatches(
                      v2InRange,
                      widget.account.id,
                    ),
                  )
                else
                  _DoublesBasicCard(
                    title: 'Doubles Snooker V2',
                    matches: data.v2!,
                    userId: widget.account.id,
                  ),
            ],
          );
        },
      ),
    ),
  );
}

class _StatisticsData {
  const _StatisticsData({
    required this.standard,
    required this.v1,
    required this.v2,
    required this.standardCompleted,
    required this.v1Completed,
    required this.v2Completed,
    required this.centuryCompleted,
    required this.teamCompleted,
    required this.pointsCompleted,
    required this.shootoutCompleted,
    required this.hasError,
    required this.centuryStats,
    required this.teamCenturyStats,
    required this.pointsStats,
    required this.shootoutStats,
    required this.rankingProgress,
    required this.centuryMatches,
    required this.teamCenturyMatches,
    required this.pointsMatches,
    required this.shootoutGames,
  });
  final List<SnookerMatch>? standard;
  final List<DoublesMatchRecord>? v1;
  final List<DoublesMatchRecord>? v2;
  final int standardCompleted;
  final int v1Completed;
  final int v2Completed;
  final int centuryCompleted;
  final int teamCompleted;
  final int pointsCompleted;
  final int shootoutCompleted;
  final bool hasError;
  final CenturyPersonalStatistics centuryStats;
  final TeamCenturyPersonalStatistics teamCenturyStats;
  final PointsPersonalStatistics pointsStats;
  final ShootoutPersonalStatistics shootoutStats;
  final List<VerifiedRankingSnapshot> rankingProgress;
  final List<CenturyMatchState> centuryMatches;
  final List<TeamCenturyMatch> teamCenturyMatches;
  final List<PointsGameState> pointsMatches;
  final List<ShootoutGame> shootoutGames;
}

class _StandardCard extends StatelessWidget {
  const _StandardCard({required this.stats, required this.premium});
  final PlayerStatistics stats;
  final bool premium;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Standard Snooker',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            '${stats.matchesPlayed} played · ${stats.matchesWon} won · ${stats.matchesLost} lost',
          ),
          Text(
            '${stats.matchesPlayed} played · ${stats.matchesWon} won · ${stats.matchesLost} lost',
          ),
          Text('${_percent(stats.winPercentage)} win rate'),
          if (premium) ...[
            Text('Frames ${stats.framesWon}-${stats.framesLost}'),
            Text(
              'Highest break ${stats.highestBreak} · average break ${stats.averageBreak?.toStringAsFixed(1) ?? '—'}',
            ),
            Text(
              'Fouls ${stats.fouls} · safeties ${stats.safeties} · missed pots ${stats.missedPots}',
            ),
            Text(
              'Snookers laid ${stats.snookersLaid} · successful escapes ${stats.successfulEscapes}/${stats.escapeAttempts}',
            ),
          ],
        ],
      ),
    ),
  );
}

class _DoublesCard extends StatelessWidget {
  const _DoublesCard({required this.title, required this.stats});
  final String title;
  final DoublesStatistics stats;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            '${stats.matchesPlayed} played · ${stats.matchesWon} partnership wins',
          ),
          Text(
            '${stats.framesWon} frames won · ${stats.pointsScored} individual points',
          ),
          Text(
            'Highest individual break ${stats.highestBreak} · ${stats.fouls} fouls',
          ),
        ],
      ),
    ),
  );
}

class _SnookerPerformanceDashboard extends StatelessWidget {
  const _SnookerPerformanceDashboard({
    required this.title,
    required this.matches,
    required this.userId,
  });

  final String title;
  final List<SnookerMatch> matches;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final stats = PlayerStatistics.fromMatches(matches, 'user:$userId');
    final outcomes = <bool>[];
    final recentMatches =
        matches
            .where(
              (match) =>
                  match.state.matchOver &&
                  match.state.matchWinner != null &&
                  _standardSlot(match, userId) != null,
            )
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    for (final match in recentMatches) {
      outcomes.add(match.state.matchWinner == _standardSlot(match, userId));
    }
    final breaks = <int>[];
    for (final match in matches) {
      final slot = _standardSlot(match, userId);
      if (slot == null) continue;
      breaks.addAll(
        match.state.breaks
            .where((entry) => entry.playerSlot == slot)
            .map((entry) => entry.points),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        _MetricGrid(
          items: [
            _MetricItem(
              'Played',
              '${stats.matchesPlayed}',
              Icons.sports_score_outlined,
            ),
            _MetricItem(
              'Win rate',
              _percent(stats.winPercentage),
              Icons.trending_up,
            ),
            _MetricItem(
              'Highest break',
              '${stats.highestBreak}',
              Icons.emoji_events_outlined,
            ),
            _MetricItem('Pots', '${stats.pots}', Icons.circle_outlined),
          ],
        ),
        const SizedBox(height: 10),
        _ChartCard(
          title: 'Performance progression',
          subtitle: 'Cumulative win rate from completed saved matches',
          child: _TrendChart(values: _cumulativeRate(outcomes)),
        ),
        _ChartCard(
          title: 'Match outcomes',
          subtitle: '${stats.matchesWon} wins · ${stats.matchesLost} losses',
          child: _WinLossDonut(
            wins: stats.matchesWon,
            losses: stats.matchesLost,
          ),
        ),
        _ChartCard(
          title: 'Break milestones',
          subtitle: 'Completed breaks in this date range',
          child: _BreakBars(values: _breakBuckets(breaks)),
        ),
        _RecentFormCard(outcomes: outcomes),
        _PersonalBestCard(highestBreak: stats.highestBreak),
        _FlukeTacticalCard(
          flukedPots: stats.flukedPots,
          flukeRate: stats.flukedPotRate,
          safeties: stats.safeties,
          snookersLaid: stats.snookersLaid,
          escapeAttempts: stats.escapeAttempts,
          successfulEscapes: stats.successfulEscapes,
        ),
        if (stats.timedShots > 0)
          _ShotTimingCard(
            title: 'Recorded action timing',
            subtitle: 'Elapsed time attached to scoring-event entry; not precision physical-shot measurement.',
            timedEvents: stats.timedShots,
            averageMs: stats.averageShotMs,
            medianMs: stats.medianShotMs,
            fastestMs: stats.fastestShotMs,
            slowestMs: stats.slowestShotMs,
            historyMs: stats.timingTrendMs,
          ),
        _StandardHeadToHead(matches: recentMatches, userId: userId),
        const SizedBox(height: 14),
      ],
    );
  }
}

class _DoublesPerformanceDashboard extends StatelessWidget {
  const _DoublesPerformanceDashboard({
    required this.title,
    required this.matches,
    required this.userId,
  });

  final String title;
  final List<DoublesMatchRecord> matches;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final stats = DoublesStatistics.fromMatches(matches, userId);
    final eventInsights = DoublesEventInsights.fromMatches(matches, userId);
    final completed =
        matches
            .where(
              (match) =>
                  match.state.matchOver &&
                  match.state.matchWinner != null &&
                  _doublesSlot(match, userId) != null,
            )
            .toList()
          ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final outcomes = [
      for (final match in completed)
        match.state.matchWinner ==
            DoublesRotation.teamOf(_doublesSlot(match, userId)!),
    ];
    final losses = completed.length - stats.matchesWon;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        _MetricGrid(
          items: [
            _MetricItem(
              'Played',
              '${stats.matchesPlayed}',
              Icons.groups_outlined,
            ),
            _MetricItem(
              'Win rate',
              _percent(
                stats.matchesPlayed == 0
                    ? null
                    : stats.matchesWon / stats.matchesPlayed,
              ),
              Icons.trending_up,
            ),
            _MetricItem(
              'Team wins',
              '${stats.matchesWon}',
              Icons.emoji_events_outlined,
            ),
            _MetricItem(
              'Points contributed',
              '${stats.pointsScored}',
              Icons.scoreboard_outlined,
            ),
          ],
        ),
        const SizedBox(height: 10),
        _ChartCard(
          title: 'Performance progression',
          subtitle: 'Cumulative win rate from completed saved matches',
          child: _TrendChart(values: _cumulativeRate(outcomes)),
        ),
        _ChartCard(
          title: 'Partnership outcomes',
          subtitle: '${stats.matchesWon} wins · $losses losses',
          child: _WinLossDonut(wins: stats.matchesWon, losses: losses),
        ),
        _RecentFormCard(outcomes: outcomes),
        _StatsCard(
          title: 'Fluke and tactical play',
          rows: [
            '${eventInsights.flukedPots} fluked of ${eventInsights.pots} individually annotated pots · ${_percent(eventInsights.flukeRate)}',
            '${eventInsights.safeties} safety actions recorded',
          ],
        ),
        if (eventInsights.timedActionCount > 0)
          _ShotTimingCard(
            title: 'Recorded action timing',
            subtitle: 'Elapsed time attached to Doubles event entry; not precision physical-shot measurement.',
            timedEvents: eventInsights.timedActionCount,
            averageMs: eventInsights.averageActionDurationMs,
            medianMs: eventInsights.medianActionDurationMs,
            fastestMs: eventInsights.fastestActionDurationMs,
            slowestMs: eventInsights.longestActionDurationMs,
            historyMs: eventInsights.actionDurationHistoryMs,
          )
        else
          const _StatsCard(
            title: 'Recorded action timing',
            rows: [
              'No scorer-recorded timing values are available in this Doubles history yet.',
            ],
          ),
        _DoublesHeadToHead(matches: completed, userId: userId),
        const SizedBox(height: 14),
      ],
    );
  }
}

enum _PerformanceMode {
  standard('Standard'),
  doublesV1('Doubles V1'),
  doublesV2('Doubles V2'),
  century('Century'),
  teamCentury('Team Century'),
  shootout('Shootout'),
  points('Points');

  const _PerformanceMode(this.label);
  final String label;
}

/// Performance views for the independent local modes. Every series is built
/// from completed records and effective frame settlements already on device.
class _LocalModePerformanceDashboard extends StatelessWidget {
  const _LocalModePerformanceDashboard({
    required this.mode,
    required this.data,
    required this.userId,
  });

  final _PerformanceMode mode;
  final _StatisticsData data;
  final String userId;

  @override
  Widget build(BuildContext context) {
    final kpis = <_MetricItem>[];
    List<bool?> outcomes = const [];
    List<double> progression = const [];
    var donutWins = 0;
    var donutLosses = 0;
    var donutNeutral = 0;
    List<int> milestones = const [];
    List<String> milestoneLabels = const [];
    var milestoneTitle = 'Performance milestones';
    var subtitle = 'From completed saved match records';

    switch (mode) {
      case _PerformanceMode.century:
        final matches =
            data.centuryMatches
                .where(
                  (match) =>
                      match.matchEnded && match.playerById(userId) != null,
                )
                .toList()
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final completed = [
          for (final match in matches) match.playerById(userId)!.completed,
        ];
        outcomes = completed;
        donutWins = completed.where((value) => value).length;
        donutLosses = completed.length - donutWins;
        progression = _cumulativeRate(completed);
        kpis.addAll([
          _MetricItem(
            'Matches',
            '${matches.length}',
            Icons.sports_score_outlined,
          ),
          _MetricItem('Targets reached', '$donutWins', Icons.flag_outlined),
          _MetricItem(
            'Pot points',
            '${data.centuryStats.pointsScored}',
            Icons.scoreboard_outlined,
          ),
          _MetricItem(
            'Pots',
            '${data.centuryStats.pots}',
            Icons.circle_outlined,
          ),
        ]);
        final completionPercentages = [
          for (final match in matches)
            () {
              final player = match.playerById(userId)!;
              return player.target <= 0
                  ? 0
                  : player.score * 100 ~/ player.target;
            }(),
        ];
        milestones = [
          for (final threshold in [25, 50, 75, 100])
            completionPercentages.where((value) => value >= threshold).length,
        ];
        milestoneLabels = const [
          '25% target',
          '50% target',
          '75% target',
          'Target',
        ];
        milestoneTitle = 'Target progress';
        subtitle =
            'Matches where your recorded score reached each target stage';
      case _PerformanceMode.teamCentury:
        final matches =
            data.teamCenturyMatches
                .where(
                  (match) =>
                      match.matchEnded && match.playerById(userId) != null,
                )
                .toList()
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        outcomes = [
          for (final match in matches)
            match.winner == match.playerById(userId)!.team,
        ];
        donutWins = outcomes.where((value) => value == true).length;
        donutLosses = outcomes.length - donutWins;
        progression = _cumulativeRate(outcomes);
        kpis.addAll([
          _MetricItem('Matches', '${matches.length}', Icons.groups_outlined),
          _MetricItem('Team wins', '$donutWins', Icons.emoji_events_outlined),
          _MetricItem(
            'Points contributed',
            '${data.teamCenturyStats.pointsContributed}',
            Icons.scoreboard_outlined,
          ),
          _MetricItem(
            'Pots',
            '${data.teamCenturyStats.pots}',
            Icons.circle_outlined,
          ),
        ]);
        final completionPercentages = [
          for (final match in matches)
            () {
              final score = match.playerById(userId)!.score;
              return match.target <= 0 ? 0 : score * 100 ~/ match.target;
            }(),
        ];
        milestones = [
          for (final threshold in [25, 50, 75, 100])
            completionPercentages.where((value) => value >= threshold).length,
        ];
        milestoneLabels = const [
          '25% target',
          '50% target',
          '75% target',
          'Target',
        ];
        milestoneTitle = 'Personal target progress';
      case _PerformanceMode.shootout:
        final games =
            data.shootoutGames
                .where(
                  (game) =>
                      game.isComplete &&
                      _standardSlot(game.match, userId) != null,
                )
                .toList()
              ..sort((a, b) => a.match.startedAt.compareTo(b.match.startedAt));
        outcomes = [
          for (final game in games)
            if (game.resultWinnerSlot == null)
              null
            else
              game.resultWinnerSlot == _standardSlot(game.match, userId),
        ];
        donutWins = outcomes.where((value) => value == true).length;
        donutLosses = outcomes.where((value) => value == false).length;
        donutNeutral = outcomes.where((value) => value == null).length;
        progression = _cumulativeRate(outcomes);
        final stats = data.shootoutStats.snooker;
        kpis.addAll([
          _MetricItem(
            'Matches',
            '${stats.matchesPlayed}',
            Icons.sports_score_outlined,
          ),
          _MetricItem(
            'Win rate',
            _percent(stats.winPercentage),
            Icons.trending_up,
          ),
          _MetricItem(
            'Highest break',
            '${stats.highestBreak}',
            Icons.local_fire_department_outlined,
          ),
          _MetricItem(
            'Timeouts',
            '${data.shootoutStats.timeouts}',
            Icons.timer_outlined,
          ),
        ]);
        final slotBreaks = <int>[];
        for (final game in games) {
          final slot = _standardSlot(game.match, userId);
          if (slot == null) continue;
          slotBreaks.addAll(
            game.match.state.breaks
                .where((entry) => entry.playerSlot == slot)
                .map((entry) => entry.points),
          );
        }
        milestones = _breakBuckets(slotBreaks);
        milestoneLabels = const ['0–19', '20–49', '50–99', '100+'];
        milestoneTitle = 'Break milestones';
      case _PerformanceMode.points:
        final matches =
            data.pointsMatches
                .where(
                  (match) =>
                      match.matchEnded &&
                      match.participants.any((p) => p.id == userId),
                )
                .toList()
              ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
        final differences = <int>[
          for (final match in matches)
            for (final frame in match.settlement.history)
              if (frame.circularDifferences.containsKey(userId))
                frame.circularDifferences[userId]!,
        ];
        donutWins = differences.where((value) => value > 0).length;
        donutLosses = differences.where((value) => value < 0).length;
        donutNeutral = differences.where((value) => value == 0).length;
        outcomes = [
          for (final value in differences.where((value) => value != 0))
            value > 0,
        ];
        progression = _normalizeSigned(differences);
        final totalDifference = differences.fold<int>(
          0,
          (sum, value) => sum + value,
        );
        kpis.addAll([
          _MetricItem(
            'Matches',
            '${matches.length}',
            Icons.sports_score_outlined,
          ),
          _MetricItem(
            'Frames settled',
            '${differences.length}',
            Icons.view_timeline_outlined,
          ),
          _MetricItem(
            'Net frame points',
            '$totalDifference',
            Icons.account_balance_wallet_outlined,
          ),
          _MetricItem(
            'Pots',
            '${data.pointsStats.pots}',
            Icons.circle_outlined,
          ),
        ]);
        milestones = [
          differences.where((value) => value > 0).length,
          differences.where((value) => value == 0).length,
          differences.where((value) => value < 0).length,
        ];
        milestoneLabels = const ['Positive', 'Zero', 'Negative'];
        milestoneTitle = 'Circular frame outcomes';
        subtitle =
            'Actual frame differences; T and club-bill amounts are excluded';
      case _PerformanceMode.standard ||
          _PerformanceMode.doublesV1 ||
          _PerformanceMode.doublesV2:
        return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricGrid(items: kpis),
        const SizedBox(height: 10),
        _ChartCard(
          title: mode == _PerformanceMode.points
              ? 'Frame performance'
              : 'Performance progression',
          subtitle: mode == _PerformanceMode.points
              ? 'Signed circular difference per settled frame'
              : 'Cumulative success rate from completed saved matches',
          child: _TrendChart(values: progression),
        ),
        _ChartCard(
          title: mode == _PerformanceMode.points
              ? 'Frame balance outcomes'
              : 'Match outcomes',
          subtitle: mode == _PerformanceMode.points
              ? '$donutWins positive · $donutNeutral zero · $donutLosses negative'
              : mode == _PerformanceMode.shootout && donutNeutral > 0
              ? '$donutWins wins · $donutLosses losses · $donutNeutral draws'
              : '$donutWins wins · $donutLosses losses',
          child: _WinLossDonut(
            wins: donutWins,
            losses: donutLosses,
            neutral: mode == _PerformanceMode.shootout ? donutNeutral : 0,
          ),
        ),
        _ChartCard(
          title: milestoneTitle,
          subtitle: subtitle,
          child: _MilestoneBars(values: milestones, labels: milestoneLabels),
        ),
        _RecentFormCard(outcomes: outcomes),
        if (mode == _PerformanceMode.century)
          _StatsCard(
            title: 'Recorded gameplay',
            rows: [
              '${data.centuryStats.fouls} fouls · ${data.centuryStats.misses} misses',
              '${data.centuryStats.redMisses} red misses',
            ],
          ),
        if (mode == _PerformanceMode.teamCentury)
          _StatsCard(
            title: 'Recorded gameplay',
            rows: [
              '${data.teamCenturyStats.fouls} fouls · ${data.teamCenturyStats.deductions} deductions',
            ],
          ),
        if (mode == _PerformanceMode.century &&
            data.centuryStats.timedActions > 0)
          _ShotTimingCard(
            title: 'Century action timing',
            subtitle: 'Elapsed time attached to local scoring-event entry; not precision physical-shot measurement.',
            timedEvents: data.centuryStats.timedActions,
            averageMs: data.centuryStats.averageActionMs,
            medianMs: data.centuryStats.medianActionMs,
            fastestMs: data.centuryStats.fastestActionMs,
            slowestMs: data.centuryStats.longestActionMs,
            historyMs: data.centuryStats.actionDurationHistoryMs,
          ),
        if (mode == _PerformanceMode.teamCentury &&
            data.teamCenturyStats.timedActions > 0)
          _ShotTimingCard(
            title: 'Team Century action timing',
            subtitle: 'Elapsed time attached to local scoring-event entry; not precision physical-shot measurement.',
            timedEvents: data.teamCenturyStats.timedActions,
            averageMs: data.teamCenturyStats.averageActionMs,
            medianMs: data.teamCenturyStats.medianActionMs,
            fastestMs: data.teamCenturyStats.fastestActionMs,
            slowestMs: data.teamCenturyStats.longestActionMs,
            historyMs: data.teamCenturyStats.actionDurationHistoryMs,
          ),
        if (mode == _PerformanceMode.points)
          _StatsCard(
            title: 'Recorded gameplay',
            rows: [
              '${data.pointsStats.fouls} fouls · ${data.pointsStats.replayPointsDeducted} replay points deducted from you',
              '${data.pointsStats.flukedPots} fluked pots · ${data.pointsStats.safeties} safety shots · ${data.pointsStats.snookersLaid} snookers laid recorded',
            ],
          ),
        if (mode == _PerformanceMode.points && data.pointsStats.timedShots > 0)
          _ShotTimingCard(
            title: 'Points Mode shot timing',
            subtitle: 'Elapsed time attached to local scoring events; not precision physical-shot measurement.',
            timedEvents: data.pointsStats.timedShots,
            averageMs: data.pointsStats.averageShotMs,
            medianMs: data.pointsStats.medianShotMs,
            fastestMs: data.pointsStats.fastestShotMs,
            slowestMs: data.pointsStats.slowestShotMs,
            historyMs: data.pointsStats.timingTrendMs,
          ),
        if (mode == _PerformanceMode.shootout) ...[
          _FlukeTacticalCard(
            flukedPots: data.shootoutStats.snooker.flukedPots,
            flukeRate: data.shootoutStats.snooker.flukedPotRate,
            safeties: data.shootoutStats.snooker.safeties,
            snookersLaid: data.shootoutStats.snooker.snookersLaid,
            escapeAttempts: data.shootoutStats.snooker.escapeAttempts,
            successfulEscapes: data.shootoutStats.snooker.successfulEscapes,
          ),
          if (data.shootoutStats.snooker.timedShots > 0)
            _ShotTimingCard(
              title: 'Recorded action timing',
              subtitle: 'Elapsed time attached to Shootout event entry; not precision physical-shot measurement.',
              timedEvents: data.shootoutStats.snooker.timedShots,
              averageMs: data.shootoutStats.snooker.averageShotMs,
              medianMs: data.shootoutStats.snooker.medianShotMs,
              fastestMs: data.shootoutStats.snooker.fastestShotMs,
              slowestMs: data.shootoutStats.snooker.slowestShotMs,
              historyMs: data.shootoutStats.snooker.timingTrendMs,
            ),
        ],
        const SizedBox(height: 14),
      ],
    );
  }
}

List<double> _normalizeSigned(List<int> values) {
  if (values.isEmpty) return const [];
  final minimum = values.reduce((a, b) => a < b ? a : b);
  final maximum = values.reduce((a, b) => a > b ? a : b);
  if (minimum == maximum) return List<double>.filled(values.length, .5);
  return [for (final value in values) (value - minimum) / (maximum - minimum)];
}

class _MetricItem {
  const _MetricItem(this.label, this.value, this.icon);
  final String label;
  final String value;
  final IconData icon;
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.items});
  final List<_MetricItem> items;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = (constraints.maxWidth / 155).floor().clamp(2, 4);
      return GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.5,
        mainAxisSpacing: 8,
        crossAxisSpacing: 8,
        children: [
          for (final item in items)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(item.icon, color: PotiqColors.emerald, size: 19),
                    Text(
                      item.value,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      item.label,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({
    required this.title,
    required this.subtitle,
    required this.child,
  });
  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: PotiqColors.textSecondary),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class _FlukeTacticalCard extends StatelessWidget {
  const _FlukeTacticalCard({
    required this.flukedPots,
    required this.flukeRate,
    required this.safeties,
    required this.snookersLaid,
    required this.escapeAttempts,
    required this.successfulEscapes,
  });

  final int flukedPots;
  final double? flukeRate;
  final int safeties;
  final int snookersLaid;
  final int escapeAttempts;
  final int successfulEscapes;

  @override
  Widget build(BuildContext context) => _ChartCard(
    title: 'Fluke and tactical play',
    subtitle: 'Scorer-entered annotations only; aggregate Quick visits are excluded and counts do not grade shot quality.',
    child: _MetricGrid(
      items: [
        _MetricItem('Fluked pots', '$flukedPots', Icons.auto_awesome_outlined),
        _MetricItem('Fluke rate', _percent(flukeRate), Icons.percent_rounded),
        _MetricItem('Safety shots', '$safeties', Icons.shield_outlined),
        _MetricItem('Snookers laid', '$snookersLaid', Icons.track_changes),
        _MetricItem(
          'Successful escapes',
          '$successfulEscapes / $escapeAttempts',
          Icons.north_east_rounded,
        ),
      ],
    ),
  );
}

class _ShotTimingCard extends StatelessWidget {
  const _ShotTimingCard({
    required this.title,
    required this.subtitle,
    required this.timedEvents,
    required this.averageMs,
    required this.medianMs,
    required this.fastestMs,
    required this.slowestMs,
    required this.historyMs,
  });

  final String title;
  final String subtitle;
  final int timedEvents;
  final double? averageMs;
  final double? medianMs;
  final int? fastestMs;
  final int? slowestMs;
  final List<int> historyMs;

  @override
  Widget build(BuildContext context) => _ChartCard(
    title: title,
    subtitle: subtitle,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricGrid(
          items: [
            _MetricItem(
              'Timed events',
              '$timedEvents',
              Icons.history_toggle_off_rounded,
            ),
            _MetricItem('Average', _seconds(averageMs), Icons.av_timer_rounded),
            _MetricItem('Median', _seconds(medianMs), Icons.timelapse_rounded),
            _MetricItem(
              'Fastest',
              _seconds(fastestMs?.toDouble()),
              Icons.bolt_rounded,
            ),
            _MetricItem(
              'Longest',
              _seconds(slowestMs?.toDouble()),
              Icons.hourglass_bottom_rounded,
            ),
          ],
        ),
        if (historyMs.length > 1) ...[
          const SizedBox(height: 10),
          Text(
            'Recent recorded times',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          _TrendChart(values: _normalizeShotTimes(historyMs.take(12).toList())),
        ],
      ],
    ),
  );
}

String _seconds(num? milliseconds) =>
    milliseconds == null ? '—' : '${(milliseconds / 1000).toStringAsFixed(1)}s';

List<double> _normalizeShotTimes(List<int> values) {
  if (values.isEmpty) return const [];
  final minimum = values.reduce((a, b) => a < b ? a : b);
  final maximum = values.reduce((a, b) => a > b ? a : b);
  if (minimum == maximum) return List<double>.filled(values.length, .5);
  return [for (final value in values) (value - minimum) / (maximum - minimum)];
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.values});
  final List<double> values;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 110,
    width: double.infinity,
    child: values.length < 2
        ? const Center(
            child: Text('More completed results are needed to show a trend.'),
          )
        : CustomPaint(painter: _LinePainter(values)),
  );
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = PotiqColors.borderSubtle.withValues(alpha: .75)
      ..strokeWidth = 1;
    for (var row = 0; row < 3; row++) {
      final y = size.height * row / 2;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final point = Offset(
        size.width * i / (values.length - 1),
        size.height * (1 - values[i].clamp(0, 1)),
      );
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = PotiqColors.emerald
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant _LinePainter oldDelegate) =>
      oldDelegate.values != values;
}

class _WinLossDonut extends StatelessWidget {
  const _WinLossDonut({
    required this.wins,
    required this.losses,
    this.neutral = 0,
  });
  final int wins;
  final int losses;
  final int neutral;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 92,
        height: 92,
        child: CustomPaint(painter: _DonutPainter(wins, losses, neutral)),
      ),
      const SizedBox(width: 20),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LegendDot(color: PotiqColors.emerald, label: 'Wins  $wins'),
          const SizedBox(height: 8),
          _LegendDot(color: PotiqColors.danger, label: 'Losses  $losses'),
          if (neutral > 0) ...[
            const SizedBox(height: 8),
          _LegendDot(
            color: PotiqColors.textSecondary,
            label: 'Draws  $neutral',
          ),
          ],
          if (wins + losses + neutral == 0) ...[
            const SizedBox(height: 8),
            const Text('No completed results yet.'),
          ],
        ],
      ),
    ],
  );
}

class _DonutPainter extends CustomPainter {
  _DonutPainter(this.wins, this.losses, this.neutral);
  final int wins;
  final int losses;
  final int neutral;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final total = wins + losses + neutral;
    final base = Paint()
      ..color = PotiqColors.borderSubtle
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawArc(rect.deflate(8), 0, math.pi * 2, false, base);
    if (total == 0) return;
    final winSweep = math.pi * 2 * wins / total;
    canvas.drawArc(
      rect.deflate(8),
      -math.pi / 2,
      winSweep,
      false,
      Paint()
        ..color = PotiqColors.emerald
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.butt,
    );
    final lossSweep = math.pi * 2 * losses / total;
    if (losses > 0) {
      canvas.drawArc(
        rect.deflate(8),
        -math.pi / 2 + winSweep,
        lossSweep,
        false,
        Paint()
          ..color = PotiqColors.danger
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..strokeCap = StrokeCap.butt,
      );
    }
    if (neutral > 0) {
      canvas.drawArc(
        rect.deflate(8),
        -math.pi / 2 + winSweep + lossSweep,
        math.pi * 2 * neutral / total,
        false,
        Paint()
          ..color = PotiqColors.textSecondary
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..strokeCap = StrokeCap.butt,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.wins != wins ||
      oldDelegate.losses != losses ||
      oldDelegate.neutral != neutral;
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 8),
      Text(label),
    ],
  );
}

class _BreakBars extends StatelessWidget {
  const _BreakBars({required this.values});
  final List<int> values;
  @override
  Widget build(BuildContext context) {
    final maximum = values.fold<int>(
      0,
      (current, value) => value > current ? value : current,
    );
    return SizedBox(
      height: 106,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${values[i]}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 3),
                    SizedBox(
                      height: maximum == 0 ? 2 : 54 * values[i] / maximum,
                      child: Container(
                        decoration: BoxDecoration(
                          color: i == values.length - 1
                              ? PotiqColors.emerald
                              : PotiqColors.emerald.withValues(alpha: .55),
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      const ['0–19', '20–49', '50–99', '100+'][i],
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MilestoneBars extends StatelessWidget {
  const _MilestoneBars({required this.values, required this.labels});
  final List<int> values;
  final List<String> labels;

  @override
  Widget build(BuildContext context) {
    final maximum = values.fold<int>(
      0,
      (current, value) => value > current ? value : current,
    );
    return Column(
      children: [
        for (var index = 0; index < values.length; index++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 82,
                  child: Text(
                    labels[index],
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      minHeight: 10,
                      value: maximum == 0 ? 0 : values[index] / maximum,
                      backgroundColor: PotiqColors.borderSubtle,
                      color: PotiqColors.emerald,
                    ),
                  ),
                ),
                SizedBox(
                  width: 30,
                  child: Text('${values[index]}', textAlign: TextAlign.end),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _RecentFormCard extends StatelessWidget {
  const _RecentFormCard({required this.outcomes});
  final List<bool?> outcomes;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.bolt_outlined, color: PotiqColors.emerald),
          const SizedBox(width: 10),
          const Text('Recent form'),
          const Spacer(),
          if (outcomes.isEmpty)
            const Text('No results')
          else
            for (final win in outcomes.reversed.take(5).toList().reversed)
              Padding(
                padding: const EdgeInsets.only(left: 5),
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: win == null
                      ? PotiqColors.surface
                      : win
                      ? PotiqColors.emerald
                      : PotiqColors.danger,
                  child: Text(
                    win == null ? 'D' : win ? 'W' : 'L',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
        ],
      ),
    ),
  );
}

class _PersonalBestCard extends StatelessWidget {
  const _PersonalBestCard({required this.highestBreak});
  final int highestBreak;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(
        Icons.emoji_events_outlined,
        color: PotiqColors.emerald,
      ),
      title: const Text('Personal best break'),
      subtitle: Text(
        highestBreak >= 100
            ? 'Century milestone recorded in saved match history.'
            : highestBreak >= 50
            ? '50+ break milestone recorded in saved match history.'
            : 'Milestones appear when supported by saved match events.',
      ),
      trailing: Text(
        '$highestBreak',
        style: Theme.of(context).textTheme.headlineSmall,
      ),
    ),
  );
}

class _StandardHeadToHead extends StatelessWidget {
  const _StandardHeadToHead({required this.matches, required this.userId});
  final List<SnookerMatch> matches;
  final String userId;
  @override
  Widget build(BuildContext context) {
    final totals = <String, (String, int, int)>{};
    for (final match in matches) {
      final own = _standardSlot(match, userId);
      if (!match.state.matchOver ||
          match.state.matchWinner == null ||
          own == null) {
        continue;
      }
      final other = match.player(1 - own).displayName;
      final old = totals[other] ?? (other, 0, 0);
      totals[other] = match.state.matchWinner == own
          ? (other, old.$2 + 1, old.$3)
          : (other, old.$2, old.$3 + 1);
    }
    final sorted = totals.values.toList()
      ..sort((a, b) => (b.$2 + b.$3).compareTo(a.$2 + a.$3));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Head to head',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (sorted.isEmpty)
              const Text('No completed opponent comparisons in this range.')
            else
              for (final row in sorted.take(3))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('vs ${row.$1}'),
                  subtitle: LinearProgressIndicator(
                    value: (row.$2 + row.$3) == 0
                        ? 0
                        : row.$2 / (row.$2 + row.$3),
                  ),
                  trailing: Text('${row.$2}–${row.$3}'),
                ),
          ],
        ),
      ),
    );
  }
}

class _DoublesHeadToHead extends StatelessWidget {
  const _DoublesHeadToHead({required this.matches, required this.userId});
  final List<DoublesMatchRecord> matches;
  final String userId;
  @override
  Widget build(BuildContext context) {
    final totals = <String, (int, int)>{};
    for (final match in matches) {
      final own = _doublesSlot(match, userId);
      if (own == null) continue;
      final opponent = [
        for (final player in match.players.where(
          (p) => DoublesRotation.teamOf(p.slot) != DoublesRotation.teamOf(own),
        ))
          player.displayName,
      ].join(' & ');
      final old = totals[opponent] ?? (0, 0);
      totals[opponent] = match.state.matchWinner == DoublesRotation.teamOf(own)
          ? (old.$1 + 1, old.$2)
          : (old.$1, old.$2 + 1);
    }
    final rows = totals.entries.toList()
      ..sort(
        (a, b) => (b.value.$1 + b.value.$2).compareTo(a.value.$1 + a.value.$2),
      );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Partnership head to head',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (rows.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No completed opponent comparisons in this range.'),
              )
            else
              for (final row in rows.take(3))
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('vs ${row.key}'),
                  trailing: Text('${row.value.$1}–${row.value.$2}'),
                ),
          ],
        ),
      ),
    );
  }
}

class _RankingEligibilityGrid extends StatelessWidget {
  const _RankingEligibilityGrid({required this.progress});
  final List<VerifiedRankingSnapshot> progress;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Ranking eligibility',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (progress.isEmpty)
            const Text(
              'Verified ranking progress is unavailable. Local results do not determine public eligibility.',
            ),
          for (final item in progress)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(item.category.label)),
                      Text('${item.eligibleMatches}/${item.threshold}'),
                    ],
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: item.threshold <= 0
                        ? 0
                        : (item.eligibleMatches / item.threshold).clamp(0, 1),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _DoublesBasicCard extends StatelessWidget {
  const _DoublesBasicCard({
    required this.title,
    required this.matches,
    required this.userId,
  });

  final String title;
  final List<DoublesMatchRecord> matches;
  final String userId;

  @override
  Widget build(BuildContext context) {
    var played = 0;
    var won = 0;
    var lost = 0;
    for (final match in matches) {
      DoublesPlayer? player;
      for (final candidate in match.players) {
        if (candidate.userId == userId) {
          player = candidate;
          break;
        }
      }
      if (player == null) continue;
      played++;
      final team = DoublesRotation.teamOf(player.slot);
      if (match.state.matchWinner == team) {
        won++;
      } else if (match.state.matchOver && match.state.matchWinner != null) {
        lost++;
      }
    }
    final percentage = played == 0 ? null : won / played;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('$played played · $won won · $lost lost'),
            Text('${_percent(percentage)} win rate'),
          ],
        ),
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.title, required this.rows});
  final String title;
  final List<String> rows;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final row in rows) Text(row),
        ],
      ),
    ),
  );
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    ),
  );
}

String _percent(double? value) =>
    value == null ? '—' : '${(value * 100).toStringAsFixed(0)}%';

int? _standardSlot(SnookerMatch match, String userId) {
  for (final player in match.players) {
    if (player.userId == userId) return player.slot;
  }
  return null;
}

int? _doublesSlot(DoublesMatchRecord match, String userId) {
  for (final player in match.players) {
    if (player.userId == userId) return player.slot;
  }
  return null;
}

List<double> _cumulativeRate(List<bool?> outcomes) {
  var wins = 0;
  return [
    for (var i = 0; i < outcomes.length; i++)
      () {
        if (outcomes[i] == true) wins++;
        return wins / (i + 1);
      }(),
  ];
}

List<int> _breakBuckets(List<int> breaks) => [
  breaks.where((value) => value < 20).length,
  breaks.where((value) => value >= 20 && value < 50).length,
  breaks.where((value) => value >= 50 && value < 100).length,
  breaks.where((value) => value >= 100).length,
];
