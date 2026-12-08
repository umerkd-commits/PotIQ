import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/potiq_colors.dart';
import '../authentication/auth_repository.dart';
import '../doubles/data/doubles_repository.dart';
import '../doubles/domain/doubles_state.dart';
import '../friends/friends_screen.dart';
import '../home/home_screen.dart';
import '../play/play_screen.dart';
import '../player_profile/profile_screen.dart';
import '../statistics/statistics_screen.dart';
import '../friends/friends_repository.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../points/data/points_store.dart';
import '../century/data/century_store.dart';
import '../team_century/data/team_century_store.dart';
import '../shootout/data/shootout_store.dart';
import '../live_match/live_match_realtime.dart';
import '../live_match/live_match_repository.dart';
import '../account_deletion/account_deletion_repository.dart';
import '../account_deletion/local_account_data_purger.dart';
import '../subscriptions/domain/premium_entitlement.dart';
import '../subscriptions/data/free_trial_repository.dart';
import '../subscriptions/domain/subscription_rewards.dart';
import '../subscriptions/premium_screen.dart';
import '../statistics/rankings_repository.dart';
import '../match_archive/match_archive_sync_coordinator.dart';
import '../achievements/domain/achievement_engine.dart';
import '../achievements/domain/achievement_evidence_mapper.dart';
import '../achievements/presentation/achievement_collection_screen.dart';

class PlayerShell extends StatefulWidget {
  const PlayerShell({
    super.key,
    required this.account,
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
    this.claimAccountTrial,
    this.subscriptionRewardsRepository,
    this.rankingsRepository,
    this.matchArchiveSync,
    this.localAccountDataPurger,
  });

  final PlayerAccount account;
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
  final Future<FreeTrialClaim> Function()? claimAccountTrial;
  final SubscriptionRewardsRepository? subscriptionRewardsRepository;
  final RankingsRepository? rankingsRepository;
  final MatchArchiveSyncCoordinator? matchArchiveSync;
  final LocalAccountDataPurger? localAccountDataPurger;

  @override
  State<PlayerShell> createState() => _PlayerShellState();
}

