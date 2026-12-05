import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';

class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  var _category = 'Snooker';

  static const _categories = [
    'Snooker',
    'Pool',
    'Club',
    'City',
    'Country',
    'Worldwide',
  ];

  List<String> get _lockedRows => switch (_category) {
    'Snooker' => const ['Standard Snooker', 'Snooker summary'],
    'Pool' => const ['Pool summary'],
    _ => [_category],
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rankings')),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text('Leaderboards', style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 15),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final category in _categories) ...[
                    ChoiceChip(
                      label: Text(category),
                      selected: _category == category,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = category),
                    ),
                    const SizedBox(width: 7),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 17),
            Card(
              child: Column(
                children: [
                  for (var index = 0; index < _lockedRows.length; index++) ...[
                    if (index > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: const Icon(
                        Icons.bar_chart_rounded,
                        color: PotiqColors.emerald,
                      ),
                      title: Text(_lockedRows[index]),
                      subtitle: const Text('Not available yet.'),
                      trailing: const Icon(
                        Icons.lock_outline_rounded,
                        color: PotiqColors.textDisabled,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
