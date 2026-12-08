import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../../player_profile/player_avatar.dart' as built_in;

/// Immutable display data supplied by the owning match engine/repository.
/// This widget does not poll, subscribe, mutate scores, or invent missing data.
class ScoreboardViewModel {
  ScoreboardViewModel({
    required this.matchTitle,
    required this.frameNumber,
    required this.frameCount,
    required List<ScoreboardPlayer> players,
    List<ScoreboardBalance> balances = const [],
    List<ScoreboardClock> clocks = const [],
    List<ScoreboardRecentShot> recentShots = const [],
    this.currentPlayerId,
    this.currentBreak,
    this.currentBreakLabel = 'Current break',
    this.pointsRemaining,
    this.maximumPointsRemaining,
    this.clockRemaining,
    this.clockLabel,
    this.progressLabel,
    this.frameCountQualifier,
    this.allowFrameNumberBeyondCount = false,
  }) : players = List.unmodifiable(players),
       balances = List.unmodifiable(balances),
       clocks = List.unmodifiable(clocks),
       recentShots = List.unmodifiable(recentShots) {
    if (frameNumber < 1 ||
        frameCount < 1 ||
        (!allowFrameNumberBeyondCount && frameNumber > frameCount)) {
      throw ArgumentError('Frame number must be within the configured frames.');
    }
    if (this.players.isEmpty) {
      throw ArgumentError('A scoreboard requires at least one player.');
    }
    if (this.players.map((player) => player.id).toSet().length !=
        this.players.length) {
      throw ArgumentError('Scoreboard player IDs must be unique.');
    }
  }

  final String matchTitle;
  final int frameNumber;
  final int frameCount;
  final List<ScoreboardPlayer> players;
  final List<ScoreboardBalance> balances;
  final List<ScoreboardClock> clocks;
  final List<ScoreboardRecentShot> recentShots;
  final String? currentPlayerId;
  final int? currentBreak;
  final String currentBreakLabel;
  final int? pointsRemaining;
  final int? maximumPointsRemaining;
  final Duration? clockRemaining;
  final String? clockLabel;
  final String? progressLabel;
  final String? frameCountQualifier;
  final bool allowFrameNumberBeyondCount;
}

class ScoreboardRecentShot {
  const ScoreboardRecentShot({
    required this.description,
    this.playerName,
    this.duration,
  });

  final String description;
  final String? playerName;
  final Duration? duration;
}

class ScoreboardPlayer {
  const ScoreboardPlayer({
    required this.id,
    required this.name,
    required this.matchScore,
    this.avatarId,
    this.frameScore,
    this.teamName,
    this.matchScoreLabel = 'Match score',
    this.frameScoreLabel = 'Frame score',
    this.signedBalance = false,
    this.groupScore,
    this.groupScoreLabel,
  });

  final String id;
  final String name;
  final String? avatarId;
  final int matchScore;
  final int? frameScore;
  final String? teamName;
  final String matchScoreLabel;
  final String frameScoreLabel;
  final bool signedBalance;
  final int? groupScore;
  final String? groupScoreLabel;
}

class ScoreboardBalance {
  const ScoreboardBalance({
    required this.label,
    required this.value,
    required this.unit,
    this.signAware = false,
  });

  final String label;
  final int value;
  final String unit;
  final bool signAware;
}

class ScoreboardClock {
  const ScoreboardClock({required this.label, required this.deadline});

  final String label;
  final DateTime deadline;
}

/// Responsive read-only display for an authorized match participant.
/// The caller is responsible for supplying fresh authorized state.
class DedicatedScoreboardScreen extends StatelessWidget {
  const DedicatedScoreboardScreen({super.key, required this.viewModel});

