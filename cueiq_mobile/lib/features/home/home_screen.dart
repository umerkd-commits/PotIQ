import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/data/supabase_match_repository.dart';
import '../snooker/presentation/live_match_screen.dart';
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
          Text('Hello, $name', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Standard snooker singles is ready to score. Clubs and other formats come later.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          if (widget.storageNotice != null) ...[
            const SizedBox(height: 12),
            Text(widget.storageNotice!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: HomeScreen.newMatchKey,
            onPressed: _startMatch,
            child: const Text('New snooker match'),
          ),
          const SizedBox(height: 24),
          Text('Cue sports', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const _SportCard(
            title: 'Snooker',
            detail: 'Standard singles scoring is available. Other snooker formats come later.',
          ),
          const SizedBox(height: 8),
          const _SportCard(
            title: 'American 8-ball',
            detail: 'Separate scoring engine. Not available in this milestone.',
          ),
          const SizedBox(height: 8),
          const _SportCard(
            title: 'American 9-ball',
            detail: 'Separate scoring engine. Not available in this milestone.',
          ),
          const SizedBox(height: 24),
          Text('Matches', style: Theme.of(context).textTheme.titleMedium),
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
              if (matches.isEmpty) {
                return const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('No snooker matches yet.'),
                  ),
                );
              }
              return Column(
                children: [
                  for (final match in matches.take(5))
                    Card(
                      child: ListTile(
                        title: Text('${match.player(0).displayName} v ${match.player(1).displayName}'),
                        subtitle: Text(match.state.matchOver ? 'Completed' : 'Live · tap to continue'),
                        onTap: match.state.matchOver
                            ? null
                            : () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => LiveMatchScreen(match: match, repository: widget.matches),
                                ),
                              ),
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
      setState(() => _matches = widget.matches.listMatches(widget.account.id));
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveMatchScreen(match: match, repository: widget.matches),
      ),
    );
    if (mounted) {
      setState(() => _matches = widget.matches.listMatches(widget.account.id));
    }
  }
}

class _SportCard extends StatelessWidget {
  const _SportCard({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(detail, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
