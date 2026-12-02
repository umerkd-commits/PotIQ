import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/potiq_app.dart';
import 'core/config/supabase_config.dart';
import 'features/authentication/auth_repository.dart';
import 'features/authentication/supabase_auth_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = SupabaseConfig.fromEnvironment();
  AuthRepository? repository;
  String? startupMessage = config.configurationError;

  if (config.isConfigured) {
    try {
      final supabase = await Supabase.initialize(
        url: config.url,
        publishableKey: config.anonKey,
      );
      repository = SupabaseAuthRepository(supabase.client);
      startupMessage = null;
    } catch (_) {
      repository = null;
      startupMessage =
          'PotIQ could not start the account service. Check SUPABASE_URL and the anon key, then try again.';
    }
  }

  runApp(
    PotiqApp(authRepository: repository, startupMessage: startupMessage),
  );
}
