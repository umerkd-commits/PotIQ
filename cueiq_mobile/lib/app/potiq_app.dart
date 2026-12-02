import 'package:material_ui/material_ui.dart';

import '../core/theme/potiq_theme.dart';
import '../features/authentication/auth_repository.dart';
import '../features/authentication/presentation/setup_required_screen.dart';
import '../features/authentication/presentation/sign_in_screen.dart';
import '../features/shell/player_shell.dart';

class PotiqApp extends StatelessWidget {
  const PotiqApp({
    super.key,
    required this.authRepository,
    this.startupMessage,
  });

  final AuthRepository? authRepository;
  final String? startupMessage;

  @override
  Widget build(BuildContext context) {
    final repository = authRepository;
    return MaterialApp(
      title: 'PotIQ',
      theme: PotiqTheme.dark(),
      home: repository == null
          ? SetupRequiredScreen(
              message:
                  startupMessage ??
                  'Supabase is not configured for this build.',
            )
          : _SessionHost(repository: repository),
    );
  }
}

class _SessionHost extends StatelessWidget {
  const _SessionHost({required this.repository});

  final AuthRepository repository;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<PlayerAccount?>(
      initialData: repository.currentAccount,
      stream: repository.accountChanges,
      builder: (context, snapshot) {
        final account = snapshot.data;
        if (account == null) {
          return SignInScreen(
            key: const ValueKey('signed-out'),
            repository: repository,
          );
        }
        return PlayerShell(
          key: ValueKey(account.id),
          account: account,
          repository: repository,
        );
      },
    );
  }
}
