import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/presentation/live_match_screen.dart';
import '../snooker/presentation/new_match_screen.dart';

class PlayScreen extends StatelessWidget {
  const PlayScreen({
    super.key,
    required this.account,
    required this.matches,
    required this.playedModes,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final List<String> playedModes;

  static const startSnookerKey = Key('play-start-snooker');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Play')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('Start a match', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Only Standard Snooker singles can be scored. The other modes are listed so you can see what is coming.',
          ),
          const SizedBox(height: 16),
          Text('Snooker', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          _ModeTile(
            title: 'Standard Snooker',
            detail: 'Singles. Best of 1, 3, 5, or 7.',
            available: true,
            onStart: () => _startSnooker(context),
            startKey: startSnookerKey,
          ),
          for (final mode in _laterSnooker)
            _ModeTile(title: mode, detail: 'Not available yet.', available: false),
          const SizedBox(height: 16),
          Text('American Pool', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          for (final mode in const ['American 8-ball', 'American 9-ball'])
            _ModeTile(title: mode, detail: 'Not available yet.', available: false),
          const SizedBox(height: 16),
          Text('Recently played', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (playedModes.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('You have not played a mode yet.'),
              ),
            )
          else
            for (final mode in playedModes)
              _ModeTile(
                title: mode,
                detail: 'From your saved matches.',
                available: mode == 'Standard Snooker',
                onStart: mode == 'Standard Snooker' ? () => _startSnooker(context) : null,
              ),
        ],
      ),
    );
  }

  Future<void> _startSnooker(BuildContext context) async {
    final match = await Navigator.of(context).push<SnookerMatch>(
      MaterialPageRoute(
        builder: (_) => NewMatchScreen(account: account, repository: matches),
      ),
    );
    if (match == null || !context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveMatchScreen(match: match, repository: matches),
      ),
    );
  }
}

const _laterSnooker = [
  'Doubles Snooker V1',
  'Doubles Snooker V2',
  'Century',
  'Team Century',
  'Points',
  'Shootout V1',
  'Shootout V2',
];

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.title,
    required this.detail,
    required this.available,
    this.onStart,
    this.startKey,
  });

  final String title;
  final String detail;
  final bool available;
  final VoidCallback? onStart;
  final Key? startKey;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: Text(detail),
        trailing: available
            ? TextButton(key: startKey, onPressed: onStart, child: const Text('Start'))
            : const Text('Later', style: TextStyle(color: PotiqColors.textDisabled)),
      ),
    );
  }
}
