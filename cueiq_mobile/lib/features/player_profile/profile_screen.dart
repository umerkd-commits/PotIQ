import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.onSignOut,
  });

  final PlayerAccount account;
  final Future<void> Function() onSignOut;

  static const signOutKey = Key('profile-sign-out');

  @override
  Widget build(BuildContext context) {
    final username = account.username.isEmpty ? 'Not set' : account.username;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Center(
            child: CircleAvatar(
              radius: 40,
              backgroundColor: PotiqColors.emeraldSoft,
              foregroundColor: PotiqColors.emerald,
              child: Text(
                account.initials,
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  color: PotiqColors.emerald,
                  fontSize: 28,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Center(
            child: Text(
              'Photo upload is not available until storage is configured.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ),
          const SizedBox(height: 24),
          _Field(label: 'Display name', value: account.displayName),
          _Field(label: 'Username', value: username),
          _Field(label: 'Email', value: account.email),
          const SizedBox(height: 24),
          OutlinedButton(
            key: signOutKey,
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (context) {
                  return AlertDialog(
                    backgroundColor: PotiqColors.surface,
                    title: const Text('Log out'),
                    content: const Text('Log out of PotIQ on this device?'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        child: const Text('Cancel'),
                      ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(true),
                        child: const Text('Log out'),
                      ),
                    ],
                  );
                },
              );
              if (confirmed == true) {
                await onSignOut();
              }
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: PotiqColors.danger,
              side: const BorderSide(color: PotiqColors.danger),
              minimumSize: const Size.fromHeight(52),
            ),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Text(value, style: Theme.of(context).textTheme.titleMedium),
        ],
      ),
    );
  }
}
