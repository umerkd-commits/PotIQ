import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../data/profile_badge_selection_store.dart';
import '../domain/achievement_engine.dart';

/// Shows a selected profile badge only if current match evidence still proves
/// it is earned. Selection is a per-account device preference; public profile
/// synchronization needs a separate privacy/schema decision.
class ProfileBadgeShowcase extends StatefulWidget {
  const ProfileBadgeShowcase({
    super.key,
    required this.accountId,
    required this.loadEarnedAchievements,
    required this.onOpenAchievements,
    this.selectionStore,
  });

  final String accountId;
  final Future<AchievementEvaluation> Function() loadEarnedAchievements;
  final Future<void> Function() onOpenAchievements;
  final ProfileBadgeSelectionStore? selectionStore;

  @override
  State<ProfileBadgeShowcase> createState() => _ProfileBadgeShowcaseState();
}

class _ProfileBadgeShowcaseState extends State<ProfileBadgeShowcase> {
  late Future<_FeaturedBadgeData?> _badge;

  ProfileBadgeSelectionStore get _store =>
      widget.selectionStore ?? ProfileBadgeSelectionStore();

  @override
  void initState() {
    super.initState();
    _badge = _load();
  }

  Future<_FeaturedBadgeData?> _load() async {
    final selectedId = await _store.load(widget.accountId);
    final evaluation = await widget.loadEarnedAchievements();
    if (selectedId == null) return null;
    for (final item in evaluation.unlocked) {
      if (item.definition.id == selectedId) return _FeaturedBadgeData(item);
    }
    // A corrected or undone match can revoke a badge. Do not display it as
    // earned while the latest evidence says otherwise.
    return null;
  }

  Future<void> _chooseBadge() async {
    await widget.onOpenAchievements();
    if (!mounted) return;
    final refreshed = _load();
    setState(() {
      _badge = refreshed;
    });
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_FeaturedBadgeData?>(
    future: _badge,
    builder: (context, snapshot) {
      if (snapshot.hasError) return const SizedBox.shrink();
      final selected = snapshot.data?.progress;
      final title = selected?.definition.title ?? 'Choose a badge';
      final description = selected == null
          ? 'Feature an earned sporting achievement on your Profile.'
          : selected.definition.description;
      final accent = selected == null
          ? PotiqColors.emerald
          : _badgeAccent(selected.definition.metric);

      return Card(
        key: const Key('profile-featured-badge'),
        color: PotiqColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: selected == null
                ? PotiqColors.borderSubtle
                : PotiqColors.emerald.withValues(alpha: .7),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              _BadgeEmblem(
                icon: selected == null
                    ? Icons.workspace_premium_outlined
                    : _achievementIcon(selected.definition.metric),
                color: accent,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      selected == null
                          ? 'Profile badge'
                          : 'Featured achievement',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(color: PotiqColors.textSecondary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      title,
                      key: const Key('profile-featured-badge-title'),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: selected == null
                            ? PotiqColors.textPrimary
                            : PotiqColors.emerald,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: PotiqColors.textSecondary),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('profile-featured-badge-edit'),
                tooltip: 'Choose an earned badge',
                onPressed: snapshot.connectionState == ConnectionState.waiting
                    ? null
                    : _chooseBadge,
                icon: const Icon(Icons.edit_outlined),
                color: PotiqColors.emerald,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _FeaturedBadgeData {
  const _FeaturedBadgeData(this.progress);
  final AchievementProgress progress;
}

class _BadgeEmblem extends StatelessWidget {
  const _BadgeEmblem({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF25342C), Color(0xFF111613)],
      ),
      border: Border.all(color: color, width: 1.5),
      boxShadow: [
        BoxShadow(color: color.withValues(alpha: .13), blurRadius: 12),
      ],
    ),
    child: Icon(icon, color: color, size: 22),
  );
}

Color _badgeAccent(AchievementMetric metric) => switch (metric) {
  AchievementMetric.completedMatches ||
  AchievementMetric.framesWon ||
  AchievementMetric.safeties => PotiqColors.emerald,
  AchievementMetric.matchWins ||
  AchievementMetric.highestBreak => PotiqColors.warning,
  AchievementMetric.completedBreaks ||
  AchievementMetric.flukes => const Color(0xFF63D5B2),
  AchievementMetric.snookersLaid ||
  AchievementMetric.successfulEscapes => const Color(0xFF6EB4E8),
  AchievementMetric.distinctModes => const Color(0xFFB3A3E8),
  AchievementMetric.winningStreak ||
  AchievementMetric.verifiedMatches ||
  AchievementMetric.fiftyPointBreaks ||
  AchievementMetric.verifiedComebacks => const Color(0xFF48D2A9),
};

IconData _achievementIcon(AchievementMetric metric) => switch (metric) {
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
