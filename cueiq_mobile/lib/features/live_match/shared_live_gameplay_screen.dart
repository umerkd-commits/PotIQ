import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import '../snooker/presentation/shot_timer_display.dart';
import '../snooker/presentation/snooker_tactical_controls.dart';
import '../snooker/presentation/quick_scoring_panel.dart';
import '../rulebook/domain/rulebook_content.dart';
import '../rulebook/presentation/rulebook_screen.dart';
import 'live_match_realtime.dart';
import 'live_match_repository.dart';

/// Live shared match client. The server projection is the sole source of
/// score and turn state; controls send commands and never predict outcomes.
class SharedLiveGameplayScreen extends StatefulWidget {
  const SharedLiveGameplayScreen({
    super.key,
    required this.accountId,
    required this.matchId,
    required this.matches,
    required this.realtime,
  });

  final String accountId;
  final String matchId;
  final LiveMatchRepository matches;
  final LiveMatchRealtime realtime;

  @override
  State<SharedLiveGameplayScreen> createState() =>
      _SharedLiveGameplayScreenState();
}

class _SharedLiveGameplayScreenState extends State<SharedLiveGameplayScreen> {
  LiveMatchSnapshot? _lastSnapshot;
  Object? _requestError;
  bool _busy = false;
  bool _refreshing = false;
  String? _pendingKey;
  String? _pendingCommandSignature;
  String? _selectedCenturyFoulBall;
  final Map<String, String> _boundaryIdempotencyKeys = {};
  Timer? _shootoutTickTimer;
  String? _shootoutTickTag;
  bool _shootoutTickInFlight = false;
  late Stream<LiveMatchSnapshot> _matchStream;

  @override
  void initState() {
    super.initState();
    _matchStream = widget.realtime.watch(widget.matchId);
  }

