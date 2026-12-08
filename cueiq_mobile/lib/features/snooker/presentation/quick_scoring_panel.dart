import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';

/// Numerical-only scoreboard shared by Standard Snooker and Doubles Quick
/// Scoring. It has no concept of visits, balls, reds, or turn transitions.
class QuickScoringPanel extends StatefulWidget {
  const QuickScoringPanel({
    super.key,
    required this.names,
    required this.scores,
    required this.onAddPoints,
    required this.onFoul,
    required this.onUndo,
    required this.onEndFrame,
    this.canUndo = true,
    this.locked = false,
  }) : assert(names.length == 2),
       assert(scores.length == 2);

  final List<String> names;
  final List<int> scores;
  final void Function(int side, int points) onAddPoints;
  final void Function(int offenderSide, int points) onFoul;
  final VoidCallback onUndo;
  final VoidCallback onEndFrame;
  final bool canUndo;
  final bool locked;

  @override
  State<QuickScoringPanel> createState() => _QuickScoringPanelState();
}

class _QuickScoringPanelState extends State<QuickScoringPanel> {
  int _selectedSide = 0;
  String _entry = '';

  @override
  Widget build(BuildContext context) {
    final lead = widget.scores[0] - widget.scores[1];
    final leadLabel = lead == 0
        ? 'Scores Level'
        : '${widget.names[lead > 0 ? 0 : 1]} leading by ${lead.abs()} ${lead.abs() == 1 ? 'point' : 'points'}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'PotIQ',
                    style: TextStyle(
                      color: PotiqColors.emerald,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  'QUICK SCORING',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: PotiqColors.textSecondary,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                for (var side = 0; side < 2; side++) ...[
                  if (side > 0) const SizedBox(width: 10),
                  Expanded(child: _playerCard(side)),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Add points to ${widget.names[_selectedSide]}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                _entry.isEmpty ? '0' : _entry,
                key: const Key('quick-score-entry'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            GridView.count(
              crossAxisCount: 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 3.4,
              children: [
                for (final key in const [
                  '1',
                  '2',
                  '3',
                  '4',
                  '5',
                  '6',
                  '7',
                  '8',
                  '9',
                  'C',
                  '0',
                  '⌫',
                ])
                  FilledButton.tonal(
                    key: Key('quick-key-$key'),
                    onPressed: widget.locked ? null : () => _pressKey(key),
                    child: key == '⌫'
                        ? const Icon(Icons.backspace_outlined)
                        : Text(key, style: const TextStyle(fontSize: 20)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('quick-add-points'),
              onPressed:
                  widget.locked ||
                      int.tryParse(_entry) == null ||
                      int.parse(_entry) <= 0
                  ? null
                  : () {
                      widget.onAddPoints(_selectedSide, int.parse(_entry));
                      setState(() => _entry = '');
                    },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add points'),
            ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final value in const [4, 5, 6, 7])
                  OutlinedButton(
                    key: Key('quick-foul-$value'),
                    onPressed: widget.locked
                        ? null
                        : () => widget.onFoul(_selectedSide, value),
                    child: Text('Foul $value'),
                  ),
                OutlinedButton(
                  key: const Key('quick-foul-custom'),
                  onPressed: widget.locked ? null : _customFoul,
                  child: const Text('Custom foul'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              leadLabel,
              key: const Key('quick-score-lead'),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                color: lead == 0
                    ? PotiqColors.textSecondary
                    : PotiqColors.emerald,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  key: const Key('quick-undo'),
                  onPressed: widget.locked || !widget.canUndo
                      ? null
                      : widget.onUndo,
                  icon: const Icon(Icons.undo_rounded),
                  label: const Text('Undo'),
                ),
                const Spacer(),
                FilledButton.tonal(
                  key: const Key('quick-end-frame'),
                  onPressed: widget.locked ? null : widget.onEndFrame,
                  child: const Text('End frame'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _playerCard(int side) {
    final selected = _selectedSide == side;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: Key('quick-select-side-$side'),
        borderRadius: BorderRadius.circular(18),
        onTap: widget.locked
            ? null
            : () => setState(() => _selectedSide = side),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 15),
          decoration: BoxDecoration(
            color: selected
                ? PotiqColors.emerald.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: selected ? PotiqColors.emerald : PotiqColors.borderSubtle,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(widget.names[side], textAlign: TextAlign.center),
              const SizedBox(height: 3),
              Text(
                '${widget.scores[side]}',
                key: Key('quick-score-$side'),
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                  color: selected ? PotiqColors.emerald : null,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(selected ? 'Selected' : 'Tap to select'),
            ],
          ),
        ),
      ),
    );
  }

  void _pressKey(String key) {
    setState(() {
      if (key == 'C') {
        _entry = '';
      } else if (key == '⌫') {
        if (_entry.isNotEmpty) _entry = _entry.substring(0, _entry.length - 1);
      } else {
        final candidate = int.tryParse('$_entry$key');
        if (candidate != null) _entry = '$_entry$key';
      }
    });
  }

  Future<void> _customFoul() async {
    final controller = TextEditingController();
    final points = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Foul by ${widget.names[_selectedSide]}'),
        content: TextField(
          key: const Key('quick-custom-foul-input'),
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Foul points (4–7)',
            helperText: 'Awarded to the opposing player or team.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final value = int.tryParse(controller.text.trim());
              if (value != null && value >= 4 && value <= 7) {
                Navigator.pop(context, value);
              }
            },
            child: const Text('Confirm foul'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (points != null && mounted) widget.onFoul(_selectedSide, points);
  }
}
