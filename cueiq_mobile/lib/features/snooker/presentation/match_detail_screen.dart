import 'package:material_ui/material_ui.dart';

import '../../authentication/auth_repository.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../domain/snooker_actions.dart';
import '../domain/snooker_stats.dart';
import '../../subscriptions/domain/premium_entitlement.dart';
import 'live_match_screen.dart';

class MatchDetailScreen extends StatefulWidget {
  const MatchDetailScreen({
    super.key,
    required this.match,
    required this.repository,
    required this.account,
    this.hasPremiumAccess = false,
    this.onPremiumRequired,
  });

  final SnookerMatch match;
  final MatchRepository repository;
  final PlayerAccount account;
  final bool hasPremiumAccess;
  final ValueChanged<PremiumFeature>? onPremiumRequired;

  @override
  State<MatchDetailScreen> createState() => _MatchDetailScreenState();
}

class _MatchDetailScreenState extends State<MatchDetailScreen> {
  late SnookerMatch _match = widget.match;
  HeadToHead? _headToHead;

  @override
  void initState() {
    super.initState();
    if (widget.hasPremiumAccess) _loadHeadToHead();
  }

  Future<void> _loadHeadToHead() async {
    if (!widget.hasPremiumAccess) return;
    final matches = await widget.repository.listMatches(widget.account.id);
    if (!mounted) {
      return;
    }
    final first = _match.players[0];
    final second = _match.players[1];
    setState(() {
      _headToHead = HeadToHead.between(matches, _key(first), _key(second));
    });
  }

  String _key(MatchParticipant player) {
    if (player.isGuest) {
      return 'name:${player.displayName.trim().toLowerCase()}';
    }
    return player.identityKey;
  }

  @override
  Widget build(BuildContext context) {
    final undone = {
      for (final event in _match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final head = _headToHead;
    return Scaffold(
      appBar: AppBar(title: const Text('Match')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${_match.player(0).displayName}  ${_match.state.framesWon[0]}–${_match.state.framesWon[1]}  ${_match.player(1).displayName}',
          ),
          Text(
            'Best of ${_match.bestOf} · ${_match.state.matchOver ? 'Completed' : 'Live'}',
          ),
          Text(
            _match.usesQuickScoring ? 'Quick Scoring' : 'Detailed Scoring',
            style: Theme.of(context).textTheme.labelLarge,
          ),
          if (!_match.state.matchOver)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: FilledButton(
                onPressed: () async {
                  final updated = await widget.repository.getMatch(_match.id);
                  if (!context.mounted || updated == null) {
                    return;
                  }
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => LiveMatchScreen(
                        match: updated,
                        repository: widget.repository,
                        hasPremiumAccess: widget.hasPremiumAccess,
                        onPremiumRequired: widget.onPremiumRequired,
                      ),
                    ),
                  );
                  final refreshed = await widget.repository.getMatch(_match.id);
                  if (mounted && refreshed != null) {
                    setState(() => _match = refreshed);
                  }
                },
                child: const Text('Continue scoring'),
              ),
            ),
          const SizedBox(height: 16),
          Text('Frames', style: Theme.of(context).textTheme.titleMedium),
          for (final frame in _match.state.completedFrames)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Frame ${frame.frameNumber}'),
              subtitle: Text(
                '${frame.scores[0]}–${frame.scores[1]} · ${_match.player(frame.winnerSlot).displayName} · ${frame.endReason}'
                '${widget.hasPremiumAccess && _match.events.any((event) => event.frameNumber == frame.frameNumber && (event.action is PotBall || event.action is PotMultipleReds)) ? '\nHighest break ${frame.highestBreak}' : ''}',
              ),
            ),
          if (!_match.state.matchOver)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Frame ${_match.state.frameNumber} in progress'),
              subtitle: Text(
                '${_match.state.frame.scores[0]}–${_match.state.frame.scores[1]}',
              ),
            ),
          if (widget.hasPremiumAccess) ...[
            const SizedBox(height: 8),
            Text(
              'Scoring history',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final event in _match.events)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  event.isUndo ? 'Undo' : describeAction(event.action),
                  style: TextStyle(
                    decoration: undone.contains(event.id)
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                subtitle: Text(
                  'Frame ${event.frameNumber}'
                  '${event.pointsAwarded > 0 ? ' · ${event.pointsAwarded} points' : ''}'
                  '${event.shotDurationMs == null ? '' : ' · ${(event.shotDurationMs! / 1000).toStringAsFixed(1)}s'}',
                ),
              ),
            if (head != null) ...[
              const SizedBox(height: 8),
              Text(
                'Head to head',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              Text(
                head.matches == 0
                    ? 'No completed comparison yet.'
                    : '${head.matches} matches · ${_match.player(0).displayName} ${head.winsForFirst}–${head.winsForSecond} ${_match.player(1).displayName}'
                          '\nFrames ${head.framesForFirst}–${head.framesForSecond}'
                          '${_match.players.any((player) => player.isGuest) ? '\nGuest results are grouped by the name entered for that guest.' : ''}',
              ),
            ],
          ] else ...[
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('Scoring history and head-to-head'),
                subtitle: const Text('Advanced match details require Premium.'),
                onTap: () => widget.onPremiumRequired?.call(
                  PremiumFeature.advancedHistory,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
