import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import '../authentication/auth_repository.dart';
import '../authentication/auth_validators.dart';
import '../account_deletion/account_deletion_repository.dart';
import '../account_deletion/account_deletion_request_screen.dart';
import '../account_deletion/local_account_data_purger.dart';
import '../friends/friends_repository.dart';
import '../friends/privacy_settings_screen.dart';
import '../achievements/domain/achievement_engine.dart';
import '../achievements/presentation/profile_badge_showcase.dart';
import '../subscriptions/domain/premium_entitlement.dart';
import '../subscriptions/data/free_trial_repository.dart';
import '../subscriptions/domain/subscription_rewards.dart';
import '../subscriptions/premium_screen.dart';
import '../subscriptions/presentation/subscription_rewards_screen.dart';
import 'avatar_selection_sheet.dart';
import 'player_avatar.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.account,
    required this.onSignOut,
    this.accountDeletionRepository,
    this.localAccountDataPurger,
    this.premiumRepository,
    this.subscriptionRewardsRepository,
    this.friendsRepository,
    this.onUpdateProfile,
    this.onUpdateAvatar,
    this.premiumTrialExpiresAt,
    this.onOpenAchievements,
    this.loadEarnedAchievements,
    this.claimAccountTrial,
  });

  final PlayerAccount account;
  final Future<void> Function() onSignOut;
  final AccountDeletionRepository? accountDeletionRepository;
  final LocalAccountDataPurger? localAccountDataPurger;
  final PremiumSubscriptionRepository? premiumRepository;
  final SubscriptionRewardsRepository? subscriptionRewardsRepository;
  final FriendsRepository? friendsRepository;
  final Future<AuthResult> Function({
    required String displayName,
    required String username,
  })?
  onUpdateProfile;
  final Future<AuthResult> Function({required String avatarId})? onUpdateAvatar;
  final DateTime? premiumTrialExpiresAt;
  final Future<void> Function()? onOpenAchievements;
  final Future<AchievementEvaluation> Function()? loadEarnedAchievements;
  final Future<FreeTrialClaim> Function()? claimAccountTrial;

  static const signOutKey = Key('profile-sign-out');

  @override
  Widget build(BuildContext context) {
    final username = account.username.isEmpty ? 'Not set' : account.username;
    final identityRepository = switch (friendsRepository) {
      FriendsIdentityRepository repository => repository,
      _ => null,
    };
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
                child: PlayerAvatar(avatarId: account.avatarId, size: 88),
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
            if (onUpdateAvatar != null) ...[
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.center,
                child: TextButton.icon(
                  key: const Key('profile-change-avatar'),
                  onPressed: () => _changeAvatar(context),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Change avatar'),
                ),
              ),
            ],
            const SizedBox(height: 3),
            Center(
              child: Text(
                username == 'Not set' ? '' : '@$username',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
            if (identityRepository != null) ...[
              const SizedBox(height: 14),
              _ProfilePotIQIdCard(
                loadIdentity: identityRepository.loadCurrentProfile,
              ),
            ],
            if (onOpenAchievements != null &&
                loadEarnedAchievements != null) ...[
              const SizedBox(height: 14),
              ProfileBadgeShowcase(
                accountId: account.id,
                loadEarnedAchievements: loadEarnedAchievements!,
                onOpenAchievements: onOpenAchievements!,
              ),
            ],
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
            if (onUpdateProfile != null) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                key: const Key('profile-edit'),
                onPressed: () => _editProfile(context),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Edit profile'),
              ),
            ],
            const SizedBox(height: 16),
            Card(
              child: ListTile(
                key: const Key('profile-premium'),
                leading: const Icon(
                  Icons.workspace_premium_outlined,
                  color: PotiqColors.emerald,
                ),
                title: const Text('PotIQ Premium'),
                subtitle: Text(
                  premiumTrialExpiresAt == null
                      ? 'View subscription and Premium options'
                      : 'Premium trial · ${_trialDaysRemaining(premiumTrialExpiresAt!)} days remaining',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PremiumScreen(
                      repository:
                          premiumRepository ??
                          const UnavailablePremiumSubscriptionRepository(),
                    ),
                  ),
                ),
              ),
            ),
            if (onOpenAchievements != null) ...[
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  key: const Key('profile-achievements'),
                  leading: const Icon(
                    Icons.workspace_premium_outlined,
                    color: PotiqColors.emerald,
                  ),
                  title: const Text('Achievements'),
                  subtitle: const Text('Earned badges from your match history'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOpenAchievements,
                ),
              ),
            ],
            if (subscriptionRewardsRepository != null) ...[
              const SizedBox(height: 8),
              Card(
                child: ListTile(
                  key: const Key('profile-subscription-rewards'),
                  leading: const Icon(
                    Icons.card_giftcard_outlined,
                    color: PotiqColors.emerald,
                  ),
                  title: const Text('Referrals & rewards'),
                  subtitle: const Text(
                    'Invite friends, enter a code and view verified credits',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SubscriptionRewardsScreen(
                        repository: subscriptionRewardsRepository!,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                key: const Key('profile-privacy'),
                leading: const Icon(Icons.shield_outlined),
                title: const Text('Privacy controls'),
                subtitle: const Text('Manage who can see your information'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        PrivacySettingsScreen(repository: friendsRepository),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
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
            TextButton.icon(
              key: const Key('profile-delete-account'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => AccountDeletionRequestScreen(
                    repository: accountDeletionRepository,
                    localDataPurger: localAccountDataPurger,
                    accountId: account.id,
                  ),
                ),
              ),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Request account deletion'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editProfile(BuildContext context) async {
    final update = onUpdateProfile;
    if (update == null) return;
    final changed = await showDialog<bool>(
      context: context,
      builder: (_) => _EditProfileDialog(account: account, onSave: update),
    );
    if (changed == true && context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profile updated.')));
    }
  }

  Future<void> _changeAvatar(BuildContext context) async {
    final update = onUpdateAvatar;
    if (update == null) return;
    final selectedId = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AvatarSelectionSheet(currentAvatarId: account.avatarId),
    );
    if (selectedId == null || selectedId == account.avatarId || !context.mounted) {
      return;
    }
    final result = await update(avatarId: selectedId);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isSuccess ? 'Avatar updated.' : result.message ?? 'Avatar could not be saved.',
        ),
      ),
    );
  }
}

