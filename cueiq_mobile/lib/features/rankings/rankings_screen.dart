import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';

class RankingsScreen extends StatelessWidget {
  const RankingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Rankings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('Rankings are not available yet.', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Leaderboards will be added after more than one game mode can be scored. No ratings are shown until then.',
          ),
          const SizedBox(height: 16),
          for (final section in const [
            'Standard Snooker',
            'Snooker summary',
            'Pool summary',
            'Club',
            'City',
            'Country',
            'Worldwide',
          ])
            Card(
              child: ListTile(
                title: Text(section),
                subtitle: const Text('Not available yet.'),
                trailing: const Icon(Icons.lock_outline, color: PotiqColors.textDisabled),
              ),
            ),
        ],
      ),
    );
  }
}
