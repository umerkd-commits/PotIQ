import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_logo.dart';
import '../authentication/auth_repository.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/presentation/live_match_screen.dart';
import '../snooker/presentation/match_history_screen.dart';
import '../snooker/presentation/new_match_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.account,
    required this.matches,
    this.onOpenTab,
    this.storageNotice,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final ValueChanged<int>? onOpenTab;
  final String? storageNotice;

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
                              Text(
                                widget.storageNotice!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: PotiqColors.danger,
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

  Future<void> _startMatch() async {
    final match = await Navigator.of(context).push<SnookerMatch>(
      MaterialPageRoute(
        builder: (_) =>
            NewMatchScreen(account: widget.account, repository: widget.matches),
      ),
    );
    if (!mounted || match == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            LiveMatchScreen(match: match, repository: widget.matches),
      ),
    );
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MatchHistoryScreen(
          account: widget.account,
          repository: widget.matches,
        ),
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