class _PlayerShellState extends State<PlayerShell> with WidgetsBindingObserver {
  var _index = 0;
  var _hasPremiumAccess = false;
  PremiumEntitlement? _premiumEntitlement;
  String? _storageNotice;
  int _historySyncConflicts = 0;
  int _historySyncFailures = 0;
  List<String> _playedModes = const [];
  int? _verifiedSnookerEligibleMatches;
  _TrialReminder? _trialReminder;
  bool _trialExperiencePrompting = false;
  final Set<String> _shownTrialExperienceKeys = <String>{};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.matches.ensureProfile(widget.account).catchError((Object error) {
      if (mounted) {
        setState(() => _storageNotice = error.toString());
      }
    });
    _loadModes();
    _refreshPremiumStatus();
    _syncAccountMatchHistory();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshPremiumStatus();
      _syncAccountMatchHistory();
    }
  }

  Future<void> _syncAccountMatchHistory() async {
    final sync = widget.matchArchiveSync;
    if (sync == null) return;
    try {
      final report = await sync.synchronize(widget.account.id);
      if (!mounted) return;
      setState(() {
        _historySyncConflicts = report.conflicts;
        _historySyncFailures = report.failures;
        if (report.conflicts > 0) {
          _storageNotice =
              'Some match histories need review. Your saved copies are safe.';
        } else if (report.failures > 0) {
          _storageNotice = 'History sync is waiting for a stable connection. Your local matches remain saved.';
        } else if (_storageNotice?.startsWith('Some match histories') == true ||
            _storageNotice?.startsWith('History sync is waiting') == true) {
          _storageNotice = null;
        }
      });
    } catch (_) {
      // Existing local match files remain the source for offline play; the next
      // foreground transition retries the archive sync.
    }
  }

  Future<void> _refreshPremiumStatus() async {
    PremiumEntitlement? entitlement;
    try {
      entitlement = await widget.premiumRepository?.refreshEntitlement();
      final hasPremiumAccess = entitlement?.hasPremiumAccess == true;
      int? eligibleMatches;
      if (hasPremiumAccess && widget.rankingsRepository != null) {
        try {
          eligibleMatches = (await widget.rankingsRepository!.loadLeaderboard(
            PotIQRankingCategory.standardSnooker,
          )).eligibleMatches;
        } catch (_) {
          // Rankings must be backed by the verified server response. A local
          // match count is not a substitute when the service is unavailable.
        }
      }
      if (mounted) {
        setState(() {
          _hasPremiumAccess = hasPremiumAccess;
          _premiumEntitlement = entitlement;
          _verifiedSnookerEligibleMatches = eligibleMatches;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _hasPremiumAccess = false;
          _premiumEntitlement = null;
          _verifiedSnookerEligibleMatches = null;
          _trialReminder = null;
        });
      }
      return;
    }
    if (!mounted || entitlement == null) return;
    await _refreshTrialReminder(entitlement);
    await _presentTrialExperience(entitlement);
  }

  Future<void> _refreshTrialReminder(PremiumEntitlement entitlement) async {
    final reminder = _reminderFor(entitlement, DateTime.now());
    if (reminder == null) {
      if (mounted && _trialReminder != null) {
        setState(() => _trialReminder = null);
      }
      return;
    }
    var dismissed = false;
    try {
      dismissed =
          (await SharedPreferences.getInstance()).getBool(
            reminder.storageKey,
          ) ==
          true;
    } catch (_) {
      // A preference plugin issue should not hide server-authoritative access.
    }
    if (!mounted) return;
    setState(() => _trialReminder = dismissed ? null : reminder);
  }

  _TrialReminder? _reminderFor(PremiumEntitlement entitlement, DateTime now) {
    if (entitlement.access != PremiumAccess.activeTrial ||
        entitlement.planId != 'complimentary_account_trial') {
      return null;
    }
    final startedAt = entitlement.trialStartedAt;
    final expiresAt = entitlement.expiresAt;
    if (startedAt == null || expiresAt == null || !expiresAt.isAfter(now)) {
      return null;
    }
    final totalDays = expiresAt.difference(startedAt).inDays;
    if (totalDays != 14 && totalDays != 21) return null;
    final elapsedDays = now.difference(startedAt).inDays;
    final dueDays = <int>[7, totalDays - 2].where((day) => day <= elapsedDays);
    if (dueDays.isEmpty) return null;
    final reminderDay = dueDays.last;
    final remainingDays = (expiresAt.difference(now).inHours / 24).ceil();
    final message = reminderDay == 7
        ? 'You are 7 days into your $totalDays-day complimentary Premium trial. Explore the game modes and insights available to you.'
        : 'Your complimentary Premium trial ends in $remainingDays ${remainingDays == 1 ? 'day' : 'days'}. Your saved history remains available if it expires.';
    final trialKey = startedAt.toUtc().microsecondsSinceEpoch;
    return _TrialReminder(
      message: message,
      storageKey:
          'potiq.account.${widget.account.id}.trial-reminder.$trialKey.$reminderDay',
    );
  }

  Future<void> _dismissTrialReminder() async {
    final reminder = _trialReminder;
    if (reminder == null) return;
    setState(() => _trialReminder = null);
    try {
      await (await SharedPreferences.getInstance()).setBool(
        reminder.storageKey,
        true,
      );
    } catch (_) {
      // The in-memory dismissal still applies for this app session.
    }
  }

  Future<void> _presentTrialExperience(PremiumEntitlement entitlement) async {
    if (_trialExperiencePrompting) return;
    final claimAccountTrial =
        widget.claimAccountTrial ?? widget.freeTrialRepository?.claim;
    final isEligibleLookingState =
        entitlement.access == PremiumAccess.none &&
        entitlement.planId == null &&
        claimAccountTrial != null;
    final isExpiredAccountTrial =
        entitlement.access == PremiumAccess.expired &&
        entitlement.planId == 'complimentary_account_trial' &&
        entitlement.trialStartedAt != null &&
        (entitlement.expiresAt == null ||
            !entitlement.expiresAt!.isAfter(DateTime.now()));
    if (!isEligibleLookingState && !isExpiredAccountTrial) return;

    final trialKey = isExpiredAccountTrial
        ? entitlement.trialStartedAt!.toUtc().microsecondsSinceEpoch.toString()
        : 'first-choice';
    final storageKey =
        'potiq.account.${widget.account.id}.premium-trial-experience.$trialKey';
    final inMemoryKey = storageKey;
    if (_shownTrialExperienceKeys.contains(inMemoryKey)) return;
    _trialExperiencePrompting = true;
    try {
      var alreadyShown = false;
      try {
        final preferences = await SharedPreferences.getInstance();
        alreadyShown = preferences.getBool(storageKey) == true;
        if (!alreadyShown) await preferences.setBool(storageKey, true);
      } catch (_) {
        // Keep the prompt once per shell lifetime if preferences are unavailable.
      }
      if (!mounted || alreadyShown) return;
      _shownTrialExperienceKeys.add(inMemoryKey);
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => PremiumScreen(
            repository:
                widget.premiumRepository ??
                const UnavailablePremiumSubscriptionRepository(),
            claimAccountTrial: claimAccountTrial,
            accountTrialOnboarding: isEligibleLookingState,
            expiredAccountTrialConversion: isExpiredAccountTrial,
          ),
        ),
      );
      if (mounted) await _refreshPremiumStatus();
    } finally {
      _trialExperiencePrompting = false;
    }
  }

  Future<void> _openPremium([PremiumFeature? feature]) async {
    final activitySummary = await _trialActivitySummary();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => PremiumScreen(
          repository:
              widget.premiumRepository ??
              const UnavailablePremiumSubscriptionRepository(),
          requiredFeature: feature,
          trialActivitySummary: activitySummary,
          claimAccountTrial:
              widget.claimAccountTrial ?? widget.freeTrialRepository?.claim,
        ),
      ),
    );
    await _refreshPremiumStatus();
  }

  Future<String?> _trialActivitySummary() async {
    final entitlement = _premiumEntitlement;
    final startedAt = entitlement?.trialStartedAt;
    if (entitlement?.access != PremiumAccess.activeTrial || startedAt == null) {
      return null;
    }
    var completedSince = 0;
    Future<void> count(Future<int> Function() loadCount) async {
      try {
        completedSince += await loadCount();
      } catch (_) {
        // One damaged or unavailable mode must not hide other local records.
      }
    }

    await count(
      () async =>
          (await widget.matches.listMatches(widget.account.id))
              .where((match) => match.endedAt?.isAfter(startedAt) == true)
              .length,
    );
    await count(
      () async => (await widget.doubles.listMatches(
        widget.account.id,
        DoublesMode.v1,
      )).where((match) => match.endedAt?.isAfter(startedAt) == true).length,
    );
    await count(
      () async => (await widget.doubles.listMatches(
        widget.account.id,
        DoublesMode.v2,
      )).where((match) => match.endedAt?.isAfter(startedAt) == true).length,
    );
    await count(
      () async => (await widget.pointsStore?.loadAll() ?? const [])
          .where(
            (match) =>
                match.createdBy == widget.account.id &&
                match.matchEnded &&
                match.createdAt.isAfter(startedAt),
          )
          .length,
    );
    await count(
      () async => (await widget.centuryStore?.loadAll() ?? const [])
          .where(
            (match) =>
                match.createdBy == widget.account.id &&
                match.matchEnded &&
                match.createdAt.isAfter(startedAt),
          )
          .length,
    );
    await count(
      () async => (await widget.teamCenturyStore?.loadAll() ?? const [])
          .where(
            (match) =>
                match.createdBy == widget.account.id &&
                match.matchEnded &&
                match.createdAt.isAfter(startedAt),
          )
          .length,
    );
    await count(
      () async => (await widget.shootoutStore?.loadAll() ?? const [])
          .where(
            (match) =>
                match.match.createdBy == widget.account.id &&
                match.isComplete &&
                match.match.startedAt.isAfter(startedAt),
          )
          .length,
    );
    if (completedSince == 0) return null;
    return 'During this trial, you completed $completedSince matches across your saved game history. Your Premium history remains saved if your trial ends.';
  }

  Future<({AchievementEvaluation evaluation, bool hasStorageWarning})>
  _loadAchievementData() async {
    final evidence = <AchievementMatchEvidence>[];
    var hasStorageWarning = false;
    try {
      final matches = await widget.matches.listMatches(widget.account.id);
      evidence.addAll(
        AchievementEvidenceMapper.standardSnooker(matches, widget.account.id),
      );
    } catch (_) {
      // A damaged mode archive must not suppress achievements from other modes.
      hasStorageWarning = true;
    }
    for (final mode in DoublesMode.values) {
      try {
        final matches = await widget.doubles.listMatches(
          widget.account.id,
          mode,
        );
        evidence.addAll(
          AchievementEvidenceMapper.doubles(matches, widget.account.id),
        );
      } catch (_) {
        // Continue loading mode-separated evidence independently.
        hasStorageWarning = true;
      }
    }
    try {
      evidence.addAll(
        AchievementEvidenceMapper.points(
          await widget.pointsStore?.loadAll() ?? const [],
          widget.account.id,
        ),
      );
    } catch (_) {
      hasStorageWarning = true;
    }
    try {
      evidence.addAll(
        AchievementEvidenceMapper.century(
          await widget.centuryStore?.loadAll() ?? const [],
          widget.account.id,
        ),
      );
    } catch (_) {
      hasStorageWarning = true;
    }
    try {
      evidence.addAll(
        AchievementEvidenceMapper.teamCentury(
          await widget.teamCenturyStore?.loadAll() ?? const [],
          widget.account.id,
        ),
      );
    } catch (_) {
      hasStorageWarning = true;
    }
    try {
      evidence.addAll(
        AchievementEvidenceMapper.shootout(
          await widget.shootoutStore?.loadAll() ?? const [],
          widget.account.id,
        ),
      );
    } catch (_) {
      hasStorageWarning = true;
    }
    return (
      evaluation: AchievementEngine.evaluate(evidence),
      hasStorageWarning: hasStorageWarning,
    );
  }

  Future<AchievementEvaluation> _loadAchievementEvaluation() async =>
      (await _loadAchievementData()).evaluation;

  Future<void> _openAchievements() async {
    final data = await _loadAchievementData();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => AchievementCollectionScreen(
          evaluation: data.evaluation,
          accountId: widget.account.id,
          isPremium: _hasPremiumAccess,
          storageWarning: data.hasStorageWarning
              ? 'Some saved match history could not be loaded. Badge progress may be incomplete until it is available.'
              : null,
        ),
      ),
    );
  }

  void _selectTab(int index) {
    if (index == 3 && !_hasPremiumAccess) {
      _openPremium(PremiumFeature.friendsAndCommunity);
      return;
    }
    setState(() => _index = index);
    if (index == 1) _loadModes();
  }

  Future<void> _loadModes() async {
    try {
      final matches = await widget.matches.listMatches(widget.account.id);
      final v1 = await widget.doubles.listMatches(
        widget.account.id,
        DoublesMode.v1,
      );
      final v2 = await widget.doubles.listMatches(
        widget.account.id,
        DoublesMode.v2,
      );
      var hasCenturyMatches = false;
      try {
        hasCenturyMatches = (await widget.centuryStore?.loadAll() ?? const [])
            .any((match) => match.createdBy == widget.account.id);
      } catch (_) {
        // A damaged Century save must not hide Standard Snooker/Doubles history.
      }
      var hasTeamCenturyMatches = false;
      try {
        hasTeamCenturyMatches =
            (await widget.teamCenturyStore?.loadAll() ?? const []).any(
              (match) => match.createdBy == widget.account.id,
            );
      } catch (_) {
        // Isolated Team Century storage errors do not hide other match history.
      }
      var hasShootoutMatches = false;
      try {
        hasShootoutMatches = (await widget.shootoutStore?.loadAll() ?? const [])
            .any((match) => match.match.createdBy == widget.account.id);
      } catch (_) {
        // A damaged Shootout save must not hide other match modes.
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _playedModes = _modesFrom(
          matches,
          v1.isNotEmpty,
          v2.isNotEmpty,
          hasCenturyMatches,
          hasTeamCenturyMatches,
          hasShootoutMatches,
        );
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _playedModes = const [];
        });
      }
    }
  }

  List<String> _modesFrom(
    List<SnookerMatch> matches,
    bool doublesV1,
    bool doublesV2,
    bool century,
    bool teamCentury,
    bool shootout,
  ) {
    return [
      if (matches.isNotEmpty) 'Standard Snooker',
      if (doublesV1) 'Doubles Snooker V1',
      if (doublesV2) 'Doubles Snooker V2',
      if (century) 'Century',
      if (teamCentury) 'Team Century',
      if (shootout) 'Shootout',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        account: widget.account,
        matches: widget.matches,
        verifiedSnookerEligibleMatches: _verifiedSnookerEligibleMatches,
        hasPremiumAccess: _hasPremiumAccess,
        premiumTrialExpiresAt: _activeTrialExpiry,
        onPremiumRequired: _openPremium,
        storageNotice: _storageNotice,
        onRetryStorageSync: _syncAccountMatchHistory,
        storageConflictCount: _historySyncConflicts,
        storageFailureCount: _historySyncFailures,
        onOpenTab: _selectTab,
      ),
      PlayScreen(
        account: widget.account,
        matches: widget.matches,
        playedModes: _playedModes,
        doubles: widget.doubles,
        pointsStore: widget.pointsStore,
        centuryStore: widget.centuryStore,
        teamCenturyStore: widget.teamCenturyStore,
        shootoutStore: widget.shootoutStore,
        liveMatches: widget.liveMatches,
        liveMatchRealtime: widget.liveMatchRealtime,
        hasPremiumAccess: _hasPremiumAccess,
        onPremiumRequired: _openPremium,
      ),
      StatisticsScreen(
        account: widget.account,
        matches: widget.matches,
        doubles: widget.doubles,
        pointsStore: widget.pointsStore,
        centuryStore: widget.centuryStore,
        teamCenturyStore: widget.teamCenturyStore,
        shootoutStore: widget.shootoutStore,
        rankingsRepository: widget.rankingsRepository,
        hasPremiumAccess: _hasPremiumAccess,
      ),
      FriendsScreen(repository: widget.friendsRepository),
      ProfileScreen(
        account: widget.account,
        onSignOut: widget.repository.signOut,
        accountDeletionRepository: widget.accountDeletionRepository,
        localAccountDataPurger: widget.localAccountDataPurger,
        friendsRepository: widget.friendsRepository,
        premiumRepository: widget.premiumRepository,
        subscriptionRewardsRepository: widget.subscriptionRewardsRepository,
        premiumTrialExpiresAt: _activeTrialExpiry,
        onOpenAchievements: _openAchievements,
        loadEarnedAchievements: _loadAchievementEvaluation,
        onUpdateProfile: widget.repository.updateProfile,
        onUpdateAvatar: widget.repository.updateAvatar,
      ),
    ];
    return Scaffold(
      body: Column(
        children: [
          if (_index == 0 && _trialReminder != null)
            _TrialReminderBanner(
              reminder: _trialReminder!,
              onReview: () => _openPremium(),
              onDismiss: _dismissTrialReminder,
            ),
          Expanded(child: pages[_index]),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (index) {
          _selectTab(index);
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Home'),
          NavigationDestination(
            icon: Icon(Icons.play_arrow_outlined),
            label: 'Play',
          ),
          NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            label: 'Statistics',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'Friends',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            label: 'Profile',
          ),
        ],
      ),
    );
  }

  DateTime? get _activeTrialExpiry =>
      _premiumEntitlement?.access == PremiumAccess.activeTrial &&
          _premiumEntitlement!.expiresAt?.isAfter(DateTime.now()) == true
      ? _premiumEntitlement!.expiresAt
      : null;
}

class _TrialReminder {
  const _TrialReminder({required this.message, required this.storageKey});

  final String message;
  final String storageKey;
}

class _TrialReminderBanner extends StatelessWidget {
  const _TrialReminderBanner({
    required this.reminder,
    required this.onReview,
    required this.onDismiss,
  });

  final _TrialReminder reminder;
  final VoidCallback onReview;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 2),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: PotiqColors.borderSubtle),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 4, 10),
        child: Row(
          children: [
            const Icon(
              Icons.workspace_premium_outlined,
              color: PotiqColors.emerald,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(reminder.message)),
            TextButton(onPressed: onReview, child: const Text('View')),
            IconButton(
              key: const Key('trial-reminder-dismiss'),
              tooltip: 'Dismiss trial reminder',
              onPressed: onDismiss,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
      ),
    ),
  );
}
