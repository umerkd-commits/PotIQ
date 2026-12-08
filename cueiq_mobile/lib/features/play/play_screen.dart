import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import '../authentication/auth_repository.dart';
import '../doubles/data/doubles_records.dart';
import '../doubles/data/doubles_repository.dart';
import '../doubles/domain/doubles_state.dart';
import '../doubles/presentation/doubles_history_screen.dart';
import '../doubles/presentation/live_doubles_screen.dart';
import '../doubles/presentation/new_doubles_screen.dart';
import '../points/data/points_store.dart';
import '../points/presentation/points_screens.dart';
import '../century/data/century_store.dart';
import '../century/presentation/century_screens.dart';
import '../team_century/data/team_century_store.dart';
import '../team_century/presentation/team_century_screens.dart';
import '../shootout/data/shootout_store.dart';
import '../shootout/presentation/shootout_screens.dart';
import '../snooker/data/match_records.dart';
import '../snooker/data/match_repository.dart';
import '../snooker/presentation/match_history_screen.dart';
import '../snooker/presentation/live_match_screen.dart';
import '../snooker/presentation/new_match_screen.dart';
import '../live_match/live_match_lobby_screen.dart';
import '../live_match/live_match_realtime.dart';
import '../live_match/live_match_repository.dart';
import '../subscriptions/domain/premium_entitlement.dart';
import '../rulebook/domain/rulebook_content.dart';
import '../rulebook/presentation/rulebook_screen.dart';

class PlayScreen extends StatelessWidget {
  const PlayScreen({
    super.key,
    required this.account,
    required this.matches,
    required this.playedModes,
    required this.doubles,
    this.pointsStore,
    this.centuryStore,
    this.teamCenturyStore,
    this.shootoutStore,
    this.liveMatches,
    this.liveMatchRealtime,
    this.hasPremiumAccess = false,
    this.onPremiumRequired,
  });

  final PlayerAccount account;
  final MatchRepository matches;
  final List<String> playedModes;
  final DoublesRepository doubles;
  final PointsMatchStore? pointsStore;
  final CenturyRepository? centuryStore;
  final TeamCenturyRepository? teamCenturyStore;
  final ShootoutStore? shootoutStore;
  final LiveMatchRepository? liveMatches;
  final LiveMatchRealtime? liveMatchRealtime;
  final bool hasPremiumAccess;
  final ValueChanged<PremiumFeature>? onPremiumRequired;