  @override
  void didUpdateWidget(covariant SharedLiveGameplayScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.matchId != widget.matchId ||
        oldWidget.realtime != widget.realtime) {
      _matchStream = widget.realtime.watch(widget.matchId);
      _lastSnapshot = null;
    }
  }

  @override
  void dispose() {
    _shootoutTickTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<LiveMatchSnapshot>(
    stream: _matchStream,
    builder: (context, streamState) {
      final snapshot = streamState.data;
      if (snapshot != null &&
          (_lastSnapshot == null ||
              snapshot.sequence >= _lastSnapshot!.sequence)) {
        _lastSnapshot = snapshot;
      }
      final match = _lastSnapshot ?? snapshot;
      return Scaffold(
        appBar: AppBar(
          title: Text(match == null ? 'Shared match' : _modeName(match.mode)),
          actions: [
            RulebookAppBarAction(
              mode: match == null
                  ? RulebookMode.standard
                  : _rulebookMode(match),
            ),
            IconButton(
              tooltip: 'Refresh match',
              onPressed: _busy ? null : _refresh,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: PotiqPageBackground(
          child: SafeArea(
            top: false,
            child: match == null
                ? _loadError(streamState.error ?? _requestError)
                : _content(match, streamError: streamState.error),
          ),
        ),
      );
    },
  );

  Widget _loadError(Object? error) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            error == null
                ? 'Connecting to the shared match…'
                : 'Match could not be loaded. Check your connection and retry.\n$error',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _busy ? null : _refresh,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );

  Widget _content(LiveMatchSnapshot match, {Object? streamError}) {
    final state = match.canonicalState;
    if (match.mode == LiveGameMode.shootout && state != null) {
      _scheduleShootoutTick(match, state);
    } else {
      _shootoutTickTimer?.cancel();
      _shootoutTickTimer = null;
      _shootoutTickTag = null;
    }
    final participant = match.participants
        .where((person) => person.userId == widget.accountId)
        .firstOrNull;
    final canScore =
        match.managerId == widget.accountId ||
        (participant?.approvalStatus == LiveApprovalStatus.approved &&
            participant?.role == LiveParticipantRole.scorer);
    final error = _requestError ?? streamError;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (error != null) _errorBanner(error),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${_modeName(match.mode)} · ${match.status.name}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    Text('Event ${match.sequence}'),
                  ],
                ),
                if (state == null)
                  const Padding(
                    padding: EdgeInsets.only(top: 16),
                    child: Text(
                      'The server has not published a live state yet.',
                    ),
                  )
                else ...[
                  const SizedBox(height: 12),
                  _CanonicalScoreboard(match: match, state: state),
                  if (_hasSharedPointsSettlement(state)) ...[
                    const SizedBox(height: 12),
                    Card(
                      child: ListTile(
                        title: const Text('Final club-bill settlement saved'),
                        subtitle: const Text(
                          'Open the verified payable breakdown.',
                        ),
                        trailing: const Icon(Icons.receipt_long),
                        onTap: () => _openSharedPointsSettlement(match, state),
                        key: const ValueKey('shared-points-final-settlement'),
                      ),
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  key: const ValueKey('shared-readonly-scoreboard'),
                  onPressed: state == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => _ReadOnlyScoreboardRoute(
                              match: match,
                              state: state,
                            ),
                          ),
                        ),
                  icon: const Icon(Icons.tv),
                  label: const Text('Open read-only scoreboard'),
                ),
              ],
            ),
          ),
        ),
        if (match.status == LiveMatchStatus.live && canScore && state != null)
          _controls(match, state)
        else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                match.status == LiveMatchStatus.completed
                    ? 'Match completed · event history remains available below.'
                    : canScore
                    ? 'Scoring is unavailable until the verified live state is ready.'
                    : 'View-only access · an approved scorer or manager controls scoring.',
                key: const ValueKey('shared-live-access-status'),
              ),
            ),
          ),
        if (match.events.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Match events', style: Theme.of(context).textTheme.titleMedium),
          for (final event in match.events.reversed)
            ListTile(
              dense: true,
              leading: const Icon(Icons.history),
              title: Text(event.type.replaceAll('_', ' ')),
              subtitle: Text(
                'Event ${event.sequence} · ${event.actorId.length > 10 ? '${event.actorId.substring(0, 8)}…' : event.actorId}',
              ),
            ),
        ],
      ],
    );
  }

  Widget _controls(LiveMatchSnapshot match, Map<String, dynamic> state) {
    final ledger = state['ledger'];
    if (match.mode == LiveGameMode.points &&
        ledger is Map &&
        ledger['frameBoundary'] == true) {
      return _pointsBoundaryControls(match, state, ledger);
    }
    final controls = <Widget>[];
    final supportsQuick =
        match.mode == LiveGameMode.standardSnooker ||
        match.mode == LiveGameMode.doublesV1 ||
        match.mode == LiveGameMode.doublesV2;
    final quickScoring = state['quickScoring'] == true;
    final balls = const [
      'red',
      'yellow',
      'green',
      'brown',
      'blue',
      'pink',
      'black',
    ];
    final tableState = _snookerState(match.mode, state);
    final currentFrame = tableState?['frame'];
    final awaitingRefereeChoice =
        currentFrame is Map &&
        currentFrame['pending'] != null &&
        currentFrame['pending'] != 'none';
    if (supportsQuick) {
      controls.add(
        SwitchListTile.adaptive(
          key: const ValueKey('shared-quick-scoring-mode'),
          title: const Text('Quick Scoring'),
          subtitle: const Text(
            'Add numerical totals without tracking visits or balls.',
          ),
          value: quickScoring,
          onChanged: _busy
              ? null
              : (enabled) => _submit(match, {
                  'type': 'quick_scoring_mode',
                  'enabled': enabled,
                }),
        ),
      );
    }
    if (supportsQuick && quickScoring) {
      final scores = currentFrame is Map && currentFrame['scores'] is List
          ? (currentFrame['scores'] as List)
                .map((value) => value is num ? value.toInt() : 0)
                .toList()
          : [0, 0];
      controls.add(
        QuickScoringPanel(
          names: _quickScoringNames(match, state),
          scores: scores.length >= 2 ? scores.take(2).toList() : [0, 0],
          locked: _busy,
          canUndo: match.events.isNotEmpty,
          onAddPoints: (side, points) => _submit(match, {
            'type': 'quick_add_points',
            'side': side,
            'points': points,
          }),
          onFoul: (side, points) => _submit(match, {
            'type': 'quick_foul',
            'offender_side': side,
            'points': points,
          }),
          onUndo: () => _submit(match, _undoCommand(match.mode)),
          onEndFrame: () => _endQuickFrame(match),
        ),
      );
    } else if (awaitingRefereeChoice) {
      controls.add(_refereeControls(match, state, balls));
    } else if (!quickScoring || !supportsQuick) {
      switch (match.mode) {
        case LiveGameMode.standardSnooker:
        case LiveGameMode.doublesV1:
        case LiveGameMode.doublesV2:
          controls.add(_ballControls(match, balls, wrapper: false));
          controls.add(_basicSnookerActions(match, wrapper: false));
          controls.add(_multipleRedControl(match, state, points: false));
        case LiveGameMode.shootout:
          controls.add(_ballControls(match, balls, wrapper: true));
          controls.add(_basicSnookerActions(match, wrapper: true));
        case LiveGameMode.points:
          controls.add(
            _ballControls(match, balls, wrapper: true, points: true),
          );
          controls.add(
            _basicSnookerActions(match, wrapper: true, points: true),
          );
          controls.add(_multipleRedControl(match, state, points: true));
          controls.add(
            _actionButton('Toggle fluke marker', _pointsFlukeCommand(state)),
          );
          final breakOff = _breakOffCommand(state);
          if (breakOff != null) {
            controls.add(_actionButton('Mark opening break-off', breakOff));
          }
        case LiveGameMode.century:
        case LiveGameMode.teamCentury:
          controls.add(_centuryControls(match, state, balls));
      }
      if (match.mode != LiveGameMode.century &&
          match.mode != LiveGameMode.teamCentury) {
        controls.add(_refereeControls(match, state, balls));
      }
    }
    if (!quickScoring || !supportsQuick) {
      controls.add(const SizedBox(height: 12));
    }
    if (!quickScoring || !supportsQuick) {
      controls.add(
        OutlinedButton.icon(
          key: const ValueKey('shared-undo'),
          onPressed: _busy
              ? null
              : () => _submit(match, _undoCommand(match.mode)),
          icon: const Icon(Icons.undo),
          label: const Text('Undo last action'),
        ),
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Scoring controls',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Scores, turns and settlements come from the server. Each action is validated against the current event sequence.',
              style: TextStyle(color: PotiqColors.textSecondary),
            ),
            const SizedBox(height: 10),
            ...controls,
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  List<String> _quickScoringNames(
    LiveMatchSnapshot match,
    Map<String, dynamic> state,
  ) {
    if (match.mode == LiveGameMode.doublesV1 ||
        match.mode == LiveGameMode.doublesV2) {
      return const ['Team A', 'Team B'];
    }
    final ids = state['playerIds'];
    final names = <String>[];
    if (ids is List) {
      for (final id in ids.take(2)) {
        final participant = match.participants
            .where((item) => item.userId == '$id')
            .firstOrNull;
        names.add(participant?.userId ?? 'Player ${names.length + 1}');
      }
    }
    while (names.length < 2) {
      names.add('Player ${names.length + 1}');
    }
    return names;
  }

  Future<void> _endQuickFrame(LiveMatchSnapshot match) async {
    final state = match.canonicalState;
    if (state == null) return;
    final names = _quickScoringNames(match, state);
    final winner = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End frame'),
        content: const Text('Select the player or team that won this frame.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          for (final side in [0, 1])
            FilledButton.tonal(
              onPressed: () => Navigator.pop(context, side),
              child: Text('${names[side]} wins'),
            ),
        ],
      ),
    );
    if (!mounted || winner == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm frame result'),
        content: Text('${names[winner]} will be recorded as the winner.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm result'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true) {
      await _submit(match, {'type': 'quick_end_frame', 'winner_side': winner});
    }
  }

  Widget _pointsBoundaryControls(
    LiveMatchSnapshot match,
    Map<String, dynamic> state,
    Map ledger,
  ) {
    final isManager = match.managerId == widget.accountId;
    if (!isManager) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Frame settled · waiting for the manager to configure the next frame.',
          ),
        ),
      );
    }
    final activePlayers = ledger['players'] is List
        ? (ledger['players'] as List)
              .whereType<Map>()
              .where((player) => player['active'] == true)
              .toList()
        : const <Map>[];
    final pendingParticipants = match.participants.where(
      (player) => player.approvalStatus == LiveApprovalStatus.pending,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Points frame boundary',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            const Text(
              'Rates and roster changes take effect only from this boundary. Currency stays fixed for the match.',
              style: TextStyle(color: PotiqColors.textSecondary),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const ValueKey('points-change-rates'),
              onPressed: _busy ? null : () => _changePointsRates(match, ledger),
              icon: const Icon(Icons.tune),
              label: const Text('Change next-frame rates'),
            ),
            if (pendingParticipants.isNotEmpty) ...[
              const SizedBox(height: 8),
              const Text('Pending player requests'),
              for (final player in pendingParticipants)
                ListTile(
                  dense: true,
                  title: Text(_shortParticipantId(player.userId)),
                  subtitle: const Text('Approve as a Points player or viewer'),
                  trailing: PopupMenuButton<LiveParticipantRole>(
                    key: ValueKey('points-boundary-approve-${player.userId}'),
                    onSelected: (role) =>
                        _approvePointsPlayer(match, player, role),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: LiveParticipantRole.participant,
                        child: Text('Approve as Player'),
                      ),
                      PopupMenuItem(
                        value: LiveParticipantRole.viewer,
                        child: Text('Approve as Viewer'),
                      ),
                    ],
                  ),
                ),
            ],
            if (activePlayers.any(
              (player) => player['id'] != widget.accountId,
            )) ...[
              const SizedBox(height: 8),
              const Text('Active roster'),
              for (final player in activePlayers)
                if (player['id'] is String && player['id'] != widget.accountId)
                  ListTile(
                    dense: true,
                    title: Text(
                      player['name'] is String
                          ? player['name'] as String
                          : _shortParticipantId(player['id'] as String),
                    ),
                    trailing: TextButton(
                      key: ValueKey('points-depart-${player['id']}'),
                      onPressed: _busy
                          ? null
                          : () => _departPointsPlayer(
                              match,
                              player['id'] as String,
                            ),
                      child: const Text('Set viewer and settle'),
                    ),
                  ),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const ValueKey('points-start-next-frame'),
              onPressed: _busy
                  ? null
                  : () => _submit(match, const {'type': 'start_next_frame'}),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Start next frame'),
            ),
            OutlinedButton(
              key: const ValueKey('points-end-match'),
              onPressed: _busy
                  ? null
                  : () => _enterPointsClubBill(match, ledger),
              child: const Text('End match and enter club bill'),
            ),
            if (_busy) const LinearProgressIndicator(),
          ],
        ),
      ),
    );
  }

  Future<void> _enterPointsClubBill(LiveMatchSnapshot match, Map ledger) async {
    final currency = ledger['currency'];
    if (currency is! String || !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      setState(
        () => _requestError = 'The verified Points state has no valid match currency. Refresh before ending the match.',
      );
      return;
    }
    final billMinorUnits = await showDialog<int>(
      context: context,
      builder: (_) => _PointsFinalBillDialog(currencyCode: currency),
    );
    if (!mounted || billMinorUnits == null) return;
    await _submit(match, {
      'type': 'end_match',
      'clubBillMinorUnits': billMinorUnits,
    });
    if (!mounted || _requestError != null) return;
    try {
      final completed = await widget.matches.read(match.id);
      final state = completed.canonicalState;
      if (state == null || !_hasSharedPointsSettlement(state)) return;
      setState(() => _lastSnapshot = completed);
      await _openSharedPointsSettlement(completed, state);
    } catch (error) {
      if (mounted) setState(() => _requestError = error);
    }
  }

  Future<void> _openSharedPointsSettlement(
    LiveMatchSnapshot match,
    Map<String, dynamic> state,
  ) => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) =>
          _SharedPointsFinalSettlementScreen(match: match, state: state),
    ),
  );

  Future<void> _changePointsRates(LiveMatchSnapshot match, Map ledger) async {
    final rates = await showDialog<(int, int)>(
      context: context,
      builder: (_) => _PointsRatesDialog(
        pointValueMinor: ledger['pointValueMinor'] as int? ?? 0,
        tPerPlayer: ledger['tPerPlayer'] as int? ?? 0,
        tRateChangeUsed: ledger['tDeductionChanged'] == true,
      ),
    );
    if (!mounted || rates == null) return;
    await _submit(match, {
      'type': 'change_rates',
      'pointValueMinor': rates.$1,
      'tPerPlayer': rates.$2,
    });
  }

  Future<void> _approvePointsPlayer(
    LiveMatchSnapshot match,
    LiveMatchParticipant participant,
    LiveParticipantRole role,
  ) async {
    final key = 'approve:${participant.userId}:${role.name}';
    final idempotencyKey = _boundaryIdempotencyKeys.putIfAbsent(
      key,
      _newUuidV4,
    );
    await _runBoundaryMutation(
      () => widget.matches.approveJoin(
        match.id,
        participant.userId,
        approve: true,
        role: role,
        idempotencyKey: idempotencyKey,
      ),
    );
    if (_requestError == null) _boundaryIdempotencyKeys.remove(key);
  }

  Future<void> _departPointsPlayer(
    LiveMatchSnapshot match,
    String playerId,
  ) async {
    final key = 'depart:$playerId';
    final idempotencyKey = _boundaryIdempotencyKeys.putIfAbsent(
      key,
      _newUuidV4,
    );
    await _runBoundaryMutation(
      () => widget.matches.setRole(
        match.id,
        playerId,
        LiveParticipantRole.viewer,
        idempotencyKey: idempotencyKey,
      ),
    );
    if (_requestError == null) _boundaryIdempotencyKeys.remove(key);
  }

  Future<void> _runBoundaryMutation(
    Future<LiveMatchMutation> Function() action,
  ) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _requestError = null;
    });
    try {
      await action();
    } catch (error) {
      _requestError = error;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _shortParticipantId(String value) =>
      value.length < 12 ? value : '${value.substring(0, 8)}…';

  Widget _ballControls(
    LiveMatchSnapshot match,
    List<String> balls, {
    required bool wrapper,
    bool points = false,
  }) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final ball in balls)
        OutlinedButton(
          key: ValueKey('shared-pot-$ball'),
          onPressed: _busy
              ? null
              : () => _submit(
                  match,
                  _shotCommand(
                    match.mode,
                    {'type': 'pot', 'ball': ball},
                    wrapper: wrapper,
                    points: points,
                  ),
                ),
          child: Text('Pot ${_title(ball)}'),
        ),
    ],
  );

  Widget _basicSnookerActions(
    LiveMatchSnapshot match, {
    required bool wrapper,
    bool points = false,
  }) {
    final status = _snookerState(
      match.mode,
      match.canonicalState ?? const <String, dynamic>{},
    );
    final rawFrame = status?['frame'];
    final frame = rawFrame is Map ? rawFrame : null;
    final supportsSnookerTracking =
        match.mode == LiveGameMode.standardSnooker ||
        match.mode == LiveGameMode.doublesV1 ||
        match.mode == LiveGameMode.doublesV2 ||
        match.mode == LiveGameMode.points ||
        match.mode == LiveGameMode.shootout;
    final snookerInPlay = frame?['snookerInPlay'] == true;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final type in ['miss', 'safety'])
              OutlinedButton.icon(
                onPressed: _busy
                    ? null
                    : () => _submit(
                        match,
                        _shotCommand(
                          match.mode,
                          {'type': type},
                          wrapper: wrapper,
                          points: points,
                        ),
                      ),
                icon: Icon(
                  type == 'safety'
                      ? Icons.shield_outlined
                      : Icons.close_rounded,
                ),
                label: Text(_title(type)),
              ),
          ],
        ),
        if (supportsSnookerTracking && frame != null) ...[
          const SizedBox(height: 6),
          SnookerTacticalControls(
            snookered: snookerInPlay,
            locked: _busy,
            keyPrefix: 'shared-snooker',
            onMarkSnookered: () => _submit(
              match,
              _shotCommand(
                match.mode,
                const {'type': 'snooker_laid'},
                wrapper: wrapper,
                points: points,
              ),
            ),
            onSuccessfulEscape: () => _submit(
              match,
              _shotCommand(
                match.mode,
                const {'type': 'escape_attempt', 'successful': true},
                wrapper: wrapper,
                points: points,
              ),
            ),
            onFailedEscape: () =>
                _recordFoul(match, replay: false, escapeAttempt: true),
          ),
        ],
      ],
    );
  }

  Widget _refereeControls(
    LiveMatchSnapshot match,
    Map<String, dynamic> state,
    List<String> balls,
  ) {
    final snooker = _snookerState(match.mode, state);
    final frame = snooker?['frame'];
    final pending = frame is Map ? frame['pending'] : null;
    if (pending == 'miss_resolution') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Resolve Foul and Miss'),
          Wrap(
            spacing: 8,
            children: [
              _actionButton('Opponent plays current lie', {
                ..._refereeCommand(match.mode, {
                  'type': 'miss_resolution',
                  'choice': 'opponentPlaysLie',
                }),
              }),
              _actionButton('Striker plays again', {
                ..._refereeCommand(match.mode, {
                  'type': 'miss_resolution',
                  'choice': 'strikerPlaysAgain',
                }),
              }),
              if (frame is Map && frame['replaceFrom'] is Map)
                _actionButton(
                  'Replace and striker plays again',
                  _refereeCommand(match.mode, {
                    'type': 'miss_resolution',
                    'choice': 'replaceAndStrikerPlaysAgain',
                  }),
                ),
            ],
          ),
        ],
      );
    }
    if (pending == 'free_ball') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Free-ball decision'),
          Wrap(
            spacing: 8,
            children: [
              _actionButton(
                'Award free ball',
                _refereeCommand(match.mode, {
                  'type': 'free_ball_decision',
                  'awarded': true,
                }),
              ),
              _actionButton(
                'No free ball',
                _refereeCommand(match.mode, {
                  'type': 'free_ball_decision',
                  'awarded': false,
                }),
              ),
            ],
          ),
        ],
      );
    }
    if (pending == 'nominate_free_ball') {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Nominate the free ball'),
          Wrap(
            spacing: 8,
            children: [
              for (final ball in balls.where((item) => item != 'red'))
                _actionButton(
                  'Nominate ${_title(ball)}',
                  _refereeCommand(match.mode, {
                    'type': 'free_ball_nomination',
                    'ball': ball,
                  }),
                ),
            ],
          ),
        ],
      );
    }
    if (pending == 'respotted_striker') {
      final ids = snooker?['playerIds'];
      final slots = ids is List ? ids.length : 2;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Choose who plays the respotted black'),
          Wrap(
            spacing: 8,
            children: [
              for (var slot = 0; slot < slots; slot++)
                _actionButton(
                  'Player ${slot + 1}',
                  _refereeCommand(match.mode, {
                    'type': 'respotted_striker',
                    'slot': slot,
                  }),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        const Text('Referee actions'),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              key: const ValueKey('shared-foul'),
              onPressed: _busy ? null : () => _recordFoul(match, replay: false),
              icon: const Icon(Icons.gavel_rounded),
              label: const Text('Foul'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('shared-foul-and-miss'),
              onPressed: _busy ? null : () => _recordFoul(match, replay: true),
              icon: const Icon(Icons.gavel_rounded),
              label: const Text('Foul and Miss'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('shared-touching-ball'),
              onPressed: _busy ? null : () => _recordTouchingBall(match, balls),
              icon: const Icon(Icons.circle_outlined),
              label: const Text('Touching ball'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('shared-accidental-movement'),
              onPressed: _busy
                  ? null
                  : () => _recordAccidentalMovement(match, balls),
              icon: const Icon(Icons.warning_amber_rounded),
              label: const Text('Accidental movement'),
            ),
          ],
        ),
      ],
    );
  }

  Map<String, dynamic>? _snookerState(
    LiveGameMode mode,
    Map<String, dynamic> state,
  ) {
    if (mode == LiveGameMode.points) {
      return state['table'] is Map
          ? state['table'] as Map<String, dynamic>
          : null;
    }
    if (mode == LiveGameMode.shootout) {
      return state['snooker'] is Map
          ? state['snooker'] as Map<String, dynamic>
          : null;
    }
    return state;
  }

  Future<void> _recordFoul(
    LiveMatchSnapshot match, {
    required bool replay,
    bool escapeAttempt = false,
  }) async {
    final action = await _chooseFoulAction(
      replay: replay,
      escapeAttempt: escapeAttempt,
    );
    if (!mounted || action == null) return;
    await _submit(match, _refereeCommand(match.mode, action));
  }

  Future<Map<String, Object?>?> _chooseFoulAction({
    required bool replay,
    bool escapeAttempt = false,
  }) async {
    const kinds = [
      'failedToHitBallOn',
      'inOff',
      'wrongBall',
      'ballNotOnPotted',
      'ballOffTable',
      'cueBallOffTable',
      'pushStroke',
      'doubleHit',
      'jumpShot',
      'feetOffFloor',
      'ballNotAtRest',
      'touchingBall',
      'playedOutOfTurn',
    ];
    const balls = ['red', 'yellow', 'green', 'brown', 'blue', 'pink', 'black'];
    var kind = 'failedToHitBallOn';
    String? involved;
    var cueOff = false;
    var andMiss = replay;
    final off = <String>{};
    final potted = <String>{};
    return showDialog<Map<String, Object?>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final mustChooseInvolved = kind == 'wrongBall';
          final canReplay = kind != 'playedOutOfTurn';
          return AlertDialog(
            title: Text(
              escapeAttempt
                  ? 'Failed Escape · record foul'
                  : replay
                  ? 'Foul and Miss'
                  : 'Record foul',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: kind,
                    decoration: const InputDecoration(labelText: 'Foul type'),
                    items: [
                      for (final value in kinds)
                        DropdownMenuItem(
                          value: value,
                          child: Text(_title(value)),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      setDialogState(() {
                        kind = value;
                        involved = null;
                        off.clear();
                        potted.clear();
                        cueOff = value == 'inOff' || value == 'cueBallOffTable';
                        if (value == 'playedOutOfTurn') andMiss = false;
                      });
                    },
                  ),
                  if (mustChooseInvolved ||
                      kind == 'ballOffTable' ||
                      kind == 'ballNotOnPotted' ||
                      kind == 'touchingBall')
                    DropdownButtonFormField<String>(
                      initialValue: involved,
                      decoration: const InputDecoration(
                        labelText: 'Ball involved',
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: null,
                          child: Text('Not specified'),
                        ),
                        for (final ball in balls)
                          DropdownMenuItem(
                            value: ball,
                            child: Text(_title(ball)),
                          ),
                      ],
                      onChanged: (value) =>
                          setDialogState(() => involved = value),
                    ),
                  if (kind == 'inOff' || kind == 'cueBallOffTable')
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Cue ball off table'),
                      value: cueOff,
                      onChanged: (value) =>
                          setDialogState(() => cueOff = value),
                    ),
                  if (kind == 'ballOffTable') ...[
                    const Text('Object balls off table'),
                    Wrap(
                      children: [
                        for (final ball in balls.where((b) => b != 'red'))
                          FilterChip(
                            label: Text(_title(ball)),
                            selected: off.contains(ball),
                            onSelected: (selected) => setDialogState(
                              () => selected ? off.add(ball) : off.remove(ball),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (kind == 'ballNotOnPotted') ...[
                    const Text('Balls potted on the foul'),
                    Wrap(
                      children: [
                        for (final ball in balls)
                          FilterChip(
                            label: Text(_title(ball)),
                            selected: potted.contains(ball),
                            onSelected: (selected) => setDialogState(
                              () => selected
                                  ? potted.add(ball)
                                  : potted.remove(ball),
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (canReplay)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Foul and Miss (referee decision)'),
                      value: andMiss,
                      onChanged: (value) =>
                          setDialogState(() => andMiss = value),
                    ),
                  const Text(
                    'Penalty is calculated by the server from the incident and current ball on.',
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: mustChooseInvolved && involved == null
                    ? null
                    : () => Navigator.pop(dialogContext, {
                        'type': 'foul',
                        'kind': kind,
                        'ballInvolved': involved,
                        'cueBallOff': cueOff,
                        'objectBallsOff': off.toList()..sort(),
                        'ballsPotted': potted.toList()..sort(),
                        'andMiss': canReplay && andMiss,
                        'freeBallTaken': null,
                        'escapeAttempt': escapeAttempt,
                      }),
                child: const Text('Confirm foul'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _recordTouchingBall(
    LiveMatchSnapshot match,
    List<String> balls,
  ) async {
    final ball = await _chooseBall('Choose touching ball', balls);
    if (ball == null || !mounted) return;
    final action = {'type': 'touching_ball', 'ball': ball};
    await _submit(match, _refereeCommand(match.mode, action));
  }

  Future<void> _recordAccidentalMovement(
    LiveMatchSnapshot match,
    List<String> balls,
  ) async {
    final result = await showDialog<(bool, String?)>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Accidental movement'),
        content: const Text('Was the movement a foul, and which ball moved?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, (false, null)),
            child: const Text('Not a foul'),
          ),
          for (final ball in balls)
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, (true, ball)),
              child: Text('Foul · ${_title(ball)}'),
            ),
        ],
      ),
    );
    if (result == null || !mounted) return;
    final action = {
      'type': 'accidental_movement',
      'isFoul': result.$1,
      'ball': result.$2,
    };
    await _submit(match, _refereeCommand(match.mode, action));
  }

  Map<String, Object?> _refereeCommand(
    LiveGameMode mode,
    Map<String, Object?> action,
  ) => _shotCommand(
    mode,
    action,
    wrapper: mode == LiveGameMode.shootout,
    points: mode == LiveGameMode.points,
  );

  Future<String?> _chooseBall(String title, List<String> balls) =>
      showDialog<String>(
        context: context,
        builder: (dialogContext) => SimpleDialog(
          title: Text(title),
          children: [
            for (final ball in balls)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(dialogContext, ball),
                child: Text(_title(ball)),
              ),
          ],
        ),
      );

  Widget _multipleRedControl(
    LiveMatchSnapshot match,
    Map<String, dynamic> state, {
    required bool points,
  }) {
    final tableState = points && state['table'] is Map
        ? state['table'] as Map<String, dynamic>
        : state;
    final frame = tableState['frame'];
    final redsRemaining = frame is Map && frame['redsRemaining'] is num
        ? (frame['redsRemaining'] as num).toInt()
        : 0;
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('shared-multiple-reds'),
        onPressed: _busy || redsRemaining < 2
            ? null
            : () async {
                final annotations = await _chooseRedAnnotations(redsRemaining);
                if (!mounted || annotations == null) return;
                final action = {
                  'type': 'multiple_reds',
                  'annotations': annotations,
                };
                await _submit(
                  match,
                  points ? {'type': 'shot', 'command': action} : action,
                );
              },
        icon: const Icon(Icons.tune),
        label: Text(
          'Special action · Multiple reds ($redsRemaining remaining)',
        ),
      ),
    );
  }

  Future<List<String>?> _chooseRedAnnotations(int maximum) async {
    var count = 2;
    var annotations = <bool>[false, false];
    return showDialog<List<String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Multiple reds on one shot'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Choose the reds potted on this physical shot and annotate each pot.',
                ),
                DropdownButtonFormField<int>(
                  initialValue: count,
                  decoration: const InputDecoration(labelText: 'Reds potted'),
                  items: [
                    for (var value = 2; value <= maximum; value++)
                      DropdownMenuItem(value: value, child: Text('$value')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setDialogState(() {
                      count = value;
                      annotations = [
                        ...annotations.take(value),
                        ...List<bool>.filled(
                          math.max(0, value - annotations.length),
                          false,
                        ),
                      ];
                    });
                  },
                ),
                for (var index = 0; index < count; index++)
                  DropdownButtonFormField<bool>(
                    initialValue: annotations[index],
                    decoration: InputDecoration(labelText: 'Red ${index + 1}'),
                    items: const [
                      DropdownMenuItem(
                        value: false,
                        child: Text('Intentional'),
                      ),
                      DropdownMenuItem(value: true, child: Text('Fluked')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setDialogState(() => annotations[index] = value);
                      }
                    },
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                annotations
                    .take(count)
                    .map((isFluke) => isFluke ? 'fluke' : 'intentional')
                    .toList(),
              ),
              child: const Text('Record one shot'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _centuryControls(
    LiveMatchSnapshot match,
    Map<String, dynamic> state,
    List<String> balls,
  ) {
    final pendingYellow = state['pendingYellowDecision'] == true;
    if (pendingYellow) {
      return Wrap(
        spacing: 8,
        children: [
          _actionButton('Respot all colours', {
            'type': 'yellow_decision',
            'respotColours': true,
          }),
          _actionButton('Leave colours off', {
            'type': 'yellow_decision',
            'respotColours': false,
          }),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final ball in balls.where((item) => item != 'red'))
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () => _submit(match, {'type': 'pot', 'ball': ball}),
                child: Text('Pot ${_title(ball)}'),
              ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _submit(match, {'type': 'pot', 'ball': 'red'}),
              child: const Text('Pot Red'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _submit(match, {'type': 'miss'}),
              child: const Text('Miss'),
            ),
            OutlinedButton(
              onPressed: _busy
                  ? null
                  : () => _submit(match, {'type': 'red_miss'}),
              child: const Text('Red miss'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            const Text('Foul involved ball'),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButton<String>(
                isExpanded: true,
                value: _selectedCenturyFoulBall,
                hint: const Text('Optional'),
                items: [
                  for (final ball in balls)
                    DropdownMenuItem(value: ball, child: Text(_title(ball))),
                ],
                onChanged: _busy
                    ? null
                    : (value) =>
                          setState(() => _selectedCenturyFoulBall = value),
              ),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _submit(match, {
                      'type': 'foul',
                      if (_selectedCenturyFoulBall != null)
                        'ballInvolved': _selectedCenturyFoulBall,
                    }),
              child: const Text('Record foul'),
            ),
          ],
        ),
        if (match.mode == LiveGameMode.century)
          OutlinedButton(
            onPressed: _busy
                ? null
                : () => _submit(match, {'type': 'end_match'}),
            child: const Text('End match'),
          ),
      ],
    );
  }

  Widget _actionButton(String label, Map<String, Object?> command) =>
      OutlinedButton.icon(
        onPressed: _busy ? null : () => _submitCommand(command),
        icon: Icon(_actionIcon(label)),
        label: Text(label),
      );

  Future<void> _submitCommand(Map<String, Object?> command) async {
    final match = _lastSnapshot;
    if (match != null) await _submit(match, command);
  }

  Future<void> _submit(
    LiveMatchSnapshot match,
    Map<String, Object?> command,
  ) async {
    if (_busy || match.canonicalState == null) return;
    final commandJson = _json(command);
    final signature = commandJson.toString();
    if (_pendingCommandSignature != signature || _pendingKey == null) {
      _pendingCommandSignature = signature;
      _pendingKey = _newUuidV4();
    }
    final isShootoutTick =
        match.mode == LiveGameMode.shootout && command['type'] == 'tick';
    var retryTick = false;
    if (isShootoutTick) _shootoutTickInFlight = true;
    setState(() {
      _busy = true;
      _requestError = null;
    });
    try {
      await widget.matches.appendEvent(
        matchId: match.id,
        expectedSequence: match.sequence,
        idempotencyKey: _pendingKey!,
        eventType: 'scoring_action',
        payload: commandJson,
      );
      _pendingKey = null;
      _pendingCommandSignature = null;
    } catch (error) {
      _requestError = error;
      retryTick = isShootoutTick;
    } finally {
      if (isShootoutTick) _shootoutTickInFlight = false;
      if (mounted) setState(() => _busy = false);
      if (retryTick && mounted && match.canonicalState != null) {
        _shootoutTickTag = null;
        _scheduleShootoutTick(
          match,
          match.canonicalState!,
          retryDelay: const Duration(seconds: 1),
        );
      }
    }
  }

  Future<void> _refresh() async {
    if (_busy || _refreshing) return;
    setState(() {
      _refreshing = true;
      _requestError = null;
    });
    try {
      final latest = await widget.matches.read(widget.matchId);
      if (mounted) setState(() => _lastSnapshot = latest);
    } catch (error) {
      if (mounted) setState(() => _requestError = error);
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  void _scheduleShootoutTick(
    LiveMatchSnapshot match,
    Map<String, dynamic> state, {
    Duration retryDelay = Duration.zero,
  }) {
    if (match.status != LiveMatchStatus.live) return;
    if (_shootoutTickInFlight) return;
    final deadline = shootoutTickDeadlineMilliseconds(state);
    if (deadline == null) return;
    final tag = '${match.id}:${match.sequence}:$deadline';
    if (_shootoutTickTag == tag && _shootoutTickTimer != null) return;
    _shootoutTickTimer?.cancel();
    _shootoutTickTag = tag;
    final localNow = DateTime.now().millisecondsSinceEpoch;
    // A small post-deadline cushion prevents clock skew from sending an early
    // no-op command. The Edge reducer still decides whether the deadline passed.
    final wait = retryDelay == Duration.zero
        ? Duration(milliseconds: math.max(0, deadline - localNow) + 500)
        : retryDelay;
    _shootoutTickTimer = Timer(wait, () {
      _shootoutTickTimer = null;
      if (!mounted) return;
      unawaited(_submit(match, const {'type': 'tick'}));
    });
  }

  Widget _errorBanner(Object error) => Card(
    color: PotiqColors.danger.withValues(alpha: .14),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          const Icon(Icons.sync_problem, color: PotiqColors.danger),
          const SizedBox(width: 10),
          Expanded(child: Text('Action or live update failed: $error')),
          TextButton(onPressed: _refresh, child: const Text('Retry')),
        ],
      ),
    ),
  );

  Map<String, Object?> _shotCommand(
    LiveGameMode mode,
    Map<String, Object?> action, {
    required bool wrapper,
    bool points = false,
  }) {
    final command = points ? {'type': 'shot', 'command': action} : action;
    return wrapper && !points ? {'type': 'shot', 'action': command} : command;
  }

  Map<String, Object?> _undoCommand(LiveGameMode mode) => switch (mode) {
    LiveGameMode.shootout => {'type': 'undo'},
    LiveGameMode.points => {'type': 'undo'},
    _ => {'type': 'undo'},
  };

  Map<String, Object?> _pointsFlukeCommand(Map<String, dynamic> state) {
    final current = state['flukeArmed'] == true;
    return {'type': 'set_fluke_marker', 'enabled': !current};
  }

  Map<String, Object?>? _breakOffCommand(Map<String, dynamic> state) {
    final events = state['events'];
    if (events is List) {
      final currentFrame = state['ledger'] is Map
          ? (state['ledger'] as Map)['frame']
          : null;
      final shots = events
          .whereType<Map>()
          .where(
            (event) =>
                event['frame'] == currentFrame && event['type'] == 'shot',
          )
          .toList();
      if (shots.length == 1 && shots.first['id'] is String) {
        return {'type': 'mark_break_off', 'openingEventId': shots.first['id']};
      }
    }
    return null;
  }
}

class _PointsFinalBillDialog extends StatefulWidget {
  const _PointsFinalBillDialog({required this.currencyCode});

  final String currencyCode;

  @override
  State<_PointsFinalBillDialog> createState() => _PointsFinalBillDialogState();
}

class _PointsFinalBillDialogState extends State<_PointsFinalBillDialog> {
  final _amount = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Actual club/table bill'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          key: const ValueKey('points-final-bill-field'),
          controller: _amount,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Amount (${widget.currencyCode})',
            helperText: 'Enter up to 2 decimal places.',
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: PotiqColors.danger),
            ),
          ),
      ],
    ),
    actions: [
      TextButton(
        key: const ValueKey('points-final-bill-cancel'),
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        key: const ValueKey('points-final-bill-submit'),
        onPressed: () {
          final amount = _currencyAmountToMinorUnits(_amount.text);
          if (amount == null) {
            setState(
              () => _error =
                  'Enter a non-negative ${widget.currencyCode} amount with no more than 2 decimal places.',
            );
            return;
          }
          Navigator.pop(context, amount);
        },
        child: const Text('Enter bill'),
      ),
    ],
  );
}

