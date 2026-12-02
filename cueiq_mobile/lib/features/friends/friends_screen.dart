import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';

class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
        children: [
          Text('Friends are not available yet.', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text(
            'Friend requests, challenges, and activity will be added later. This screen does not show sample people.',
          ),
          const SizedBox(height: 16),
          for (final section in const ['Friends', 'Requests', 'Challenges', 'Activity'])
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