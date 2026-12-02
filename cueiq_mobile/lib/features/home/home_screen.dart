import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/data/supabase_match_repository.dart';
import '../snooker/domain/snooker_stats.dart';
import '../snooker/presentation/live_match_screen.dart';
import '../snooker/presentation/match_detail_screen.dart';
import '../snooker/presentation/match_history_screen.dart';
import '../snooker/presentation/new_match_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.account,
    required this.matches,
    this.storageNotice,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final String? storageNotice;

  static const newMatchKey = Key('new-snooker-match');
  static const historyKey = Key('open-match-history');

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late Future<List<SnookerMatch>> _matches = widget.matches.listMatches(widget.account.id);

  @override
  Widget build(BuildContext context) {
    final name = widget.account.displayName.isEmpty ? 'player' : widget.account.displayName;
    return Scaffold(
      appBar: AppBar(title: const Text('PotIQ')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Hello, $name', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const Text('Start a Standard Snooker match, then pick up your recent games.'),
          if (widget.storageNotice != null) ...[
            const SizedBox(height: 12),
            Text(widget.storageNotice!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: HomeScreen.newMatchKey,
            onPressed: _startMatch,
            child: const Text('Start match'),
          ),
          const SizedBox(height: 8),
          const Text('This starts Standard Snooker singles.'),
          const SizedBox(height: 28),
          Text('Your snooker record', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          FutureBuilder<List<SnookerMatch>>(
            future: _matches,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator();
              }
              if (snapshot.hasError) {
                final error = snapshot.error;
                return Text(
                  error is MatchStorageException ? error.message : 'Matches could not be loaded.',
                );
              }
              final matches = snapshot.data ?? const <SnookerMatch>[];
              final stats = PlayerStatistics.fromMatches(matches, 'user:${widget.account.id}');
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _RecordCard(stats: stats),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Recent matches', style: Theme.of(context).textTheme.titleMedium),
                      ),
                      TextButton(
                        key: HomeScreen.historyKey,
                        onPressed: () => _openHistory(),
                        child: const Text('All matches'),
                      ),
                    ],
                  ),
                  if (matches.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('No snooker matches yet.'),
                      ),
                    )
                  else
                    for (final match in matches.take(5))
                      Card(
                        child: ListTile(
                          title: Text('${match.player(0).displayName} v ${match.player(1).displayName}'),
                          subtitle: Text(
                            match.state.matchOver
                                ? 'Completed · ${match.state.framesWon[0]}-${match.state.framesWon[1]}'
                                : 'Live · tap to continue',
                          ),
                          onTap: () => _openMatch(match),
                        ),
                      ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _startMatch() async {
    final match = await Navigator.of(context).push<SnookerMatch>(
      MaterialPageRoute(
        builder: (_) => NewMatchScreen(account: widget.account, repository: widget.matches),
      ),
    );
    if (!mounted || match == null) {
      _reload();
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveMatchScreen(match: match, repository: widget.matches),
      ),
    );
    if (mounted) {
      _reload();
    }
  }

  Future<void> _openHistory() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MatchHistoryScreen(account: widget.account, repository: widget.matches),
      ),
    );
    if (mounted) {
      _reload();
    }
  }

  Future<void> _openMatch(SnookerMatch match) async {
    final screen = match.state.matchOver
        ? MatchDetailScreen(match: match, repository: widget.matches, account: widget.account)
        : LiveMatchScreen(match: match, repository: widget.matches);
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) {
      _reload();
    }
  }

  void _reload() {
    final next = widget.matches.listMatches(widget.account.id);
    setState(() {
      _matches = next;
    });
  }
}

class _RecordCard extends StatelessWidget {
  const _RecordCard({required this.stats});

  final PlayerStatistics stats;

  @override
  Widget build(BuildContext context) {
    if (stats.matchesPlayed == 0) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text('No Standard Snooker results for your account yet.'),
        ),
      );
    }
    final wins = stats.winPercentage;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          'Standard Snooker\n'
          '${stats.matchesPlayed} played · ${stats.matchesWon} won · ${stats.matchesLost} lost'
          '${wins == null ? '' : ' · ${(wins * 100).toStringAsFixed(0)}%'}'
          '\nFrames ${stats.framesWon}-${stats.framesLost} · Highest break ${stats.highestBreak}',
        ),
      ),
    );
  }
}
