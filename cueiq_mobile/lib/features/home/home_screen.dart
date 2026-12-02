import 'package:material_ui/material_ui.dart';

import '../authentication/auth_repository.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.account});

  final PlayerAccount account;

  @override
  Widget build(BuildContext context) {
    final name = account.displayName.isEmpty ? 'player' : account.displayName;
    return Scaffold(
      appBar: AppBar(title: const Text('PotIQ')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Hello, $name', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            'Your player home. Scoring, clubs, and tournaments are later milestones.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 24),
          Text('Cue sports', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const _SportCard(
            title: 'Snooker',
            detail: 'Standard, doubles, century, points, shootout, and shootout v2.',
          ),
          const SizedBox(height: 8),
          const _SportCard(
            title: 'American 8-ball',
            detail: 'Separate scoring engine. Not available in this milestone.',
          ),
          const SizedBox(height: 8),
          const _SportCard(
            title: 'American 9-ball',
            detail: 'Separate scoring engine. Not available in this milestone.',
          ),
          const SizedBox(height: 24),
          Text('Matches', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No matches yet. Live scoring is not part of this milestone.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SportCard extends StatelessWidget {
  const _SportCard({required this.title, required this.detail});

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(detail, style: Theme.of(context).textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}