int? _currencyAmountToMinorUnits(String input) {
  final value = input.trim();
  final match = RegExp(r'^(\d+)(?:\.(\d{1,2}))?$').firstMatch(value);
  if (match == null) return null;
  final whole = BigInt.tryParse(match.group(1)!);
  if (whole == null) return null;
  final fraction = (match.group(2) ?? '').padRight(2, '0');
  final minorUnits =
      whole * BigInt.from(100) +
      BigInt.tryParse(fraction.isEmpty ? '0' : fraction)!;
  const maximumSafeInteger = 9007199254740991;
  if (minorUnits > BigInt.from(maximumSafeInteger)) return null;
  return minorUnits.toInt();
}

class _PointsRatesDialog extends StatefulWidget {
  const _PointsRatesDialog({
    required this.pointValueMinor,
    required this.tPerPlayer,
    required this.tRateChangeUsed,
  });

  final int pointValueMinor;
  final int tPerPlayer;
  final bool tRateChangeUsed;

  @override
  State<_PointsRatesDialog> createState() => _PointsRatesDialogState();
}

class _PointsRatesDialogState extends State<_PointsRatesDialog> {
  late final TextEditingController _pointValue;
  late final TextEditingController _tPerPlayer;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pointValue = TextEditingController(text: '${widget.pointValueMinor}');
    _tPerPlayer = TextEditingController(text: '${widget.tPerPlayer}');
  }

  @override
  void dispose() {
    _pointValue.dispose();
    _tPerPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Next-frame Points rates'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _pointValue,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Value per point in minor units',
            ),
          ),
          TextField(
            controller: _tPerPlayer,
            keyboardType: TextInputType.number,
            enabled: !widget.tRateChangeUsed,
            decoration: const InputDecoration(
              labelText: 'T deduction per player',
              helperText: 'One prospective T-rate change is allowed per match.',
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: const TextStyle(color: PotiqColors.danger),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final value = int.tryParse(_pointValue.text.trim());
          final t = int.tryParse(_tPerPlayer.text.trim());
          if (value == null || value <= 0 || t == null || t < 0) {
            setState(
              () => _error = 'Enter a positive point value and a non-negative T deduction.',
            );
            return;
          }
          Navigator.pop(context, (value, t));
        },
        child: const Text('Apply next frame'),
      ),
    ],
  );
}

