import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';

class FriendsScreen extends StatelessWidget {
  const FriendsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Friends')),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            const Text(
              'Play with friends, send challenges\nand follow their progress.',
              style: TextStyle(color: PotiqColors.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 17),
            for (final item in const [
              ('Friends', Icons.people_alt_outlined),
              ('Requests', Icons.mail_outline_rounded),
              ('Challenges', Icons.close_rounded),
              ('Activity', Icons.monitor_heart_outlined),
            ])
              Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 15,
                    vertical: 5,
                  ),
                  leading: Icon(item.$2, color: PotiqColors.emerald, size: 24),
                  title: Text(
                    item.$1,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 15),
                  ),
                  subtitle: const Text('Not available yet.'),
                  trailing: const Icon(
                    Icons.lock_outline_rounded,
                    color: PotiqColors.textDisabled,
                    size: 20,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