  final ScoreboardViewModel viewModel;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(viewModel.matchTitle),
      actions: const [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Center(child: _ReadOnlyBadge()),
        ),
      ],
    ),
    body: PotiqPageBackground(
      child: SafeArea(
        top: false,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 700;
            final columns = constraints.maxWidth >= 1100
                ? 4
                : constraints.maxWidth >= 620
                ? 2
                : 1;
            return SingleChildScrollView(
              padding: EdgeInsets.all(wide ? 28 : 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _MatchSummary(viewModel: viewModel, wide: wide),
                      const SizedBox(height: 18),
                      _playerLayout(columns),
                      const SizedBox(height: 18),
                      _MatchDetails(viewModel: viewModel, wide: wide),
                      const SizedBox(height: 14),
                      _RecentShots(shots: viewModel.recentShots),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  Widget _playerLayout(int columns) {
    if (columns == 1) {
      return Column(
        children: [
          for (final player in viewModel.players)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _PlayerCard(
                player: player,
                isCurrent: player.id == viewModel.currentPlayerId,
              ),
            ),
        ],
      );
    }
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: viewModel.players.length,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: 220,
      ),
      itemBuilder: (context, index) {
        final player = viewModel.players[index];
        return _PlayerCard(
          player: player,
          isCurrent: player.id == viewModel.currentPlayerId,
        );
      },
    );
  }
}

class _MatchSummary extends StatelessWidget {
  const _MatchSummary({required this.viewModel, required this.wide});
  final ScoreboardViewModel viewModel;
  final bool wide;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: EdgeInsets.all(wide ? 22 : 16),
      child: Row(
        children: [
          const Icon(Icons.sports_score, color: PotiqColors.emerald, size: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  viewModel.matchTitle,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  viewModel.progressLabel ??
                      'Frame ${viewModel.frameNumber} of ${viewModel.frameCount}'
                          '${viewModel.frameCountQualifier == null ? '' : ' ${viewModel.frameCountQualifier}'}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const _ReadOnlyBadge(),
        ],
      ),
    ),
  );
}

class _PlayerCard extends StatelessWidget {
  const _PlayerCard({required this.player, required this.isCurrent});
  final ScoreboardPlayer player;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final balanceColour = _balanceColor(player.matchScore);
    final balanceSurface = player.matchScore > 0
        ? const Color(0x2210B981)
        : player.matchScore < 0
        ? const Color(0x22EF4444)
        : const Color(0x221F2937);
    return Card(
      margin: EdgeInsets.zero,
      color: player.signedBalance ? balanceSurface : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: player.signedBalance
              ? balanceColour.withValues(alpha: .68)
              : isCurrent
              ? PotiqColors.emerald
              : PotiqColors.borderSubtle,
          width: player.signedBalance || isCurrent ? 1.6 : .8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                if (player.avatarId != null) ...[
                  built_in.PlayerAvatar(avatarId: player.avatarId, size: 38),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (isCurrent)
                  const Icon(
                    Icons.circle,
                    size: 12,
                    color: PotiqColors.emerald,
                  ),
              ],
            ),
            if (player.teamName case final team?) ...[
              const SizedBox(height: 3),
              Text(team, style: Theme.of(context).textTheme.bodyMedium),
            ],
            const SizedBox(height: 12),
            Text(
              key: Key('scoreboard-player-score-${player.id}'),
              _scoreText(player),
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                fontSize: 60,
                height: 1,
                fontWeight: FontWeight.w700,
                color: player.signedBalance
                    ? balanceColour
                    : isCurrent
                    ? PotiqColors.emerald
                    : PotiqColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              player.matchScoreLabel,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            if (player.groupScore case final groupScore?)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text(
                  '${player.groupScoreLabel ?? 'Team score'}  $groupScore',
                ),
              ),
            if (player.frameScore case final score?)
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: Text('${player.frameScoreLabel}  $score'),
              ),
          ],
        ),
      ),
    );
  }
}

class _MatchDetails extends StatelessWidget {
  const _MatchDetails({required this.viewModel, required this.wide});
  final ScoreboardViewModel viewModel;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final details = <(String, String, IconData)>[];
    if (viewModel.currentPlayerId != null) {
      final name = viewModel.players
          .where((player) => player.id == viewModel.currentPlayerId)
          .map((player) => player.name)
          .firstOrNull;
      if (name != null) {
        details.add(('At the table', name, Icons.person_outline));
      }
    }
    if (viewModel.currentBreak case final value?) {
      details.add((viewModel.currentBreakLabel, '$value', Icons.trending_up));
    }
    if (viewModel.pointsRemaining case final value?) {
      details.add(('Points remaining', '$value', Icons.sports_score_outlined));
    }
    if (viewModel.maximumPointsRemaining case final value?) {
      details.add(('Maximum remaining', '$value', Icons.insights_outlined));
    }
    if (viewModel.clockRemaining case final value?) {
      details.add((
        viewModel.clockLabel ?? 'Time remaining',
        _format(value),
        Icons.timer_outlined,
      ));
    }
    if (details.isEmpty &&
        viewModel.clocks.isEmpty &&
        viewModel.balances.isEmpty) {
      return const SizedBox.shrink();
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: wide ? 36 : 18,
          runSpacing: 14,
          children: [
            for (final detail in details) _MetricTile(detail: detail),
            for (final clock in viewModel.clocks)
              _LiveClockDetail(clock: clock),
            for (final balance in viewModel.balances)
              _BalanceDetail(balance: balance),
          ],
        ),
      ),
    );
  }

  String _format(Duration duration) {
    final seconds = duration.inSeconds.clamp(0, 599999);
    final minutes = seconds ~/ 60;
    final remainder = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${remainder.toString().padLeft(2, '0')}';
  }
}

