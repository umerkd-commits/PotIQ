import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import 'rankings_repository.dart';

class VerifiedRankingsScreen extends StatefulWidget {
  const VerifiedRankingsScreen({super.key, required this.repository});

  final RankingsRepository? repository;

  @override
  State<VerifiedRankingsScreen> createState() => _VerifiedRankingsScreenState();
}

class _VerifiedRankingsScreenState extends State<VerifiedRankingsScreen> {
  var _category = PotIQRankingCategory.standardSnooker;
  late Future<
    ({VerifiedRankingSnapshot? leaderboard, VerifiedRankingSnapshot? history})
  >
  _data = _load();

  Future<
    ({VerifiedRankingSnapshot? leaderboard, VerifiedRankingSnapshot? history})
  >
  _load() async {
    final repository = widget.repository;
    if (repository == null) return (leaderboard: null, history: null);
    final results = await Future.wait([
      repository.loadLeaderboard(_category),
      repository.loadMyHistory(_category),
    ]);
    return (leaderboard: results[0], history: results[1]);
  }

  void _changeCategory(PotIQRankingCategory category) {
    setState(() {
      _category = category;
      _data = _load();
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Rankings')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        children: [
          Text(
            'Verified player ratings',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 6),
          const Text(
            'Rankings use completed shared matches reconstructed from their canonical event history. Points Mode and incomplete or invalid match histories are excluded.',
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in PotIQRankingCategory.values)
                ChoiceChip(
                  label: Text(category.label),
                  selected: _category == category,
                  onSelected: (_) => _changeCategory(category),
                ),
            ],
          ),
          const SizedBox(height: 14),
          FutureBuilder<
            ({
              VerifiedRankingSnapshot? leaderboard,
              VerifiedRankingSnapshot? history,
            })
          >(
            future: _data,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return _StatusCard(
                  icon: snapshot.error is RankingsRequestException &&
                          (snapshot.error as RankingsRequestException)
                                  .message
                                  .contains('Premium')
                      ? Icons.lock_outline
                      : Icons.cloud_off_outlined,
                  text: snapshot.error is RankingsRequestException
                      ? (snapshot.error as RankingsRequestException).message
                      : 'Verified rankings could not be loaded. Retry in a moment.',
                  onRetry: () => setState(() => _data = _load()),
                );
              }
              final data = snapshot.data;
              final ranking = data?.leaderboard;
              if (ranking == null) {
                return const _StatusCard(
                  icon: Icons.cloud_off_outlined,
                  text: 'Rankings are not connected to this account yet.',
                );
              }
              if (!ranking.configured) {
                return _StatusCard(
                  icon: Icons.hourglass_empty,
                  text: ranking.verificationPending
                      ? 'Ratings are not published until the deployed rankings endpoint and its security path are verified. No ratings or history are shown.'
                      : 'Ratings are not active yet. PotIQ has not approved an initial rating or K-factor. No sample rankings are shown.',
                  footer:
                      'Your eligible completed matches: ${ranking.eligibleMatches} of ${ranking.threshold}. Overall: ${ranking.overallEligibleMatches} of ${ranking.threshold}.',
                );
              }
              if (_category == PotIQRankingCategory.overall) {
                return _StatusCard(
                  icon: Icons.insights_outlined,
                  text: 'Overall tracks eligibility only. PotIQ has not defined a cross-mode overall rating.',
                  footer:
                      '${ranking.eligibleMatches} of ${ranking.threshold} eligible completed matches.',
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _StatusCard(
                    icon: Icons.leaderboard_outlined,
                    text: 'Your ${_category.label} rating eligibility',
                    footer:
                        '${ranking.eligibleMatches} of ${ranking.threshold} eligible completed matches. Ratings remain provisional until the threshold is reached.',
                  ),
                  const SizedBox(height: 12),
                  if (ranking.leaderboard.isEmpty)
                    const _StatusCard(
                      icon: Icons.leaderboard_outlined,
                      text: 'No visible verified results are available for this category yet.',
                    )
                  else
                    Card(
                      child: Column(
                        children: [
                          for (final entry in ranking.leaderboard)
                            ListTile(
                              leading: CircleAvatar(
                                child: Text('${entry.rank}'),
                              ),
                              title: Text(entry.displayName),
                              subtitle: Text(
                                '${entry.matchesPlayed} matches · ${entry.established ? 'Established' : 'Provisional'}',
                              ),
                              trailing: Text(
                                entry.rating.toStringAsFixed(0),
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(color: PotiqColors.emerald),
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (data?.history?.history.isNotEmpty == true) ...[
                    const SizedBox(height: 16),
                    Text(
                      'Your rating history',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 6),
                    for (final change in data!.history!.history.reversed.take(
                      20,
                    ))
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          change.playedAt.toLocal().toString().split('.').first,
                        ),
                        subtitle: Text(
                          '${change.matchesPlayed} eligible matches',
                        ),
                        trailing: Text(
                          '${change.change >= 0 ? '+' : ''}${change.change.toStringAsFixed(1)}',
                          style: TextStyle(
                            color: change.change >= 0
                                ? PotiqColors.emerald
                                : PotiqColors.danger,
                          ),
                        ),
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.text,
    this.footer,
    this.onRetry,
  });

  final IconData icon;
  final String text;
  final String? footer;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: PotiqColors.emerald),
              const SizedBox(width: 12),
              Expanded(child: Text(text)),
            ],
          ),
          if (footer != null) ...[
            const SizedBox(height: 10),
            Text(footer!, style: Theme.of(context).textTheme.bodySmall),
          ],
          if (onRetry != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onRetry, child: const Text('Retry')),
            ),
        ],
      ),
    ),
  );
}
