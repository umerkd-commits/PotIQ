import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_logo.dart';
import '../authentication/auth_repository.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/presentation/match_history_screen.dart';
import '../subscriptions/domain/premium_entitlement.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.account,
    required this.matches,
    this.onOpenTab,
    this.storageNotice,
    this.onRetryStorageSync,
    this.storageConflictCount = 0,
    this.storageFailureCount = 0,
    this.verifiedSnookerEligibleMatches,
    this.hasPremiumAccess = false,
    this.onPremiumRequired,
    this.premiumTrialExpiresAt,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final ValueChanged<int>? onOpenTab;
  final String? storageNotice;
  final Future<void> Function()? onRetryStorageSync;
  final int storageConflictCount;
  final int storageFailureCount;

  /// Count returned by the trusted rankings service from canonical results.
  final int? verifiedSnookerEligibleMatches;
  final bool hasPremiumAccess;
  final ValueChanged<PremiumFeature>? onPremiumRequired;
  final DateTime? premiumTrialExpiresAt;

  static const newMatchKey = Key('new-snooker-match');
  static const historyKey = Key('open-match-history');

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  Widget build(BuildContext context) {
    final name = widget.account.displayName.isEmpty
        ? 'player'
        : widget.account.displayName;
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -.34),
            radius: 1.05,
            colors: [PotiqColors.emeraldTint, PotiqColors.canvas],
          ),
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxHeight < 690;
              final logoSize = (constraints.maxHeight * .15)
                  .clamp(72.0, 108.0)
                  .toDouble();
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: compact ? 8 : 18,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        PotiqLogo(size: logoSize, showWordmark: true),
                        Column(
                          children: [
                            Text(
                              'Hello, $name',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    fontSize: 29,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Track your game. Own your identity.\nPlay. Compete. Connect.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    color: PotiqColors.textSecondary,
                                    fontStyle: FontStyle.italic,
                                    height: 1.45,
                                  ),
                            ),
                            if (widget.storageNotice != null) ...[
                              const SizedBox(height: 10),
                              _HomeSyncNotice(
                                message: widget.storageNotice!,
                                onReview: _reviewStorageSync,
                              ),
                            ],
                            if (widget.premiumTrialExpiresAt != null) ...[
                              const SizedBox(height: 10),
                              _TrialCountdown(
                                expiresAt: widget.premiumTrialExpiresAt!,
                                onTap: () => widget.onPremiumRequired?.call(
                                  PremiumFeature.advancedHistory,
                                ),
                              ),
                            ],
                          ],
                        ),
                        Semantics(
                          button: true,
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              key: HomeScreen.newMatchKey,
                              borderRadius: BorderRadius.circular(20),
                              onTap: _startMatch,
                              child: Ink(
                                height: 58,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFF20D7A0),
                                      Color(0xFF00B887),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: const Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      color: PotiqColors.canvas,
                                      size: 28,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Start a Match',
                                      style: TextStyle(
                                        color: PotiqColors.canvas,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        Column(
                          children: [
                            Row(
                              children: [
                                _HomeShortcut(
                                  icon: Icons.bar_chart_rounded,
                                  label: 'Rankings',
                                  onTap: () => widget.onOpenTab?.call(2),
                                ),
                                const SizedBox(width: 12),
                                _HomeShortcut(
                                  icon: Icons.people_outline_rounded,
                                  label: 'Friends',
                                  onTap: () => widget.onOpenTab?.call(3),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                _HomeShortcut(
                                  key: HomeScreen.historyKey,
                                  icon: Icons.history_rounded,
                                  label: 'History',
                                  onTap: _openHistory,
                                ),
                                const SizedBox(width: 12),
                                _HomeShortcut(
                                  icon: Icons.person_outline_rounded,
                                  label: 'Profile',
                                  onTap: () => widget.onOpenTab?.call(4),
                                ),
                              ],
                            ),
                            if (widget.hasPremiumAccess) ...[
                              const SizedBox(height: 12),
                              Card(
                                margin: EdgeInsets.zero,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          const Expanded(
                                            child: Text(
                                              'Snooker ranking eligibility',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          Text(
                                            widget.verifiedSnookerEligibleMatches ==
                                                    null
                                                ? '— / 20'
                                                : '${widget.verifiedSnookerEligibleMatches!.clamp(0, 20)} / 20',
                                            style: const TextStyle(
                                              color: PotiqColors.emerald,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 7),
                                      LinearProgressIndicator(
                                        value:
                                            widget.verifiedSnookerEligibleMatches ==
                                                null
                                            ? null
                                            : (widget.verifiedSnookerEligibleMatches! /
                                                      20)
                                                  .clamp(0, 1),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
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
  }

  void _startMatch() {
    // Match creation starts from the existing mode selector so the user can
    // choose any available format instead of being sent directly to Snooker.
    widget.onOpenTab?.call(1);
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MatchHistoryScreen(
          account: widget.account,
          repository: widget.matches,
          hasPremiumAccess: widget.hasPremiumAccess,
          onPremiumRequired: widget.onPremiumRequired,
        ),
      ),
    );
  }

  Future<void> _reviewStorageSync() async {
    final retry = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Match history sync'),
        content: Text(
          '${widget.storageConflictCount > 0 ? '${widget.storageConflictCount} history item(s) have event streams that need review. ' : ''}'
          '${widget.storageFailureCount > 0 ? '${widget.storageFailureCount} history item(s) will retry after a connection or temporary service issue clears. ' : ''}'
          'PotIQ keeps each device copy and the account archive. It will not overwrite a history when event streams disagree. You can review saved matches or retry synchronization when connected.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop(false);
              _openHistory();
            },
            child: const Text('Open History'),
          ),
          if (widget.onRetryStorageSync != null)
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Retry sync'),
            ),
        ],
      ),
    );
    if (retry == true) await widget.onRetryStorageSync?.call();
  }
}

class _HomeSyncNotice extends StatelessWidget {
  const _HomeSyncNotice({required this.message, required this.onReview});

  final String message;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
    decoration: BoxDecoration(
      color: PotiqColors.surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: PotiqColors.borderSubtle),
    ),
    child: Row(
      children: [
        const Icon(Icons.sync_problem_outlined, color: PotiqColors.warning),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            message,
            textAlign: TextAlign.left,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: PotiqColors.textSecondary),
          ),
        ),
        TextButton(onPressed: onReview, child: const Text('Review')),
      ],
    ),
  );
}

class _TrialCountdown extends StatelessWidget {
  const _TrialCountdown({required this.expiresAt, required this.onTap});

  final DateTime expiresAt;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final remaining = expiresAt.difference(DateTime.now());
    final days = remaining.isNegative
        ? 0
        : (remaining.inSeconds / Duration.secondsPerDay).ceil();
    return Semantics(
      label: 'Premium trial: $days days remaining',
      child: ActionChip(
        avatar: const Icon(Icons.workspace_premium_outlined, size: 18),
        label: Text('Premium trial · $days days left'),
        onPressed: onTap,
      ),
    );
  }
}

class _HomeShortcut extends StatelessWidget {
  const _HomeShortcut({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: SizedBox(
            height: 55,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: PotiqColors.emerald, size: 21),
                const SizedBox(width: 8),
                Text(label, style: Theme.of(context).textTheme.labelLarge),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