class _MetricTile extends StatelessWidget {
  const _MetricTile({required this.detail});
  final (String, String, IconData) detail;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 148),
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
    decoration: BoxDecoration(
      color: PotiqColors.emeraldTint.withValues(alpha: .42),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: PotiqColors.borderSubtle),
    ),
    child: _Detail(detail: detail),
  );
}

class _RecentShots extends StatelessWidget {
  const _RecentShots({required this.shots});
  final List<ScoreboardRecentShot> shots;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.history_rounded, color: PotiqColors.emerald),
              const SizedBox(width: 8),
              Text(
                'Last 5 shots',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          const SizedBox(height: 9),
          if (shots.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No shots recorded yet'),
            ),
          for (final shot in shots.take(5))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  const Icon(
                    Icons.sports_cricket_rounded,
                    size: 18,
                    color: PotiqColors.emerald,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          shot.description,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (shot.playerName != null)
                          Text(
                            shot.playerName!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  if (shot.duration case final duration?)
                    Text(
                      _formatShotDuration(duration),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

String _formatShotDuration(Duration duration) {
  final seconds = duration.inSeconds;
  return '${seconds}s';
}

class _Detail extends StatelessWidget {
  const _Detail({required this.detail});
  final (String, String, IconData) detail;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(detail.$3, size: 20, color: PotiqColors.emerald),
      const SizedBox(width: 8),
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(detail.$1, style: Theme.of(context).textTheme.bodySmall),
          Text(detail.$2, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    ],
  );
}

String _scoreText(ScoreboardPlayer player) {
  final score = player.matchScore;
  if (!player.signedBalance || score == 0) return '$score';
  return '${score > 0 ? '+' : '−'}${score.abs()}';
}

Color _balanceColor(int value) => value > 0
    ? PotiqColors.emerald
    : value < 0
    ? PotiqColors.danger
    : PotiqColors.textSecondary;

class _BalanceDetail extends StatelessWidget {
  const _BalanceDetail({required this.balance});
  final ScoreboardBalance balance;

  @override
  Widget build(BuildContext context) {
    final value = balance.value;
    final text = balance.signAware && value != 0
        ? '${value > 0 ? '+' : '−'}${value.abs()} ${balance.unit}'
        : '$value ${balance.unit}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(
          Icons.account_balance_wallet_outlined,
          size: 20,
          color: PotiqColors.emerald,
        ),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(balance.label, style: Theme.of(context).textTheme.bodySmall),
            Text(
              key: Key('scoreboard-balance-${balance.label}'),
              text,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: balance.signAware
                    ? _balanceColor(value)
                    : PotiqColors.textPrimary,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _LiveClockDetail extends StatefulWidget {
  const _LiveClockDetail({required this.clock});
  final ScoreboardClock clock;

  @override
  State<_LiveClockDetail> createState() => _LiveClockDetailState();
}

class _LiveClockDetailState extends State<_LiveClockDetail> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.clock.deadline.difference(DateTime.now()).inSeconds;
    final remaining = seconds.clamp(0, 599999);
    final value =
        '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}';
    return _Detail(detail: (widget.clock.label, value, Icons.timer_outlined));
  }
}

class _ReadOnlyBadge extends StatelessWidget {
  const _ReadOnlyBadge();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: PotiqColors.emeraldTint,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: PotiqColors.borderSubtle),
    ),
    child: const Text(
      'READ ONLY',
      style: TextStyle(
        color: PotiqColors.emerald,
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: .8,
      ),
    ),
  );
}
