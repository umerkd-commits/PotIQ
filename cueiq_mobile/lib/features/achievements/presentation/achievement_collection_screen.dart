import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../data/profile_badge_selection_store.dart';
import '../domain/achievement_engine.dart';

enum _AchievementFilter {
  all,
  matches,
  victories,
  breaks,
  tactics,
  standard,
  doubles,
  century,
  teamCentury,
  shootout,
  points,
  verified,
}

/// A self-contained collection view. Its only input is evidence-derived
/// progress, so it cannot invent badge unlocks or persist stale unlock state.
class AchievementCollectionScreen extends StatefulWidget {
  const AchievementCollectionScreen({
    super.key,
    required this.evaluation,
    this.accountId,
    this.profileBadgeStore,
    this.isPremium = false,
    this.storageWarning,
  });

  final AchievementEvaluation evaluation;
  final String? accountId;
  final ProfileBadgeSelectionStore? profileBadgeStore;
  final bool isPremium;
  final String? storageWarning;

  @override
  State<AchievementCollectionScreen> createState() =>
      _AchievementCollectionScreenState();
}

class _AchievementCollectionScreenState
    extends State<AchievementCollectionScreen> {
  _AchievementFilter _filter = _AchievementFilter.all;
  AchievementTier? _tierFilter;
  String? _selectedBadgeId;

  ProfileBadgeSelectionStore get _badgeStore =>
      widget.profileBadgeStore ?? ProfileBadgeSelectionStore();

  @override
  void initState() {
    super.initState();
    _loadSelectedBadge();
  }

  Future<void> _loadSelectedBadge() async {
    final accountId = widget.accountId;
    if (accountId == null || accountId.trim().isEmpty) return;
    try {
      final selected = await _badgeStore.load(accountId);
      if (mounted) setState(() => _selectedBadgeId = selected);
    } catch (_) {
      // The earned collection remains usable if local profile preferences fail.
    }
  }

  Future<void> _toggleProfileBadge(AchievementProgress progress) async {
    final accountId = widget.accountId;
    if (accountId == null || accountId.trim().isEmpty || !progress.unlocked) {
      return;
    }
    final selecting = _selectedBadgeId != progress.definition.id;
    try {
      if (selecting) {
        await _badgeStore.select(accountId, progress.definition.id);
      } else {
        await _badgeStore.clear(accountId);
      }
      if (!mounted) return;
      setState(() {
        _selectedBadgeId = selecting ? progress.definition.id : null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            selecting
                ? '${progress.definition.title} is featured on your Profile.'
                : 'Profile badge removed.',
          ),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile badge could not be saved.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered =
        widget.evaluation.items
            .where((item) => widget.isPremium || item.unlocked)
            .where((item) => _matchesFilter(item, _filter))
            .where(
              (item) =>
                  _tierFilter == null || item.definition.tier == _tierFilter,
            )
            .toList()
          ..sort((a, b) {
            if (a.unlocked != b.unlocked) return a.unlocked ? -1 : 1;
            final progress = b.fraction.compareTo(a.fraction);
            return progress != 0
                ? progress
                : a.definition.title.compareTo(b.definition.title);
          });
    final unlocked = widget.evaluation.unlocked.length;
    final total = widget.evaluation.items.length;

    return Scaffold(
      appBar: AppBar(title: const Text('Achievements')),
      body: PotiqPageBackground(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              _AchievementSummary(
                unlocked: unlocked,
                total: total,
                isPremium: widget.isPremium,
              ),
              if (widget.isPremium) ...[
                const SizedBox(height: 14),
                _RecentlyUnlocked(items: widget.evaluation.unlocked),
              ],
              const SizedBox(height: 14),
              const Text(
                'Badges use recorded match history and may change when a match is corrected. Self-recorded results are player-reported; PotIQ does not independently observe the physical game.',
                style: TextStyle(color: PotiqColors.textSecondary),
              ),
              if (widget.storageWarning case final warning?) ...[
                const SizedBox(height: 8),
                Text(
                  warning,
                  style: const TextStyle(color: PotiqColors.warning),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                widget.isPremium ? 'Collection' : 'Earned badges',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (widget.isPremium) ...[
                const SizedBox(height: 8),
                Text('Category', style: Theme.of(context).textTheme.labelLarge),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final filter in _AchievementFilter.values)
                      FilterChip(
                        key: Key('achievement-filter-${filter.name}'),
                        label: Text(_filterLabel(filter)),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() => _filter = filter),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('Tier', style: Theme.of(context).textTheme.labelLarge),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    FilterChip(
                      key: const Key('achievement-tier-all'),
                      label: const Text('All tiers'),
                      selected: _tierFilter == null,
                      onSelected: (_) => setState(() => _tierFilter = null),
                    ),
                    for (final tier in AchievementTier.values)
                      FilterChip(
                        key: Key('achievement-tier-${tier.name}'),
                        label: Text(_tierLabel(tier)),
                        selected: _tierFilter == tier,
                        onSelected: (_) => setState(() {
                          _tierFilter = _tierFilter == tier ? null : tier;
                        }),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (filtered.isEmpty)
                _EmptyAchievementState(isPremium: widget.isPremium)
              else
                for (final item in filtered)
                  _AchievementCard(
                    progress: item,
                    showProgress: widget.isPremium,
                    showProfileAction:
                        widget.accountId?.trim().isNotEmpty == true,
                    isFeatured: _selectedBadgeId == item.definition.id,
                    onToggleProfile: () => _toggleProfileBadge(item),
                  ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AchievementSummary extends StatelessWidget {
  const _AchievementSummary({
    required this.unlocked,
    required this.total,
    required this.isPremium,
  });

  final int unlocked;
  final int total;
  final bool isPremium;

  @override
  Widget build(BuildContext context) => Card(
    color: PotiqColors.surface,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: PotiqColors.emeraldTint,
              border: Border.all(color: PotiqColors.borderSubtle),
            ),
            child: const Icon(
              Icons.workspace_premium_outlined,
              color: PotiqColors.emerald,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your collection',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 3),
                Text(
                  isPremium
                      ? '$unlocked of $total badges unlocked · ${(unlocked * 100 / total).round()}% complete'
                      : '$unlocked earned badges',
                  key: const Key('achievement-summary-count'),
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: PotiqColors.textSecondary),
                ),
              ],
            ),
          ),
          Text(
            '$unlocked',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: PotiqColors.emerald,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    ),
  );
}

class _AchievementCard extends StatelessWidget {
  const _AchievementCard({
    required this.progress,
    required this.showProgress,
    required this.showProfileAction,
    required this.isFeatured,
    required this.onToggleProfile,
  });

  final AchievementProgress progress;
  final bool showProgress;
  final bool showProfileAction;
  final bool isFeatured;
  final VoidCallback onToggleProfile;

  @override
  Widget build(BuildContext context) {
    final unlocked = progress.unlocked;
    final accent = unlocked
        ? _tierColor(progress.definition.tier)
        : PotiqColors.emerald;
    final value = progress.value.clamp(0, progress.target);
    return Card(
      color: PotiqColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isFeatured ? PotiqColors.emerald : PotiqColors.borderSubtle,
          width: isFeatured ? 1.5 : 1,
        ),
      ),
      margin: const EdgeInsets.only(bottom: 9),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              label: unlocked ? 'Unlocked badge' : 'Locked badge',
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: unlocked
                        ? [
                            const Color(0xFF3C311B),
                            PotiqColors.surfaceRaised,
                            const Color(0xFF151A17),
                          ]
                        : [PotiqColors.canvas, PotiqColors.surface],
                  ),
                  border: Border.all(
                    color: unlocked ? accent : PotiqColors.borderSubtle,
                    width: unlocked ? 1.7 : 1,
                  ),
                  boxShadow: unlocked
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: .13),
                            blurRadius: 12,
                          ),
                        ]
                      : const [],
                ),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Icon(
                      Icons.workspace_premium_rounded,
                      size: 38,
                      color: unlocked
                          ? accent.withValues(alpha: .20)
                          : PotiqColors.borderSubtle,
                    ),
                    Icon(
                      _iconFor(progress.definition.metric),
                      color: unlocked ? accent : PotiqColors.textDisabled,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          progress.definition.title,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (unlocked)
                        const Icon(
                          Icons.check_circle,
                          color: PotiqColors.emerald,
                          size: 18,
                        ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _tierLabel(progress.definition.tier),
                    style: TextStyle(
                      color: accent,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: .5,
                    ),
                  ),
                  if (isFeatured) ...[
                    const SizedBox(height: 3),
                    const Text(
                      'Featured on Profile',
                      key: Key('achievement-featured-label'),
                      style: TextStyle(
                        color: PotiqColors.emerald,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                  const SizedBox(height: 3),
                  Text(
                    progress.definition.description,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: PotiqColors.textSecondary),
                  ),
                  if (showProgress) ...[
                    const SizedBox(height: 9),
                    Row(
                      children: [
                        Expanded(
                          child: LinearProgressIndicator(
                            minHeight: 5,
                            value: progress.fraction,
                            backgroundColor: PotiqColors.emeraldSoft,
                            color: accent,
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Text(
                          '$value/${progress.target}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: unlocked
                                    ? PotiqColors.emerald
                                    : PotiqColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ],
                  if (unlocked || progress.value > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      unlocked
                          ? 'Unlocked${progress.unlockedAt == null ? '' : ' · ${_dateLabel(progress.unlockedAt!)}'} · ${_confidenceLabel(progress.confidence)}'
                          : 'Progress · ${_confidenceLabel(progress.confidence)}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: unlocked
                            ? PotiqColors.emerald
                            : PotiqColors.textSecondary,
                      ),
                    ),
                  ],
                  if (unlocked && showProfileAction) ...[
                    const SizedBox(height: 7),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        key: Key(
                          'achievement-profile-badge-${progress.definition.id}',
                        ),
                        onPressed: onToggleProfile,
                        icon: Icon(
                          isFeatured
                              ? Icons.person_remove_alt_1_outlined
                              : Icons.person_add_alt_1_outlined,
                          size: 17,
                        ),
                        label: Text(
                          isFeatured
                              ? 'Remove from Profile'
                              : 'Feature on Profile',
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: PotiqColors.emerald,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 34),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyAchievementState extends StatelessWidget {
  const _EmptyAchievementState({required this.isPremium});
  final bool isPremium;

  @override
  Widget build(BuildContext context) => Card(
    color: PotiqColors.surface,
    child: Padding(
      padding: EdgeInsets.all(22),
      child: Column(
        children: [
          const Icon(
            Icons.emoji_events_outlined,
            size: 32,
            color: PotiqColors.textDisabled,
          ),
          const SizedBox(height: 8),
          Text(
            'No ${isPremium ? 'badges in this category' : 'badges earned'} yet',
          ),
        ],
      ),
    ),
  );
}

bool _matchesFilter(AchievementProgress progress, _AchievementFilter filter) {
  final definition = progress.definition;
  final doublesOnly = definition.modes.every(
    (mode) =>
        mode == AchievementMode.doublesVisit ||
        mode == AchievementMode.doublesAlternateShot,
  );
  return switch (filter) {
    _AchievementFilter.all => true,
    _AchievementFilter.matches =>
      definition.metric == AchievementMetric.completedMatches ||
          definition.metric == AchievementMetric.matchWins ||
          definition.metric == AchievementMetric.framesWon,
    _AchievementFilter.breaks =>
      definition.metric == AchievementMetric.completedBreaks ||
          definition.metric == AchievementMetric.highestBreak,
    _AchievementFilter.tactics =>
      definition.metric == AchievementMetric.flukes ||
          definition.metric == AchievementMetric.safeties ||
          definition.metric == AchievementMetric.snookersLaid ||
          definition.metric == AchievementMetric.successfulEscapes,
    _AchievementFilter.doubles => doublesOnly,
    _AchievementFilter.victories =>
      definition.metric == AchievementMetric.matchWins,
    _AchievementFilter.standard => definition.modes.contains(
      AchievementMode.standardSnooker,
    ),
    _AchievementFilter.century => definition.modes.contains(
      AchievementMode.century,
    ),
    _AchievementFilter.teamCentury => definition.modes.contains(
      AchievementMode.teamCentury,
    ),
    _AchievementFilter.shootout => definition.modes.contains(
      AchievementMode.shootout,
    ),
    _AchievementFilter.points => definition.modes.contains(
      AchievementMode.points,
    ),
    _AchievementFilter.verified =>
      progress.confidence == AchievementConfidence.multiplayerConfirmed,
  };
}

String _filterLabel(_AchievementFilter filter) => switch (filter) {
  _AchievementFilter.all => 'All',
  _AchievementFilter.matches => 'Matches',
  _AchievementFilter.victories => 'Victories',
  _AchievementFilter.breaks => 'Breaks',
  _AchievementFilter.tactics => 'Tactics',
  _AchievementFilter.standard => 'Standard',
  _AchievementFilter.doubles => 'Doubles',
  _AchievementFilter.century => 'Century',
  _AchievementFilter.teamCentury => 'Team Century',
  _AchievementFilter.shootout => 'Shootout',
  _AchievementFilter.points => 'Points',
  _AchievementFilter.verified => 'Verified',
};

String _tierLabel(AchievementTier tier) => switch (tier) {
  AchievementTier.bronze => 'Bronze',
  AchievementTier.silver => 'Silver',
  AchievementTier.gold => 'Gold',
  AchievementTier.platinum => 'Platinum',
  AchievementTier.diamond => 'Diamond',
  AchievementTier.master => 'Master',
  AchievementTier.predator => 'Predator',
};

Color _tierColor(AchievementTier tier) => switch (tier) {
  AchievementTier.bronze => const Color(0xFFB97943),
  AchievementTier.silver => const Color(0xFFBCC8C4),
  AchievementTier.gold => const Color(0xFFE1BC50),
  AchievementTier.platinum => const Color(0xFF46CDB0),
  AchievementTier.diamond => const Color(0xFF6DBBFF),
  AchievementTier.master => const Color(0xFFB785EE),
  AchievementTier.predator => const Color(0xFFFF5F66),
};

String _dateLabel(DateTime date) =>
    '${date.day} ${_monthName(date.month)} ${date.year}';

String _monthName(int month) => const [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
][month - 1];

class _RecentlyUnlocked extends StatelessWidget {
  const _RecentlyUnlocked({required this.items});
  final List<AchievementProgress> items;

  @override
  Widget build(BuildContext context) {
    final recent = items.where((item) => item.unlockedAt != null).toList()
      ..sort((a, b) => b.unlockedAt!.compareTo(a.unlockedAt!));
    if (recent.isEmpty) return const SizedBox.shrink();
    return Card(
      color: PotiqColors.surface,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recently unlocked',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            for (final item in recent.take(3))
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Row(
                  children: [
                    Icon(
                      Icons.workspace_premium,
                      color: _tierColor(item.definition.tier),
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        item.definition.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      _dateLabel(item.unlockedAt!),
                      style: const TextStyle(
                        color: PotiqColors.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

String _confidenceLabel(AchievementConfidence confidence) =>
    switch (confidence) {
      AchievementConfidence.selfRecorded => 'Self-recorded',
      AchievementConfidence.multiplayerConfirmed => 'Multiplayer confirmed',
    };

IconData _iconFor(AchievementMetric metric) => switch (metric) {
  AchievementMetric.completedMatches => Icons.sports_score_outlined,
  AchievementMetric.matchWins => Icons.emoji_events_outlined,
  AchievementMetric.framesWon => Icons.flag_outlined,
  AchievementMetric.completedBreaks => Icons.stacked_line_chart,
  AchievementMetric.highestBreak => Icons.local_fire_department_outlined,
  AchievementMetric.flukes => Icons.auto_awesome_outlined,
  AchievementMetric.safeties => Icons.shield_outlined,
  AchievementMetric.snookersLaid => Icons.track_changes_outlined,
  AchievementMetric.successfulEscapes => Icons.exit_to_app_outlined,
  AchievementMetric.distinctModes => Icons.grid_view_rounded,
  AchievementMetric.winningStreak => Icons.local_fire_department_rounded,
  AchievementMetric.verifiedMatches => Icons.verified_user_outlined,
  AchievementMetric.fiftyPointBreaks => Icons.stacked_line_chart_rounded,
  AchievementMetric.verifiedComebacks => Icons.trending_up_rounded,
};
