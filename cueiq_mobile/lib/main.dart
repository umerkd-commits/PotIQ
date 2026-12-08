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
import 'features/points/data/points_store.dart';
import 'features/century/data/century_store.dart';
import 'features/team_century/data/team_century_store.dart';
import 'features/shootout/data/shootout_store.dart';
import 'features/friends/friends_repository.dart';
import 'features/friends/supabase_friends_repository.dart';
import 'features/live_match/live_match_realtime.dart';
import 'features/live_match/live_match_repository.dart';
import 'features/account_deletion/account_deletion_repository.dart';
import 'features/account_deletion/supabase_account_deletion_repository.dart';
import 'features/subscriptions/data/supabase_premium_subscription_repository.dart';
import 'features/subscriptions/data/supabase_subscription_rewards_repository.dart';
import 'features/subscriptions/domain/subscription_rewards.dart';
import 'features/subscriptions/data/free_trial_repository.dart';
import 'features/statistics/rankings_repository.dart';
import 'features/account_deletion/local_account_data_purger.dart';
import 'features/match_archive/match_archive_sync_coordinator.dart';
import 'features/match_archive/personal_match_archive_repository.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = SupabaseConfig.fromEnvironment();
  AuthRepository? repository;
  MatchRepository? matches;
  DoublesRepository? doubles;
  PointsMatchStore? pointsStore;
  CenturyStore? centuryStore;
  TeamCenturyStore? teamCenturyStore;
  ShootoutStore? shootoutStore;
  FriendsRepository? friendsRepository;
  LiveMatchRepository? liveMatches;
  LiveMatchRealtime? liveMatchRealtime;
  AccountDeletionRepository? accountDeletionRepository;
  SupabasePremiumSubscriptionRepository? premiumRepository;
  SubscriptionRewardsRepository? subscriptionRewardsRepository;
  FreeTrialRepository? freeTrialRepository;
  RankingsRepository? rankingsRepository;
  MatchArchiveSyncCoordinator? matchArchiveSync;
  LocalAccountDataPurger? localAccountDataPurger;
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
      localAccountDataPurger = LocalAccountDataPurger(root: Directory(root));
      final archiveRepository = SupabasePersonalMatchArchiveRepository(
        supabase.client,
      );
      Future<void> syncArchive(
        String mode,
        String matchId,
        Map<String, Object?> payload,
      ) async {
        await archiveRepository.syncSnapshot(
          gameMode: mode,
          matchId: matchId,
          payload: payload,
        );
      }

      final standardStore = LocalMatchStore(
        root: Directory(root),
        archiveSync: syncArchive,
      );
      final doublesV1Store = DoublesStore(
        root: Directory('$root/doubles-v1'),
        archiveSync: syncArchive,
      );
      final doublesV2Store = DoublesStore(
        root: Directory('$root/doubles-v2'),
        archiveSync: syncArchive,
      );
      pointsStore = PointsMatchStore(
        root: Directory('$root/points'),
        archiveSync: syncArchive,
      );
      centuryStore = CenturyStore(
        root: Directory('$root/century'),
        archiveSync: syncArchive,
      );
      teamCenturyStore = TeamCenturyStore(
        root: Directory('$root/team-century'),
        archiveSync: syncArchive,
      );
      shootoutStore = ShootoutStore(
        root: Directory('$root/shootout'),
        archiveSync: syncArchive,
      );
      matches = LocalFirstMatchRepository(
        remote: SupabaseMatchRepository(supabase.client),
        store: standardStore,
      );
      doubles = LocalDoublesRepository(
        v1: doublesV1Store,
        v2: doublesV2Store,
        remote: SupabaseDoublesRepository(supabase.client),
      );
      matchArchiveSync = MatchArchiveSyncCoordinator(
        repository: archiveRepository,
        standard: standardStore,
        doublesV1: doublesV1Store,
        doublesV2: doublesV2Store,
        points: pointsStore,
        century: centuryStore,
        teamCentury: teamCenturyStore,
        shootout: shootoutStore,
      );
      friendsRepository = SupabaseFriendsRepository(supabase.client);
      liveMatches = LiveMatchRepository(
        SupabaseLiveMatchTransport(supabase.client),
      );
      liveMatchRealtime = LiveMatchRealtime(
        client: supabase.client,
        matches: liveMatches,
      );
      accountDeletionRepository = SupabaseAccountDeletionRepository(
        SupabaseAccountDeletionTransport(supabase.client),
      );
      premiumRepository = SupabasePremiumSubscriptionRepository(
        supabase.client,
      );
      subscriptionRewardsRepository = SupabaseSubscriptionRewardsRepository(
        supabase.client,
      );
      freeTrialRepository = FreeTrialRepository(supabase.client);
      rankingsRepository = SupabaseRankingsRepository(supabase.client);
      startupMessage = null;
    } catch (_) {
      repository = null;
      startupMessage = 'PotIQ could not start the account service. Check SUPABASE_URL and the anon key, then try again.';
    }
  }

  runApp(
    PotiqApp(
      authRepository: repository,
      matchRepository: matches,
      doublesRepository: doubles,
      pointsStore: pointsStore,
      centuryStore: centuryStore,
      teamCenturyStore: teamCenturyStore,
      shootoutStore: shootoutStore,
      friendsRepository: friendsRepository,
      liveMatches: liveMatches,
      liveMatchRealtime: liveMatchRealtime,
      accountDeletionRepository: accountDeletionRepository,
      premiumRepository: premiumRepository,
      subscriptionRewardsRepository: subscriptionRewardsRepository,
      freeTrialRepository: freeTrialRepository,
      rankingsRepository: rankingsRepository,
      matchArchiveSync: matchArchiveSync,
      localAccountDataPurger: localAccountDataPurger,
      startupMessage: startupMessage,
    ),
  );
}