  static const startSnookerKey = Key('play-start-snooker');
  static const startDoublesKey = Key('play-start-doubles');
  static const startPointsKey = Key('play-start-points');
  static const startCenturyKey = Key('play-start-century');
  static const startTeamCenturyKey = Key('play-start-team-century');
  static const startShootoutKey = Key('play-start-shootout');
  static const startSharedMultiplayerKey = Key('play-start-shared-multiplayer');
  static const liveDoublesKey = Key('play-live-doubles');
  static const liveCenturyKey = Key('play-live-century');
  static const liveTeamCenturyKey = Key('play-live-team-century');
  static const liveShootoutKey = Key('play-live-shootout');
  static const livePointsKey = Key('play-live-points');
  static const startDoublesV1Key = Key('play-start-doubles-v1');
  static const startDoublesV2Key = Key('play-start-doubles-v2');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Play')),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(
              'Choose a game mode',
              style: Theme.of(context).textTheme.bodyLarge,
            ),
            const SizedBox(height: 18),
            _ModeTile(
              title: 'Standard Snooker',
              detail: 'Singles. Best of 1, 3, 5, 7, 9, 11, 13, 17, or custom.',
              available: true,
              onStart: () => _startSnooker(context),
              startKey: startSnookerKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              liveKey: startSharedMultiplayerKey,
              onLive: () => _openSharedLobby(
                context,
                initialMode: LiveGameMode.standardSnooker,
              ),
              onHistory: () => _openStandardHistory(context),
              onHowToPlay: () => _showRulebook(context, RulebookMode.standard),
            ),
            _ModeTile(
              title: 'Doubles Snooker',
              detail: 'Teams of two. Choose Alternate Shot or Alternate Visit.',
              available: true,
              onStart: () => _chooseDoublesFormat(context),
              startKey: startDoublesKey,
              liveKey: liveDoublesKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              onLive: () => _chooseLiveDoublesFormat(context),
              onHistory: () => _chooseDoublesHistory(context),
              onHowToPlay: () => _showRulebook(context, RulebookMode.doublesV1),
            ),
            _ModeTile(
              title: 'Century',
              detail: 'Multi-player snooker with custom targets and Century scoring.',
              available: centuryStore != null,
              locked: !hasPremiumAccess,
              liveKey: liveCenturyKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              startKey: startCenturyKey,
              onLive: () => _runPremium(
                context,
                PremiumFeature.sharedMultiplayer,
                () => _openSharedLobby(
                  context,
                  initialMode: LiveGameMode.century,
                ),
              ),
              onStart: () => _runPremium(
                context,
                PremiumFeature.century,
                () => _openCentury(context),
              ),
              onHistory: () => _runPremium(
                context,
                PremiumFeature.century,
                () async => _openCenturyHistory(context),
              ),
              onHowToPlay: () => _showRulebook(context, RulebookMode.century),
            ),
            _ModeTile(
              title: 'Team Century',
              detail: 'Two teams, alternating players and one shared target.',
              available: teamCenturyStore != null,
              locked: !hasPremiumAccess,
              liveKey: liveTeamCenturyKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              startKey: startTeamCenturyKey,
              onLive: () => _runPremium(
                context,
                PremiumFeature.sharedMultiplayer,
                () => _openSharedLobby(
                  context,
                  initialMode: LiveGameMode.teamCentury,
                ),
              ),
              onStart: () => _runPremium(
                context,
                PremiumFeature.teamCentury,
                () => _openTeamCentury(context),
              ),
              onHistory: () => _runPremium(
                context,
                PremiumFeature.teamCentury,
                () async => _openTeamCenturyHistory(context),
              ),
              onHowToPlay: () =>
                  _showRulebook(context, RulebookMode.teamCentury),
            ),
            _ModeTile(
              title: 'Shootout',
              detail: 'Timed snooker with a 15-second shot clock.',
              available: shootoutStore != null,
              locked: !hasPremiumAccess,
              liveKey: liveShootoutKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              startKey: startShootoutKey,
              onLive: () => _runPremium(
                context,
                PremiumFeature.sharedMultiplayer,
                () => _openSharedLobby(
                  context,
                  initialMode: LiveGameMode.shootout,
                ),
              ),
              onStart: () => _runPremium(
                context,
                PremiumFeature.shootout,
                () => _openShootout(context),
              ),
              onHistory: () => _runPremium(
                context,
                PremiumFeature.shootout,
                () async => _openShootoutHistory(context),
              ),
              onHowToPlay: () =>
                  _showRulebook(context, RulebookMode.shootoutTimed),
            ),
            _ModeTile(
              title: 'Points Mode',
              detail: 'Multi-player snooker with frame-by-frame settlement.',
              available: pointsStore != null,
              locked: !hasPremiumAccess,
              liveKey: livePointsKey,
              liveAvailable: liveMatches != null && liveMatchRealtime != null,
              startKey: startPointsKey,
              onLive: () => _runPremium(
                context,
                PremiumFeature.sharedMultiplayer,
                () =>
                    _openSharedLobby(context, initialMode: LiveGameMode.points),
              ),
              onStart: () => _runPremium(
                context,
                PremiumFeature.points,
                () => _openPoints(context),
              ),
              onHistory: () => _runPremium(
                context,
                PremiumFeature.points,
                () async => _openPointsHistory(context),
              ),
              onHowToPlay: () => _showRulebook(context, RulebookMode.points),
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseDoublesFormat(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Doubles Snooker',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ListTile(
                key: startDoublesV1Key,
                leading: const Icon(Icons.sync_alt_rounded),
                title: const Text('Alternate Visit'),
                subtitle: const Text(
                  'A player continues their visit; teammates rotate when the visit ends.',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _startDoubles(context, DoublesMode.v1);
                },
              ),
              ListTile(
                key: startDoublesV2Key,
                leading: const Icon(Icons.swap_horiz_rounded),
                title: const Text('Alternate Shot'),
                subtitle: const Text(
                  'Teammates alternate after each successful pot.',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _startDoubles(context, DoublesMode.v2);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseDoublesHistory(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                title: const Text('Alternate Visit history'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openHistory(context, DoublesMode.v1);
                },
              ),
              ListTile(
                title: const Text('Alternate Shot history'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openHistory(context, DoublesMode.v2);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _chooseLiveDoublesFormat(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Doubles Snooker · Play live',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 14),
              ListTile(
                title: const Text('Alternate Visit'),
                subtitle: const Text(
                  'Teammates rotate when a team visit ends.',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openSharedLobby(
                    context,
                    initialMode: LiveGameMode.doublesV1,
                  );
                },
              ),
              ListTile(
                title: const Text('Alternate Shot'),
                subtitle: const Text(
                  'Teammates alternate after each successful pot.',
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _openSharedLobby(
                    context,
                    initialMode: LiveGameMode.doublesV2,
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runPremium(
    BuildContext context,
    PremiumFeature feature,
    Future<void> Function() action,
  ) async {
    if (!hasPremiumAccess) {
      final callback = onPremiumRequired;
      if (callback != null) {
        callback(feature);
      } else {
        await showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (sheetContext) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'PotIQ Premium',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'An active verified Premium subscription or trial is required for this feature.',
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Got it'),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return;
    }
    await action();
  }

  Future<void> _openSharedLobby(
    BuildContext context, {
    LiveGameMode? initialMode,
  }) async {
    final matches = liveMatches;
    final realtime = liveMatchRealtime;
    if (matches == null || realtime == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => LiveMatchLobbyScreen(
          accountId: account.id,
          matches: matches,
          realtime: realtime,
          initialMode: initialMode,
        ),
      ),
    );
  }

  Future<void> _openPoints(BuildContext context) async {
    final store = pointsStore;
    if (store == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => PointsModeScreen(
          accountId: account.id,
          displayName: account.displayName,
          store: store,
        ),
      ),
    );
  }

  Future<void> _openCentury(BuildContext context) async {
    final store = centuryStore;
    if (store == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CenturyModeScreen(
          account: account,
          profiles: matches,
          store: store,
        ),
      ),
    );
  }

  void _openCenturyHistory(BuildContext context) {
    final store = centuryStore;
    if (store == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            CenturyHistoryScreen(store: store, createdBy: account.id),
      ),
    );
  }

  Future<void> _openTeamCentury(BuildContext context) async {
    final store = teamCenturyStore;
    if (store == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => TeamCenturyModeScreen(
          account: account,
          profiles: matches,
          store: store,
        ),
      ),
    );
  }

  void _openTeamCenturyHistory(BuildContext context) {
    final store = teamCenturyStore;
    if (store == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            TeamCenturyHistoryScreen(store: store, createdBy: account.id),
      ),
    );
  }

  Future<void> _openShootout(BuildContext context) async {
    final store = shootoutStore;
    if (store == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ShootoutHomeScreen(
          account: account,
          profiles: matches,
          store: store,
        ),
      ),
    );
  }

  void _openShootoutHistory(BuildContext context) {
    final store = shootoutStore;
    if (store == null) return;
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) =>
            ShootoutHistoryScreen(store: store, createdBy: account.id),
      ),
    );
  }

  void _openPointsHistory(BuildContext context) {
    final store = pointsStore;
    if (store == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PointsHistoryScreen(store: store),
      ),
    );
  }

  Future<void> _startDoubles(BuildContext context, DoublesMode mode) async {
    final match = await Navigator.of(context).push<DoublesMatchRecord>(
      MaterialPageRoute(
        builder: (_) => NewDoublesScreen(
          account: account,
          mode: mode,
          doubles: doubles,
          profiles: matches,
          hasPremiumAccess: hasPremiumAccess,
        ),
      ),
    );
    if (match == null || !context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveDoublesScreen(match: match, repository: doubles),
      ),
    );
  }

  void _openHistory(BuildContext context, DoublesMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DoublesHistoryScreen(
          account: account,
          mode: mode,
          repository: doubles,
          showAdvancedStatistics: hasPremiumAccess,
          onPremiumRequired: (feature) => onPremiumRequired?.call(feature),
        ),
      ),
    );
  }

  void _showRulebook(BuildContext context, RulebookMode mode) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(builder: (_) => RulebookScreen(mode: mode)),
    );
  }

  Future<void> _startSnooker(BuildContext context) async {
    final match = await Navigator.of(context).push<SnookerMatch>(
      MaterialPageRoute(
        builder: (_) => NewMatchScreen(account: account, repository: matches),
      ),
    );
    if (match == null || !context.mounted) {
      return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveMatchScreen(
          match: match,
          repository: matches,
          hasPremiumAccess: hasPremiumAccess,
          onPremiumRequired: onPremiumRequired,
        ),
      ),
    );
  }

  void _openStandardHistory(BuildContext context) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MatchHistoryScreen(
          account: account,
          repository: matches,
          hasPremiumAccess: hasPremiumAccess,
          onPremiumRequired: onPremiumRequired,
          onOpenSharedMatches: liveMatches != null && liveMatchRealtime != null
              ? () => _openSharedLobby(
                  context,
                  initialMode: LiveGameMode.standardSnooker,
                )
              : null,
        ),
      ),
    );
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({
    required this.title,
    required this.detail,
    required this.available,
    this.liveAvailable = false,
    this.locked = false,
    this.onStart,
    this.startKey,
    this.onHistory,
    this.onLive,
    this.liveKey,
    required this.onHowToPlay,
  });

  final String title;
  final String detail;
  final bool available;
  final bool liveAvailable;
  final bool locked;
  final VoidCallback? onStart;
  final Key? startKey;
  final VoidCallback? onHistory;
  final VoidCallback? onLive;
  final Key? liveKey;
  final VoidCallback onHowToPlay;

  @override
  Widget build(BuildContext context) {
    final modeIcon = switch (title) {
      'Standard Snooker' => Icons.circle,
      'Doubles Snooker' => Icons.people_alt_outlined,
      'Points Mode' => Icons.layers_outlined,
      'Century' || 'Team Century' => Icons.emoji_events_outlined,
      'Shootout' => Icons.timer_outlined,
      _ => Icons.sports_outlined,
    };
    return Card(
      child: InkWell(
        onTap: locked ? onStart : null,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: PotiqColors.emeraldTint,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  modeIcon,
                  color: available || locked
                      ? PotiqColors.emerald
                      : PotiqColors.textDisabled,
                  size: 23,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 15),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      detail,
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(height: 1.3),
                    ),
                    TextButton.icon(
                      key: Key(
                        'how-to-play-${title.toLowerCase().replaceAll(' ', '-')}',
                      ),
                      onPressed: onHowToPlay,
                      icon: const Icon(Icons.menu_book_outlined, size: 16),
                      label: const Text('How to Play'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.only(left: 0, right: 8),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              if (locked)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      key: startKey,
                      tooltip: 'Unlock $title with Premium',
                      visualDensity: VisualDensity.compact,
                      onPressed: onStart,
                      icon: const Icon(
                        Icons.lock_outline_rounded,
                        color: PotiqColors.emerald,
                        size: 21,
                      ),
                    ),
                    if (onLive != null && liveAvailable)
                      IconButton(
                        key: liveKey,
                        tooltip: 'Open $title shared match',
                        visualDensity: VisualDensity.compact,
                        onPressed: available || locked ? onLive : null,
                        icon: const Icon(
                          Icons.qr_code_2_rounded,
                          color: PotiqColors.emerald,
                          size: 20,
                        ),
                      ),
                    if (onHistory != null)
                      TextButton(
                        onPressed: onHistory,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(44, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(fontSize: 11),
                        ),
                        child: const Text('History'),
                      ),
                  ],
                )
              else if (!available)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onLive != null && liveAvailable)
                      IconButton(
                        key: liveKey,
                        tooltip: 'Open $title shared match',
                        visualDensity: VisualDensity.compact,
                        onPressed: onLive,
                        icon: const Icon(
                          Icons.qr_code_2_rounded,
                          color: PotiqColors.emerald,
                          size: 20,
                        ),
                      ),
                    const Padding(
                      padding: EdgeInsets.only(left: 8),
                      child: Text(
                        'Unavailable',
                        style: TextStyle(
                          color: PotiqColors.textDisabled,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                )
              else if (onStart != null)
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onLive != null && liveAvailable)
                      IconButton(
                        key: liveKey,
                        tooltip: 'Open $title shared match',
                        visualDensity: VisualDensity.compact,
                        onPressed: available ? onLive : null,
                        icon: const Icon(
                          Icons.qr_code_2_rounded,
                          color: PotiqColors.emerald,
                          size: 20,
                        ),
                      ),
                    IconButton(
                      key: startKey,
                      tooltip: 'Start $title',
                      visualDensity: VisualDensity.compact,
                      onPressed: onStart,
                      icon: Icon(
                        locked
                            ? Icons.lock_outline_rounded
                            : Icons.chevron_right_rounded,
                        size: 24,
                      ),
                    ),
                    if (onHistory != null)
                      TextButton(
                        onPressed: onHistory,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(44, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: const TextStyle(fontSize: 11),
                        ),
                        child: const Text('History'),
                      ),
                  ],
                )
              else
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: PotiqColors.textSecondary,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
