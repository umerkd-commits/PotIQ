import 'package:material_ui/material_ui.dart';

import '../../authentication/auth_repository.dart';
import '../data/doubles_records.dart';
import '../data/doubles_repository.dart';
import '../domain/doubles_state.dart';
import '../domain/doubles_stats.dart';
import '../../subscriptions/domain/premium_entitlement.dart';
import 'live_doubles_screen.dart';

class DoublesHistoryScreen extends StatefulWidget {
  const DoublesHistoryScreen({
    super.key,
    required this.account,
    required this.mode,
    required this.repository,
    this.showAdvancedStatistics = false,
    this.onPremiumRequired,
  });

  final PlayerAccount account;
  final DoublesMode mode;
  final DoublesRepository repository;
  final bool showAdvancedStatistics;
  final ValueChanged<PremiumFeature>? onPremiumRequired;

  @override
  State<DoublesHistoryScreen> createState() => _DoublesHistoryScreenState();
}

class _DoublesHistoryScreenState extends State<DoublesHistoryScreen> {
  late Future<List<DoublesMatchRecord>> _matches;

  @override
  void initState() {
    super.initState();
    _matches = widget.repository.listMatches(widget.account.id, widget.mode);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('${widget.mode.label} history')),
      body: FutureBuilder<List<DoublesMatchRecord>>(
        future: _matches,
        builder: (context, snapshot) {
          final matches = snapshot.data ?? const <DoublesMatchRecord>[];
          final stats = DoublesStatistics.fromMatches(
            matches,
            widget.account.id,
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              Text('These results are only for ${widget.mode.label}.'),
              const SizedBox(height: 4),
              const Text('They do not change Elo.'),
              if (widget.showAdvancedStatistics) ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      '${stats.matchesPlayed} matches · ${stats.matchesWon} wins · ${stats.framesWon} frames · ${stats.pointsScored} points · highest break ${stats.highestBreak} · ${stats.pots} pots · ${stats.fouls} fouls',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: CircularProgressIndicator())
              else if (matches.isEmpty)
                const Text('No matches in this history yet.')
              else
                for (final match in matches)
                  Card(
                    child: ListTile(
                      title: Text(match.title()),
                      subtitle: Text(_result(match)),
                      onTap: () {
                        if (!widget.showAdvancedStatistics) {
                          widget.onPremiumRequired?.call(
                            PremiumFeature.advancedHistory,
                          );
                          return;
                        }
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => LiveDoublesScreen(
                              match: match,
                              repository: widget.repository,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }

  String _result(DoublesMatchRecord match) {
    final state = match.state;
    final frames = '${state.framesWon[0]}–${state.framesWon[1]}';
    final scoring = match.scoringMethod == DoublesScoringMethod.quick
        ? 'Quick Scoring'
        : 'Detailed Scoring';
    if (!state.matchOver) {
      return '$scoring · In progress · $frames';
    }
    return '$scoring · ${DoublesRotation.teamName(state.matchWinner!)} won · $frames';
  }
}