class _ProfilePotIQIdCard extends StatefulWidget {
  const _ProfilePotIQIdCard({required this.loadIdentity});

  final Future<FriendProfile?> Function() loadIdentity;

  @override
  State<_ProfilePotIQIdCard> createState() => _ProfilePotIQIdCardState();
}

class _ProfilePotIQIdCardState extends State<_ProfilePotIQIdCard> {
  late final Future<FriendProfile?> _identity = widget.loadIdentity();

  Future<void> _copy(BuildContext context, String text, String message) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<FriendProfile?>(
    future: _identity,
    builder: (context, snapshot) {
      final profile = snapshot.data;
      final potiqId = profile?.potiqId.trim() ?? '';
      if (snapshot.connectionState != ConnectionState.done || potiqId.isEmpty) {
        return const SizedBox.shrink();
      }
      return Card(
        key: const Key('profile-potiq-id-card'),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 13, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.badge_outlined,
                    color: PotiqColors.emerald,
                    size: 20,
                  ),
                  const SizedBox(width: 9),
                  Text(
                    'Your PotIQ ID',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ],
              ),
              const SizedBox(height: 5),
              SelectableText(
                potiqId,
                key: const Key('profile-potiq-id-value'),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: PotiqColors.textPrimary,
                  fontWeight: FontWeight.w700,
                  letterSpacing: .4,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Share this ID so friends can find you.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: PotiqColors.textSecondary),
              ),
              const SizedBox(height: 5),
              Wrap(
                spacing: 8,
                runSpacing: 2,
                children: [
                  TextButton.icon(
                    key: const Key('profile-copy-potiq-id'),
                    onPressed: () => _copy(context, potiqId, 'PotIQ ID copied'),
                    icon: const Icon(Icons.copy_rounded, size: 17),
                    label: const Text('Copy ID'),
                  ),
                  TextButton.icon(
                    key: const Key('profile-share-potiq-id'),
                    onPressed: () => _copy(
                      context,
                      'Find me on PotIQ: $potiqId',
                      'PotIQ share message copied',
                    ),
                    icon: const Icon(Icons.ios_share_rounded, size: 17),
                    label: const Text('Copy share message'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _EditProfileDialog extends StatefulWidget {
  const _EditProfileDialog({required this.account, required this.onSave});

  final PlayerAccount account;
  final Future<AuthResult> Function({
    required String displayName,
    required String username,
  })
  onSave;

  @override
  State<_EditProfileDialog> createState() => _EditProfileDialogState();
}

class _EditProfileDialogState extends State<_EditProfileDialog> {
  final _form = GlobalKey<FormState>();
  late final _displayName = TextEditingController(
    text: widget.account.displayName,
  );
  late final _username = TextEditingController(text: widget.account.username);
  var _saving = false;
  String? _error;

  @override
  void dispose() {
    _displayName.dispose();
    _username.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.onSave(
      displayName: _displayName.text,
      username: _username.text,
    );
    if (!mounted) return;
    if (result.isSuccess) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _saving = false;
      _error = result.message ?? 'Profile could not be updated.';
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit profile'),
    content: Form(
      key: _form,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextFormField(
            key: const Key('profile-edit-display-name'),
            controller: _displayName,
            enabled: !_saving,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Display name'),
            validator: AuthValidators.displayName,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('profile-edit-username'),
            controller: _username,
            enabled: !_saving,
            autocorrect: false,
            decoration: const InputDecoration(labelText: 'Username'),
            validator: AuthValidators.username,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context, false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const Key('profile-edit-save'),
        onPressed: _saving ? null : _save,
        child: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Text('Save changes'),
      ),
    ],
  );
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

int _trialDaysRemaining(DateTime expiresAt) {
  final remaining = expiresAt.difference(DateTime.now());
  return remaining.isNegative
      ? 0
      : (remaining.inSeconds / Duration.secondsPerDay).ceil();
}
