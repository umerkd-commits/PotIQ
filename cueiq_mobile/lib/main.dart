import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app/potiq_app.dart';
import 'core/config/supabase_config.dart';
import 'features/authentication/auth_callback.dart';
import 'features/authentication/auth_repository.dart';
import 'features/authentication/supabase_auth_repository.dart';
import 'features/doubles/data/doubles_repository.dart';
import 'features/doubles/data/doubles_store.dart';
import 'features/doubles/data/supabase_doubles_repository.dart';
import 'features/snooker/data/local_first_match_repository.dart';
import 'features/snooker/data/local_match_store.dart';
import 'features/snooker/data/match_repository.dart';
import 'features/snooker/data/supabase_match_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = SupabaseConfig.fromEnvironment();
  AuthRepository? repository;
  MatchRepository? matches;
  DoublesRepository? doubles;
  String? startupMessage = config.configurationError;

  if (config.isConfigured) {
    try {
      final supabase = await Supabase.initialize(
        url: config.url,
        publishableKey: config.anonKey,
        authOptions: const FlutterAuthClientOptions(
          detectSessionInUriPredicate: isPotiqAuthCallback,
        ),
      );
      repository = SupabaseAuthRepository(supabase.client);
      final documents = await getApplicationDocumentsDirectory();
      final root = '${documents.path}/potiq';
      matches = LocalFirstMatchRepository(
        remote: SupabaseMatchRepository(supabase.client),
        store: LocalMatchStore(root: Directory(root)),
      );
      doubles = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('$root/doubles-v1')),
        v2: DoublesStore(root: Directory('$root/doubles-v2')),
        remote: SupabaseDoublesRepository(supabase.client),
      );
      startupMessage = null;
    } catch (_) {
      repository = null;
      startupMessage =
          'PotIQ could not start the account service. Check SUPABASE_URL and the anon key, then try again.';
    }
  }

  runApp(
    PotiqApp(
      authRepository: repository,
      matchRepository: matches,
      doublesRepository: doubles,
      startupMessage: startupMessage,
    ),
  );
}
