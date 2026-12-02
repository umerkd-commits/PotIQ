import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';

class SetupRequiredScreen extends StatelessWidget {
  const SetupRequiredScreen({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const SizedBox(height: 32),
            Text('PotIQ', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              'Player accounts need a Supabase project before sign-in can run.',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: PotiqColors.textSecondary,
              ),
            ),
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(message, style: Theme.of(context).textTheme.bodyLarge),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Copy env.example.json to env.json and fill in the project URL and anon key. Leave the service-role key out of the app and out of Git.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}
