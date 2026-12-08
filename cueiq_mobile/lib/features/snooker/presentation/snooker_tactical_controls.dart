import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';

/// Scorer controls for marking a newly laid snooker and recording an escape
/// without a pot. Legal pots use the ordinary pot controls and keep the visit.
class SnookerTacticalControls extends StatelessWidget {
  const SnookerTacticalControls({
    super.key,
    required this.snookered,
    required this.locked,
    required this.onMarkSnookered,
    required this.onSuccessfulEscape,
    required this.onFailedEscape,
    this.keyPrefix = 'snooker',
  });

  final bool snookered;
  final bool locked;
  final VoidCallback onMarkSnookered;
  final VoidCallback onSuccessfulEscape;
  final VoidCallback onFailedEscape;
  final String keyPrefix;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                snookered
                    ? Icons.lock_outline_rounded
                    : Icons.lock_open_rounded,
                color: snookered
                    ? PotiqColors.warning
                    : PotiqColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                snookered ? 'Snookered' : 'Table status',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              if (snookered) ...[
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Escape result', textAlign: TextAlign.end),
                ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          if (snookered)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      key: ValueKey('$keyPrefix-successful-escape'),
                      onPressed: locked ? null : onSuccessfulEscape,
                      icon: const Icon(Icons.check_circle_outline_rounded),
                      label: const Text('Escape · no pot'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PotiqColors.emerald,
                      ),
                    ),
                    OutlinedButton.icon(
                      key: ValueKey('$keyPrefix-failed-escape'),
                      onPressed: locked ? null : onFailedEscape,
                      icon: const Icon(Icons.gavel_rounded),
                      label: const Text('Failed Escape · foul'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PotiqColors.danger,
                      ),
                    ),
                  ],
                ),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'A legal pot is recorded with the normal ball control and keeps the visit.',
                    style: TextStyle(color: PotiqColors.textSecondary),
                  ),
                ),
              ],
            )
          else
            OutlinedButton.icon(
              key: ValueKey('$keyPrefix-mark-snookered'),
              onPressed: locked ? null : onMarkSnookered,
              icon: const Icon(Icons.lock_outline_rounded),
              label: const Text('Snookered'),
            ),
        ],
      ),
    ),
  );
}
