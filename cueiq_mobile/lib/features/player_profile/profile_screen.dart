import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_logo.dart';
import '../../core/widgets/potiq_page_background.dart';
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
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
          children: [
            Text('Your account', style: Theme.of(context).textTheme.bodyLarge),
            const SizedBox(height: 18),
            Center(
              child: Container(
                width: 96,
                height: 96,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: PotiqColors.emerald, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: PotiqColors.emerald.withValues(alpha: .16),
                      blurRadius: 22,
                    ),
                  ],
                ),
                child: const ClipOval(child: PotiqLogo(size: 88)),
              ),
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                account.displayName,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            const SizedBox(height: 3),
            Center(
              child: Text(
                username == 'Not set' ? '' : '@$username',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 20),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  _AccountRow(
                    icon: Icons.mail_outline_rounded,
                    label: 'Email',
                    value: account.email,
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  _AccountRow(
                    icon: Icons.person_outline_rounded,
                    label: 'Display name',
                    value: account.displayName,
                  ),
                  const Divider(height: 1, indent: 18, endIndent: 18),
                  _AccountRow(
                    icon: Icons.alternate_email_rounded,
                    label: 'Username',
                    value: username,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.logout_rounded, size: 19),
                  SizedBox(width: 8),
                  Text('Log out'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 15, vertical: 3),
      leading: Icon(icon, color: PotiqColors.textPrimary),
      title: Text(label, style: Theme.of(context).textTheme.bodySmall),
      subtitle: Text(
        value,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: PotiqColors.textPrimary),
      ),
    );
  }
}