class _CanonicalScoreboard extends StatelessWidget {
  const _CanonicalScoreboard({required this.match, required this.state});
  final LiveMatchSnapshot match;
  final Map<String, dynamic> state;

  @override
  Widget build(BuildContext context) {
    final rows = _scoreRows(match, state);
    if (rows.isEmpty) {
      return const Text(
        'Verified state is available; no score projection is defined for this snapshot yet.',
      );
    }
    final pointsTurnOrder = state['turnOrder'];
    final pointsTurnIndex = state['turnIndex'];
    final currentPointsPlayerId =
        match.mode == LiveGameMode.points &&
            pointsTurnOrder is List &&
            pointsTurnIndex is int &&
            pointsTurnIndex >= 0 &&
            pointsTurnIndex < pointsTurnOrder.length
        ? pointsTurnOrder[pointsTurnIndex] as String?
        : null;
    final pointsShotStartMs = match.mode == LiveGameMode.points
        ? pointsShotStartedAtMs(state)
        : null;
    final eventTimerAnchor = sharedLiveEventTimerAnchor(match);
    return Column(
      children: [
        if (eventTimerAnchor != null)
          _SharedEventEntryTimeDisplay(anchor: eventTimerAnchor),
        if (pointsShotStartMs != null)
          _PointsShotTimeDisplay(startedAtMs: pointsShotStartMs),
        for (final row in rows)
          Builder(
            builder: (context) {
              final isPointsSeat =
                  match.mode == LiveGameMode.points && row.$4 != null;
              final isAtTable =
                  row.$4 != null && row.$4 == currentPointsPlayerId;
              final tile = ListTile(
                dense: true,
                title: isAtTable
                    ? Row(
                        children: [
                          Expanded(child: Text(row.$1)),
                          const SizedBox(width: 8),
                          const Text(
                            'At the table',
                            style: TextStyle(
                              color: PotiqColors.emerald,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      )
                    : Text(row.$1),
                trailing: Text(
                  row.$2,
                  style: TextStyle(
                    color: row.$3 == null
                        ? PotiqColors.textPrimary
                        : row.$3! > 0
                        ? PotiqColors.emerald
                        : row.$3! < 0
                        ? PotiqColors.danger
                        : PotiqColors.textSecondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
              return Card(
                color: isPointsSeat
                    ? Colors.transparent
                    : isAtTable
                    ? PotiqColors.emerald.withValues(alpha: .1)
                    : PotiqColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: isPointsSeat
                      ? BorderSide.none
                      : BorderSide(
                          color: isAtTable
                              ? PotiqColors.emerald
                              : PotiqColors.borderSubtle,
                        ),
                ),
                child: isPointsSeat
                    ? AnimatedContainer(
                        key: ValueKey('shared-points-seat-${row.$4}'),
                        duration: const Duration(milliseconds: 240),
                        curve: Curves.easeInOut,
                        decoration: BoxDecoration(
                          color: isAtTable
                              ? PotiqColors.emerald.withValues(alpha: .1)
                              : PotiqColors.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isAtTable
                                ? PotiqColors.emerald
                                : PotiqColors.borderSubtle,
                          ),
                        ),
                        child: tile,
                      )
                    : tile,
              );
            },
          ),
      ],
    );
  }
}

enum SharedLiveEventTimerSource { scoringAction, matchStart }

class SharedLiveEventTimerAnchor {
  const SharedLiveEventTimerAnchor({
    required this.startedAt,
    required this.source,
  });

  final DateTime startedAt;
  final SharedLiveEventTimerSource source;
}

/// Finds the latest effective persisted scoring-event timestamp for shared
/// modes whose reducers do not record physical-shot timing. Undo events and
/// their referenced actions are excluded, so a reversed action is never used
/// as the timer anchor.
SharedLiveEventTimerAnchor? sharedLiveEventTimerAnchor(
  LiveMatchSnapshot match,
) {
  const timedModes = {
    LiveGameMode.standardSnooker,
    LiveGameMode.doublesV1,
    LiveGameMode.doublesV2,
    LiveGameMode.century,
    LiveGameMode.teamCentury,
  };
  if (!timedModes.contains(match.mode) ||
      match.status != LiveMatchStatus.live) {
    return null;
  }

  final undoneEventIds = <String>{};
  final undoneIdempotencyKeys = <String>{};
  for (final event in match.events) {
    final referencedId = event.referenceEventId;
    if (referencedId != null) undoneEventIds.add(referencedId);
    final audit = event.payload['audit'];
    if (audit is Map) {
      final target = audit['undoesEventId'];
      if (target is String) undoneIdempotencyKeys.add(target);
    }
  }

  final scoringActions = match.events
      .where((event) => event.type == 'scoring_action')
      .toList(growable: false);
  final effective = scoringActions
      .where((event) {
        if (event.referenceEventId != null ||
            undoneEventIds.contains(event.id) ||
            undoneIdempotencyKeys.contains(event.idempotencyKey)) {
          return false;
        }
        final audit = event.payload['audit'];
        return !(audit is Map && audit['undoesEventId'] is String);
      })
      .fold<LiveMatchEvent?>(
        null,
        (latest, event) =>
            latest == null || event.sequence > latest.sequence ? event : latest,
      );

  if (effective != null) {
    final createdAt = effective.createdAt;
    if (createdAt == null) return null;
    return SharedLiveEventTimerAnchor(
      startedAt: createdAt,
      source: SharedLiveEventTimerSource.scoringAction,
    );
  }

  final startedAt = match.startedAt;
  return startedAt == null
      ? null
      : SharedLiveEventTimerAnchor(
          startedAt: startedAt,
          source: SharedLiveEventTimerSource.matchStart,
        );
}

class _SharedEventEntryTimeDisplay extends StatefulWidget {
  const _SharedEventEntryTimeDisplay({required this.anchor});

  final SharedLiveEventTimerAnchor anchor;

  @override
  State<_SharedEventEntryTimeDisplay> createState() =>
      _SharedEventEntryTimeDisplayState();
}

class _SharedEventEntryTimeDisplayState
    extends State<_SharedEventEntryTimeDisplay>
    with WidgetsBindingObserver {
  Timer? _timer;
  late int _elapsedSeconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _elapsedSeconds = _elapsedNow();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  @override
  void didUpdateWidget(covariant _SharedEventEntryTimeDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A same-anchor canonical refresh can follow a reconnect or app resume.
    // Recalculate from the persisted timestamp even when it did not change.
    _refreshFromAnchor();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshFromAnchor();
  }

  int _elapsedNow() => _elapsedSecondsFromAnchor(
    DateTime.now().millisecondsSinceEpoch,
    widget.anchor.startedAt.millisecondsSinceEpoch,
  );

  void _refreshFromAnchor() {
    final elapsed = _elapsedNow();
    if (mounted && elapsed != _elapsedSeconds) {
      setState(() => _elapsedSeconds = elapsed);
    } else {
      _elapsedSeconds = elapsed;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label =
        widget.anchor.source == SharedLiveEventTimerSource.scoringAction
        ? 'Since last scoring event'
        : 'Since match start';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        key: const ValueKey('shared-event-entry-timer'),
        children: [
          ShotTimerDisplay(
            elapsed: Duration(seconds: _elapsedSeconds),
            size: 54,
          ),
          const SizedBox(width: 8),
          Text(label),
        ],
      ),
    );
  }
}

/// Returns the server-timestamped start of the current physical Points shot.
///
/// Points projections are reconstructed from their immutable event stream, so
/// using the latest effective shot event survives refresh and reconnect without
/// inventing a new client-side start time. Frame-start and opening timestamps
/// cover the first shot of a frame or match.
int? pointsShotStartedAtMs(Map<String, dynamic> state) {
  final ledger = state['ledger'];
  if (ledger is! Map ||
      ledger['frameBoundary'] == true ||
      ledger['matchEnded'] == true) {
    return null;
  }
  final table = state['table'];
  final frame = table is Map ? table['frame'] : null;
  final pending = frame is Map ? frame['pending'] : null;
  if (pending != null && pending != 'none') return null;

  final currentFrame = ledger['frame'];
  final events = state['events'];
  if (currentFrame is num && events is List) {
    final undone = <String>{};
    for (final event in events.whereType<Map>()) {
      final target = event['undoesEventId'];
      if (event['type'] == 'undo' && target is String) undone.add(target);
    }
    int? latestStart;
    for (final event in events.whereType<Map>()) {
      if (event['frame'] != currentFrame) continue;
      final type = event['type'];
      if (type != 'shot' && type != 'frame_started') continue;
      final id = event['id'];
      if (id is String && undone.contains(id)) continue;
      final atMs = event['atMs'];
      if (atMs is num) latestStart = atMs.toInt();
    }
    if (latestStart != null) return latestStart;
  }

  final createdAtMs = state['createdAtMs'];
  return createdAtMs is num ? createdAtMs.toInt() : null;
}

/// Calculates elapsed whole seconds from persisted server time and a clock.
int pointsShotElapsedSeconds({required int nowMs, required int startedAtMs}) =>
    _elapsedSecondsFromAnchor(nowMs, startedAtMs);

int _elapsedSecondsFromAnchor(int nowMs, int startedAtMs) =>
    nowMs <= startedAtMs ? 0 : (nowMs - startedAtMs) ~/ 1000;

class _PointsShotTimeDisplay extends StatefulWidget {
  const _PointsShotTimeDisplay({required this.startedAtMs});

  final int startedAtMs;

  @override
  State<_PointsShotTimeDisplay> createState() => _PointsShotTimeDisplayState();
}

class _PointsShotTimeDisplayState extends State<_PointsShotTimeDisplay>
    with WidgetsBindingObserver {
  Timer? _timer;
  late int _elapsedSeconds;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _elapsedSeconds = _elapsedNow();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _elapsedSeconds++);
    });
  }

  @override
  void didUpdateWidget(covariant _PointsShotTimeDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Realtime can deliver the same last-shot event after reconnect. The
    // persisted anchor remains authoritative, but elapsed time must catch up.
    _refreshFromAnchor();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshFromAnchor();
  }

  int _elapsedNow() => pointsShotElapsedSeconds(
    nowMs: DateTime.now().millisecondsSinceEpoch,
    startedAtMs: widget.startedAtMs,
  );

  void _refreshFromAnchor() {
    final elapsed = _elapsedNow();
    if (mounted && elapsed != _elapsedSeconds) {
      setState(() => _elapsedSeconds = elapsed);
    } else {
      _elapsedSeconds = elapsed;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        key: const ValueKey('shared-points-shot-time'),
        children: [
          ShotTimerDisplay(
            elapsed: Duration(seconds: _elapsedSeconds),
            size: 54,
          ),
          const SizedBox(width: 8),
          const Text('Shot timer'),
        ],
      ),
    );
  }
}

