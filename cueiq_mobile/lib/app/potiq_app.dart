import 'package:material_ui/material_ui.dart';

import '../core/theme/potiq_theme.dart';
import '../features/authentication/auth_repository.dart';
import '../features/authentication/presentation/setup_required_screen.dart';
import '../features/authentication/presentation/sign_in_screen.dart';
import '../features/authentication/presentation/password_recovery_screen.dart';
import '../features/shell/player_shell.dart';
import '../features/doubles/data/doubles_repository.dart';
import '../features/snooker/data/match_repository.dart';
import '../features/snooker/data/memory_match_repository.dart';
import '../features/points/data/points_store.dart';
import '../features/century/data/century_store.dart';
import '../features/team_century/data/team_century_store.dart';
import '../features/shootout/data/shootout_store.dart';
import '../features/friends/friends_repository.dart';
import '../features/live_match/live_match_realtime.dart';
import '../features/live_match/live_match_repository.dart';
import '../features/account_deletion/account_deletion_repository.dart';
import '../features/subscriptions/domain/premium_entitlement.dart';
import '../features/subscriptions/data/free_trial_repository.dart';
import '../features/subscriptions/domain/subscription_rewards.dart';
import '../features/statistics/rankings_repository.dart';
import '../features/match_archive/match_archive_sync_coordinator.dart';
import '../features/account_deletion/local_account_data_purger.dart';

class PotiqApp extends StatelessWidget {
  const PotiqApp({
    super.key,
    required this.authRepository,
    this.matchRepository,
    this.doublesRepository,
    this.pointsStore,
    this.centuryStore,
    this.teamCenturyStore,
    this.shootoutStore,
    this.friendsRepository,
    this.liveMatches,
    this.liveMatchRealtime,
    this.accountDeletionRepository,
    this.premiumRepository,
    this.freeTrialRepository,
    this.subscriptionRewardsRepository,
    this.rankingsRepository,
    this.matchArchiveSync,
    this.localAccountDataPurger,
    this.startupMessage,
  });

  final AuthRepository? authRepository;
  final MatchRepository? matchRepository;
  final DoublesRepository? doublesRepository;
  final PointsMatchStore? pointsStore;
  final CenturyRepository? centuryStore;
  final TeamCenturyRepository? teamCenturyStore;
  final ShootoutStore? shootoutStore;
  final FriendsRepository? friendsRepository;
  final LiveMatchRepository? liveMatches;
  final LiveMatchRealtime? liveMatchRealtime;
  final AccountDeletionRepository? accountDeletionRepository;
  final PremiumSubscriptionRepository? premiumRepository;
  final FreeTrialRepository? freeTrialRepository;
  final SubscriptionRewardsRepository? subscriptionRewardsRepository;
  final RankingsRepository? rankingsRepository;
  final MatchArchiveSyncCoordinator? matchArchiveSync;
  final LocalAccountDataPurger? localAccountDataPurger;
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
          : _SessionHost(
              repository: repository,
              matches: matchRepository ?? MemoryMatchRepository(),
              doubles: doublesRepository ?? MemoryDoublesRepository(),
              pointsStore: pointsStore,
              centuryStore: centuryStore,
              teamCenturyStore: teamCenturyStore,
              shootoutStore: shootoutStore,
              friendsRepository: friendsRepository,
              liveMatches: liveMatches,
              liveMatchRealtime: liveMatchRealtime,
              accountDeletionRepository: accountDeletionRepository,
              premiumRepository: premiumRepository,
              freeTrialRepository: freeTrialRepository,
              subscriptionRewardsRepository: subscriptionRewardsRepository,
              rankingsRepository: rankingsRepository,
              matchArchiveSync: matchArchiveSync,
              localAccountDataPurger: localAccountDataPurger,
            ),
    );
  }
}

class _SessionHost extends StatelessWidget {
  const _SessionHost({
    required this.repository,
    required this.matches,
    required this.doubles,
    this.pointsStore,
    this.centuryStore,
    this.teamCenturyStore,
    this.shootoutStore,
    this.friendsRepository,
    this.liveMatches,
    this.liveMatchRealtime,
    this.accountDeletionRepository,
    this.premiumRepository,
    this.freeTrialRepository,
    this.subscriptionRewardsRepository,
    this.rankingsRepository,
    this.matchArchiveSync,
    this.localAccountDataPurger,
  });

  final AuthRepository repository;
  final MatchRepository matches;
  final DoublesRepository doubles;
  final PointsMatchStore? pointsStore;
  final CenturyRepository? centuryStore;
  final TeamCenturyRepository? teamCenturyStore;
  final ShootoutStore? shootoutStore;
  final FriendsRepository? friendsRepository;
  final LiveMatchRepository? liveMatches;
  final LiveMatchRealtime? liveMatchRealtime;
  final AccountDeletionRepository? accountDeletionRepository;
  final PremiumSubscriptionRepository? premiumRepository;
  final FreeTrialRepository? freeTrialRepository;
  final SubscriptionRewardsRepository? subscriptionRewardsRepository;
  final RankingsRepository? rankingsRepository;
  final MatchArchiveSyncCoordinator? matchArchiveSync;
  final LocalAccountDataPurger? localAccountDataPurger;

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
        return StreamBuilder<bool>(
          initialData: repository.isPasswordRecovery,
          stream: repository.passwordRecoveryChanges,
          builder: (context, recoverySnapshot) {
            if (recoverySnapshot.data == true) {
              return SetNewPasswordScreen(
                key: const ValueKey('password-recovery'),
                repository: repository,
              );
            }
            return PlayerShell(
              key: ValueKey(account.id),
              account: account,
              repository: repository,
              matches: matches,
              doubles: doubles,
              pointsStore: pointsStore,
              centuryStore: centuryStore,
              teamCenturyStore: teamCenturyStore,
              shootoutStore: shootoutStore,
              friendsRepository: friendsRepository,
              liveMatches: liveMatches,
              liveMatchRealtime: liveMatchRealtime,
              accountDeletionRepository: accountDeletionRepository,
              premiumRepository:
                  premiumRepository ??
                  const UnavailablePremiumSubscriptionRepository(),
              freeTrialRepository: freeTrialRepository,
              subscriptionRewardsRepository: subscriptionRewardsRepository,
              rankingsRepository: rankingsRepository,
              matchArchiveSync: matchArchiveSync,
              localAccountDataPurger: localAccountDataPurger,
            );
          },
        );
      },
    );
  }
}
