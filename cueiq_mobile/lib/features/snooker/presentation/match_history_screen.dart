import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../authentication/auth_repository.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../data/supabase_match_repository.dart';
import '../domain/snooker_actions.dart';
import '../domain/snooker_stats.dart';
import '../../subscriptions/domain/premium_entitlement.dart';
import 'match_detail_screen.dart';
import 'player_avatar.dart';

class MatchHistoryScreen extends StatefulWidget {
  const MatchHistoryScreen({
    super.key,
    required this.account,
    required this.repository,
    this.hasPremiumAccess = false,
    this.onPremiumRequired,
    this.onOpenSharedMatches,
  });

  final PlayerAccount account;
  final MatchRepository repository;
  final bool hasPremiumAccess;
  final ValueChanged<PremiumFeature>? onPremiumRequired;
  final VoidCallback? onOpenSharedMatches;

  @override
  State<MatchHistoryScreen> createState() => _MatchHistoryScreenState();
}

class _MatchHistoryScreenState extends State<MatchHistoryScreen> {
  late Future<List<SnookerMatch>> _matches = widget.repository.listMatches(
    widget.account.id,
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Matches')),
      body: FutureBuilder<List<SnookerMatch>>(
        future: _matches,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            final error = snapshot.error;
            final message = error is MatchStorageException
                ? error.message
                : 'Matches could not be loaded.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(message),
              ),
            );
          }
          final matches = snapshot.data ?? const [];
          if (matches.isEmpty && widget.onOpenSharedMatches == null) {
            return const Center(child: Text('No snooker matches yet.'));
          }
          if (matches.isEmpty) {
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(8, 12, 8, 16),
                  child: Text('No local snooker matches yet.'),
                ),
                _sharedHistoryTile(),
              ],
            );
          }
          final stats = PlayerStatistics.fromMatches(
            matches,
            'user:${widget.account.id}',
          );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (widget.onOpenSharedMatches != null) ...[
                _sharedHistoryTile(),
                const SizedBox(height: 12),
              ],
              if (widget.hasPremiumAccess) ...[
                _Summary(stats: stats),
                const SizedBox(height: 12),
              ],
              for (final match in matches)
                _HistoryTile(
                  match: match,
                  accountId: widget.account.id,
                  showAdvanced: widget.hasPremiumAccess,
                  onOpen: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MatchDetailScreen(
                          match: match,
                          repository: widget.repository,
                          account: widget.account,
                          hasPremiumAccess: widget.hasPremiumAccess,
                          onPremiumRequired: widget.onPremiumRequired,
                        ),
                      ),
                    );
                    setState(
                      () => _matches = widget.repository.listMatches(
                        widget.account.id,
                      ),
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _sharedHistoryTile() => Card(
    child: ListTile(
      key: const Key('snooker-shared-history'),
      leading: const Icon(Icons.groups_outlined),
      title: const Text('Shared match history'),
      subtitle: const Text('Open your completed and live multiplayer matches.'),
      trailing: const Icon(
        Icons.chevron_right,
        color: PotiqColors.textSecondary,
      ),
      onTap: widget.onOpenSharedMatches,
    ),
  );
}

class _Summary extends StatelessWidget {
  const _Summary({required this.stats});

  final PlayerStatistics stats;

  @override
  Widget build(BuildContext context) {
    final win = stats.winPercentage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          '${stats.matchesPlayed} played · ${stats.matchesWon} won · ${stats.matchesLost} lost'
          '${win == null ? '' : ' · ${(win * 100).toStringAsFixed(0)}%'}'
          '\nFrames ${stats.framesWon}-${stats.framesLost}'
          ' · Highest break ${stats.highestBreak}'
          '\nSnookers ${stats.snookersLaid} · Escapes '
          '${stats.successfulEscapes}/${stats.escapeAttempts}'
          ' · Fouls ${stats.fouls} · Safeties ${stats.safeties}',
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({
    required this.match,
    required this.accountId,
    required this.showAdvanced,
    required this.onOpen,
  });

  final SnookerMatch match;
  final String accountId;
  final bool showAdvanced;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    MatchParticipant? me;
    for (final player in match.players) {
      if (player.userId == accountId) {
        me = player;
      }
    }
    final opponent = me == null ? match.player(1) : match.player(1 - me.slot);
    final mySlot = me?.slot;
    final result = !match.state.matchOver
        ? 'Live'
        : mySlot == null
        ? 'Scored'
        : match.state.matchWinner == mySlot
        ? 'Won'
        : 'Lost';
    final frames = '${match.state.framesWon[0]}-${match.state.framesWon[1]}';
    final end = match.endedAt ?? match.startedAt;
    final duration = end.difference(match.startedAt);
    return Card(
      child: ListTile(
        leading: PlayerAvatar(
          name: opponent.displayName,
          imageUrl: opponent.avatarUrl,
          avatarId: opponent.avatarId,
          guest: opponent.isGuest,
        ),
        title: Text(
          '${match.player(0).displayName} v ${match.player(1).displayName}',
        ),
        subtitle: Text(
          '${_date(match.startedAt)} · $result · Frames $frames · '
          '${match.usesQuickScoring ? 'Quick Scoring' : 'Detailed Scoring'}\n'
          '${showAdvanced && match.events.any((event) => event.action is PotBall || event.action is PotMultipleReds) ? 'Highest break ${match.state.highestBreak} · ' : ''}'
          '${_duration(duration)}',
        ),
        isThreeLine: true,
        trailing: const Icon(
          Icons.chevron_right,
          color: PotiqColors.textSecondary,
        ),
        onTap: onOpen,
      ),
    );
  }
}

String _date(DateTime value) {
  final local = value.toLocal();
  return '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
}

String _duration(Duration duration) {
  final hours = duration.inHours;
  final minutes = duration.inMinutes.remainder(60);
  if (hours > 0) {
    return '${hours}h ${minutes}m';
  }
  final seconds = duration.inSeconds.remainder(60);
  return '${minutes}m ${seconds}s';
}