class _ReadOnlyScoreboardRoute extends StatelessWidget {
  const _ReadOnlyScoreboardRoute({required this.match, required this.state});
  final LiveMatchSnapshot match;
  final Map<String, dynamic> state;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Read-only scoreboard')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('Independent display · scoring controls are not shown.'),
          const SizedBox(height: 12),
          _CanonicalScoreboard(match: match, state: state),
        ],
      ),
    ),
  );
}

List<(String, String, int?, String?)> _scoreRows(
  LiveMatchSnapshot match,
  Map<String, dynamic> state,
) {
  final rows = <(String, String, int?, String?)>[];
  String nameFor(String id) =>
      match.participants
          .where((participant) => participant.userId == id)
          .firstOrNull
          ?.userId ??
      id;
  if (match.mode == LiveGameMode.century ||
      match.mode == LiveGameMode.teamCentury) {
    final players = state['players'];
    if (players is List) {
      for (final item in players.whereType<Map>()) {
        final id = '${item['id'] ?? ''}';
        final name = item['name'] is String
            ? item['name'] as String
            : nameFor(id);
        final score = item['score'];
        if (score is num) rows.add((name, '${score.toInt()}', null, null));
      }
    }
  } else if (match.mode == LiveGameMode.points) {
    final ledger = state['ledger'];
    if (ledger is Map) {
      final players = ledger['players'];
      if (players is List) {
        for (final (seatNumber, id, item) in _pointsPlayersBySeat(ledger)) {
          final balance = item['balance'];
          if (balance is num) {
            final value = balance.toInt();
            rows.add((
              'Seat $seatNumber · ${item['name'] is String ? item['name'] as String : nameFor(id)}',
              _signed(value),
              value,
              id,
            ));
          }
        }
      }
      final t = ledger['tBalance'];
      if (t is num) rows.add(('T', _signed(t.toInt()), t.toInt(), null));
      final scores = ledger['currentFrameScores'];
      if (scores is Map) {
        for (final (_, id, _) in _pointsPlayersBySeat(ledger)) {
          if (!scores.containsKey(id)) continue;
          final value = scores[id];
          if (value is num) {
            rows.add((
              '${nameFor(id)} · frame',
              '${value.toInt()}',
              null,
              null,
            ));
          }
        }
      }
    }
  } else {
    final snooker =
        match.mode == LiveGameMode.shootout && state['snooker'] is Map
        ? state['snooker'] as Map
        : state;
    final frame = snooker['frame'];
    final playerIds = snooker['playerIds'];
    final wins = snooker['frameWins'];
    if (frame is Map && playerIds is List) {
      final scores = frame['scores'];
      if (scores is List) {
        for (var index = 0; index < scores.length; index++) {
          final id = index < playerIds.length
              ? '${playerIds[index]}'
              : 'Slot ${index + 1}';
          final score = scores[index];
          if (score is num) {
            final matchWins = wins is List && index < wins.length
                ? wins[index]
                : null;
            final label = matchWins is num
                ? '${score.toInt()} · ${matchWins.toInt()} frames'
                : '${score.toInt()}';
            rows.add((nameFor(id), label, null, null));
          }
        }
      }
    }
  }
  return rows;
}

