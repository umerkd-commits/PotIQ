import 'package:material_ui/material_ui.dart';

import '../domain/points_settlement.dart';
import 'points_balance_text.dart';

/// Shared balance presentation for live points, frame summaries, history, and
/// final monetary settlement. All amounts use the same sign/color convention.
class PointsSettlementPanel extends StatelessWidget {
  const PointsSettlementPanel({
    super.key,
    required this.state,
    this.includeHistory = true,
    this.moneyTotals,
    this.playerLabels = const {},
  });

  final PointsSettlementState state;
  final bool includeHistory;
  final Map<String, Map<String, int>>? moneyTotals;
  final Map<String, String> playerLabels;

  @override
  Widget build(BuildContext context) {
    final historicalPlayerBalances = <int, Map<String, int>>{};
    final historicalTableBalances = <int, int>{};
    final runningPlayers = <String, int>{};
    var runningTable = 0;
    for (final frame in state.history) {
      if (frame.playerBalancesAfterFrame.isNotEmpty) {
        runningPlayers.addAll(frame.playerBalancesAfterFrame);
      } else {
        for (final id in frame.playerOrder) {
          runningPlayers[id] =
              (runningPlayers[id] ?? 0) +
              frame.circularDifferences[id]! -
              frame.tDeductionPerPlayer;
        }
      }
      runningTable =
          frame.tableBalanceAfterFrame ??
          runningTable + frame.tDeductionPerPlayer * frame.playerOrder.length;
      historicalPlayerBalances[frame.frameNumber] = Map.unmodifiable(
        Map<String, int>.from(runningPlayers),
      );
      historicalTableBalances[frame.frameNumber] = runningTable;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Running balances',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final player in state.activePlayers)
          ListTile(
            dense: true,
            title: Text(player.displayName),
            trailing: PointsBalanceText(value: player.balance, label: 'pts'),
          ),
        ListTile(
          dense: true,
          title: const Text('T'),
          trailing: PointsBalanceText(value: state.tableBalance, label: 'pts'),
        ),
        for (final frame
            in includeHistory
                ? state.history
                : const <PointsFrameSettlement>[]) ...[
          const Divider(),
          Text(
            'Frame ${frame.frameNumber} · ${frame.currencyCode} ${(frame.minorUnitsPerPoint / 100).toStringAsFixed(2)} per point',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          ListTile(
            dense: true,
            title: Text(
              'T deduction ${frame.tDeductionPerPlayer} × ${frame.playerOrder.length}',
            ),
            subtitle: Text(
              'Frame T credit +${frame.tDeductionPerPlayer * frame.playerOrder.length} · bank after frame ${frame.frameNumber}',
            ),
            trailing: PointsBalanceText(
              value: historicalTableBalances[frame.frameNumber]!,
              label: 'T bank',
            ),
          ),
          for (var rank = 0; rank < frame.playerOrder.length; rank++)
            ListTile(
              key: Key('points-frame-${frame.frameNumber}-rank-${rank + 1}'),
              dense: true,
              title: Text(
                '${rank + 1}. ${playerLabels[frame.playerOrder[rank]] ?? frame.playerOrder[rank]}',
              ),
              subtitle: Text(
                'Score ${frame.frameScores[frame.playerOrder[rank]]} · circular Δ ${frame.circularDifferences[frame.playerOrder[rank]]} · T −${frame.tDeductionPerPlayer} · frame net ${frame.circularDifferences[frame.playerOrder[rank]]! - frame.tDeductionPerPlayer} · bank after ${historicalPlayerBalances[frame.frameNumber]![frame.playerOrder[rank]] ?? 0}',
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  PointsBalanceText(
                    value:
                        frame.circularDifferences[frame.playerOrder[rank]]! -
                        frame.tDeductionPerPlayer,
                    label: 'frame pts',
                  ),
                  PointsBalanceText(
                    value: frame.moneyDifferences[frame.playerOrder[rank]] ?? 0,
                    currencyCode: frame.currencyCode,
                    minorUnits: true,
                  ),
                ],
              ),
            ),
        ],
        if (includeHistory || moneyTotals != null) ...[
          const Divider(),
          Text(
            '${includeHistory ? 'Final' : 'Current'} monetary totals · T excluded',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final currency
              in (moneyTotals ?? state.monetaryTotalsByCurrency).keys) ...[
            for (final entry
                in (moneyTotals ?? state.monetaryTotalsByCurrency)[currency]!
                    .entries)
              ListTile(
                dense: true,
                title: Text(
                  entry.key == '_unallocated'
                      ? 'Unallocated transfer recipient'
                      : entry.key == '_departed_settlements'
                      ? 'Departed player settlements'
                      : (playerLabels[entry.key] ?? entry.key),
                ),
                trailing: PointsBalanceText(
                  value: entry.value,
                  currencyCode: currency,
                  minorUnits: true,
                ),
              ),
            ListTile(
              dense: true,
              title: const Text('Net player position after credits'),
              trailing: PointsBalanceText(
                value:
                    (moneyTotals ?? state.monetaryTotalsByCurrency)[currency]!
                        .entries
                        .where(
                          (entry) =>
                              entry.key != '_unallocated' &&
                              entry.key != '_departed_settlements',
                        )
                        .fold<int>(0, (sum, entry) => sum + entry.value),
                currencyCode: currency,
                minorUnits: true,
              ),
            ),
          ],
        ],
      ],
    );
  }
}
