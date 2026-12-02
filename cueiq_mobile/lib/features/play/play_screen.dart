import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';
import '../doubles/data/doubles_records.dart';
import '../doubles/data/doubles_repository.dart';
import '../doubles/domain/doubles_state.dart';
import '../doubles/presentation/doubles_history_screen.dart';
import '../doubles/presentation/live_doubles_screen.dart';
import '../doubles/presentation/new_doubles_screen.dart';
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
    required this.doubles,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final List<String> playedModes;
  final DoublesRepository doubles;

  static const startSnookerKey = Key('play-start-snooker');
  static const startDoublesV1Key = Key('play-start-doubles-v1');
  static const startDoublesV2Key = Key('play-start-doubles-v2');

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
            'Standard Snooker, Doubles V1, and Doubles V2 can be scored. The other modes are listed so you can see what is coming.',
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
          _ModeTile(
            title: 'Doubles Snooker V1',
            detail: 'Teams of two. Visits go A1, B1, A2, B2. Best of 1 to 13.',
            available: true,
            onStart: () => _startDoubles(context, DoublesMode.v1),
            startKey: startDoublesV1Key,
            onHistory: () => _openHistory(context, DoublesMode.v1),
          ),
          _ModeTile(
            title: 'Doubles Snooker V2',
            detail: 'Teams of two. Teammates alternate after every pot. Best of 1 to 13.',
            available: true,
            onStart: () => _startDoubles(context, DoublesMode.v2),
            startKey: startDoublesV2Key,
            onHistory: () => _openHistory(context, DoublesMode.v2),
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
                available: mode == 'Standard Snooker' || mode.startsWith('Doubles'),
                onStart: () => _startRecent(context, mode),
              ),
        ],
      ),
    );
  }

  Future<void> _startRecent(BuildContext context, String mode) async {
    if (mode == 'Doubles Snooker V1') {
      await _startDoubles(context, DoublesMode.v1);
      return;
    }
    if (mode == 'Doubles Snooker V2') {
      await _startDoubles(context, DoublesMode.v2);
      return;
    }
    await _startSnooker(context);
  }

  Future<void> _startDoubles(BuildContext context, DoublesMode mode) async {
    final match = await Navigator.of(context).push<DoublesMatchRecord>(
      MaterialPageRoute(
        builder: (_) => NewDoublesScreen(
          account: account,
          mode: mode,
          doubles: doubles,
          profiles: matches,
        ),
      ),
    );
    if (match == null || !context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveDoublesScreen(match: match, repository: doubles),
      ),
    );
  }

  void _openHistory(BuildContext context, DoublesMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DoublesHistoryScreen(account: account, mode: mode, repository: doubles),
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
    this.onHistory,
  });

  final String title;
  final String detail;
  final bool available;
  final VoidCallback? onStart;
  final Key? startKey;
  final VoidCallback? onHistory;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        title: Text(title),
        subtitle: Text(detail),
        trailing: available
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (onHistory != null)
                    TextButton(onPressed: onHistory, child: const Text('History')),
                  TextButton(key: startKey, onPressed: onStart, child: const Text('Start')),
                ],
              )
            : const Text('Later', style: TextStyle(color: PotiqColors.textDisabled)),
      ),
    );
  }
}