bool _hasSharedPointsSettlement(Map<String, dynamic> state) {
  final ledger = state['ledger'];
  return ledger is Map &&
      ledger['matchEnded'] == true &&
      state['clubBillAllocation'] is Map;
}

/// Returns active Points players in their fixed visible order. Legacy
/// snapshots derive seats from the persisted opening order; current states
/// carry the authoritative seat assignment through joins and departures.
List<(int, String, Map)> _pointsPlayersBySeat(Map ledger) {
  final players = ledger['players'];
  if (players is! List) return const [];
  final byId = <String, Map>{
    for (final item in players.whereType<Map>())
      if (item['id'] is String) item['id'] as String: item,
  };
  final rawOrder = ledger['seatOrder'];
  final order = rawOrder is List
      ? rawOrder.whereType<String>().toList()
      : byId.keys.toList();
  final numbers = <String, int>{};
  final rawNumbers = ledger['seatNumbers'];
  if (rawNumbers is Map) {
    for (final entry in rawNumbers.entries) {
      if (entry.key is String && entry.value is num) {
        numbers[entry.key as String] = (entry.value as num).toInt();
      }
    }
  } else {
    final occupied = <int>{};
    for (var index = 0; index < order.length; index++) {
      final id = order[index];
      final player = byId[id];
      if (player == null) continue;
      final preferred = index + 1;
      if (player['active'] != true) {
        numbers[id] = preferred <= 12 ? preferred : 1;
      } else {
        final seat = preferred <= 12 && !occupied.contains(preferred)
            ? preferred
            : List<int>.generate(
                12,
                (seatIndex) => seatIndex + 1,
              ).firstWhere((value) => !occupied.contains(value));
        numbers[id] = seat;
        occupied.add(seat);
      }
    }
  }
  final result = <(int, String, Map)>[];
  for (final entry in byId.entries) {
    if (entry.value['active'] != true) continue;
    final orderIndex = order.indexWhere((id) => id == entry.key);
    final seat = numbers[entry.key] ?? (orderIndex < 0 ? 13 : orderIndex + 1);
    result.add((seat, entry.key, entry.value));
  }
  result.sort((a, b) => a.$1.compareTo(b.$1));
  return result;
}

