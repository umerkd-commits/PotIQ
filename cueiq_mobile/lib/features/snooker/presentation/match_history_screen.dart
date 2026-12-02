import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../authentication/auth_repository.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../data/supabase_match_repository.dart';
import '../domain/snooker_stats.dart';
import 'match_detail_screen.dart';
import 'player_avatar.dart';

class MatchHistoryScreen extends StatefulWidget {
  const MatchHistoryScreen({super.key, required this.account, required this.repository});

  final PlayerAccount account;
  final MatchRepository repository;

  @override
  State<MatchHistoryScreen> createState() => _MatchHistoryScreenState();
}

class _MatchHistoryScreenState extends State<MatchHistoryScreen> {
  late Future<List<SnookerMatch>> _matches = widget.repository.listMatches(widget.account.id);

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
            return Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(message)));
          }
          final matches = snapshot.data ?? const [];
          if (matches.isEmpty) {
            return const Center(child: Text('No snooker matches yet.'));
          }
          final stats = PlayerStatistics.fromMatches(matches, 'user:${widget.account.id}');
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _Summary(stats: stats),
              const SizedBox(height: 12),
              for (final match in matches)
                _HistoryTile(
                  match: match,
                  accountId: widget.account.id,
                  onOpen: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => MatchDetailScreen(
                          match: match,
                          repository: widget.repository,
                          account: widget.account,
                        ),
                      ),
                    );
                    setState(() => _matches = widget.repository.listMatches(widget.account.id));
                  },
                ),
            ],
          );
        },
      ),
    );
  }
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
          ' · Fouls ${stats.fouls} · Safeties ${stats.safeties}',
        ),
      ),
    );
  }
}

class _HistoryTile extends StatelessWidget {
  const _HistoryTile({required this.match, required this.accountId, required this.onOpen});

  final SnookerMatch match;
  final String accountId;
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
          guest: opponent.isGuest,
        ),
        title: Text('${match.player(0).displayName} v ${match.player(1).displayName}'),
        subtitle: Text(
          '${_date(match.startedAt)} · $result · Frames $frames\n'
          'Highest break ${match.state.highestBreak} · ${_duration(duration)}',
        ),
        isThreeLine: true,
        trailing: const Icon(Icons.chevron_right, color: PotiqColors.textSecondary),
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