class _SharedPointsFinalSettlementScreen extends StatelessWidget {
  const _SharedPointsFinalSettlementScreen({
    required this.match,
    required this.state,
  });

  final LiveMatchSnapshot match;
  final Map<String, dynamic> state;

  @override
  Widget build(BuildContext context) {
    final ledger = state['ledger'] as Map;
    final allocation = state['clubBillAllocation'] as Map;
    final currency =
        state['clubBillCurrency'] as String? ??
        ledger['currency'] as String? ??
        '---';
    final bill = state['clubBillMinorUnits'] as int? ?? 0;
    final rawPayables = allocation['amountDueByPlayer'] as Map? ?? const {};
    final payable = <String, int>{
      for (final entry in rawPayables.entries)
        if (entry.key is String &&
            entry.value is num &&
            (entry.value as num) > 0)
          entry.key as String: (entry.value as num).toInt(),
    };
    final playerRows = _pointsPlayersBySeat(ledger);
    final playersById = <String, Map>{
      for (final (_, id, player) in playerRows) id: player,
    };
    final seats = [for (final (_, id, _) in playerRows) id];
    final rows = payable.entries.toList()
      ..sort((a, b) => seats.indexOf(a.key).compareTo(seats.indexOf(b.key)));
    final totalPayable = rows.fold<int>(0, (sum, row) => sum + row.value);
    final shortfall = allocation['totalShortfall'] as int? ?? 0;
    final discount = allocation['totalDiscount'] as int? ?? 0;
    final totalDeficits = allocation['totalDeficits'] as int? ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Final settlement')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${match.mode.wireValue} · completed',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          _sharedSettlementMetric('Actual bill', currency, bill),
          _sharedSettlementMetric(
            'Negative balance pool',
            currency,
            totalDeficits,
          ),
          _sharedSettlementMetric(
            'Player payable total',
            currency,
            totalPayable,
          ),
          _sharedSettlementMetric('Surplus redistributed', currency, discount),
          _sharedSettlementMetric('Bill shortfall', currency, shortfall),
          const SizedBox(height: 12),
          Text(
            'Final payable amounts',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (rows.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'No eligible negative-balance player has an amount due.',
                ),
              ),
            ),
          for (final row in rows)
            ListTile(
              title: Text(
                '${row.key.isEmpty ? '' : 'Seat ${seats.indexOf(row.key) + 1} · '}${playersById[row.key]?['name'] ?? row.key}',
              ),
              trailing: Text(
                '$currency ${_formatMinorAmount(row.value)}',
                style: const TextStyle(
                  color: PotiqColors.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          if (shortfall > 0)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'Bill shortfall: $currency ${_formatMinorAmount(shortfall)}. Original negative-balance amounts remain unchanged; no positive or zero-balance player is charged.',
                ),
              ),
            ),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Table Bank (T) is separate and excluded from the club bill and payable list.',
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Match ID · ${match.id}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

Widget _sharedSettlementMetric(String label, String currency, int minorUnits) =>
    Card(
      child: ListTile(
        dense: true,
        title: Text(label),
        trailing: Text('$currency ${_formatMinorAmount(minorUnits)}'),
      ),
    );

String _formatMinorAmount(int minorUnits) =>
    (minorUnits / 100).toStringAsFixed(2);

String _signed(int value) => value > 0
    ? '+$value'
    : value < 0
    ? '−${value.abs()}'
    : '0';
int? shootoutTickDeadlineMilliseconds(Map<String, dynamic> state) {
  if (state['status'] != 'live') return null;
  final startedAt = state['startedAtMs'];
  final duration = state['durationMinutes'];
  int? overallDeadline;
  if (startedAt is num && duration is num) {
    overallDeadline = startedAt.toInt() + duration.toInt() * 60000;
  }
  final snooker = state['snooker'];
  final frame = snooker is Map ? snooker['frame'] : null;
  final pending =
      frame is Map && frame['pending'] != null && frame['pending'] != 'none';
  final transition = state['transitionUntilMs'];
  final shotStarted = state['shotStartedAtMs'];
  int? turnDeadline;
  if (!pending) {
    if (transition is num) {
      turnDeadline = transition.toInt() + 15000;
    } else if (shotStarted is num) {
      turnDeadline = shotStarted.toInt() + 15000;
    }
  }
  if (overallDeadline == null) return turnDeadline;
  if (turnDeadline == null) return overallDeadline;
  return math.min(overallDeadline, turnDeadline);
}

String _modeName(LiveGameMode mode) => switch (mode) {
  LiveGameMode.standardSnooker => 'Standard Snooker',
  LiveGameMode.doublesV1 => 'Doubles V1',
  LiveGameMode.doublesV2 => 'Doubles V2',
  LiveGameMode.century => 'Century',
  LiveGameMode.teamCentury => 'Team Century',
  LiveGameMode.shootout => 'Shootout',
  LiveGameMode.points => 'Points',
};
RulebookMode _rulebookMode(LiveMatchSnapshot match) => switch (match.mode) {
  LiveGameMode.standardSnooker => RulebookMode.standard,
  LiveGameMode.doublesV1 => RulebookMode.doublesV1,
  LiveGameMode.doublesV2 => RulebookMode.doublesV2,
  LiveGameMode.century => RulebookMode.century,
  LiveGameMode.teamCentury => RulebookMode.teamCentury,
  LiveGameMode.points => RulebookMode.points,
  LiveGameMode.shootout =>
    match.settings['durationMinutes'] == null
        ? RulebookMode.shootoutUnlimited
        : RulebookMode.shootoutTimed,
};
String _title(String value) => value[0].toUpperCase() + value.substring(1);

IconData _actionIcon(String label) {
  final action = label.toLowerCase();
  if (action.contains('foul')) return Icons.gavel_rounded;
  if (action.contains('miss')) return Icons.close_rounded;
  if (action.contains('safety')) return Icons.shield_outlined;
  if (action.contains('fluke')) return Icons.auto_awesome_outlined;
  if (action.contains('break-off')) return Icons.sports_outlined;
  if (action.contains('red')) return Icons.filter_2_rounded;
  if (action.contains('nominate') || action.contains('ball')) {
    return Icons.circle_outlined;
  }
  if (action.contains('replace') || action.contains('again')) {
    return Icons.replay_rounded;
  }
  if (action.contains('respot') || action.contains('colour')) {
    return Icons.refresh_rounded;
  }
  if (action.contains('player')) return Icons.person_outline_rounded;
  return Icons.check_circle_outline_rounded;
}

Map<String, dynamic> _json(Map<String, Object?> source) => {
  for (final entry in source.entries)
    entry.key: entry.value is Map<String, Object?>
        ? _json(entry.value as Map<String, Object?>)
        : entry.value,
};
String _newUuidV4() {
  final random = math.Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  final value = bytes
      .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
      .join();
  return '${value.substring(0, 8)}-${value.substring(8, 12)}-${value.substring(12, 16)}-${value.substring(16, 20)}-${value.substring(20)}';
}
