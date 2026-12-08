import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../../snooker/data/match_records.dart' show describeAction, newEntityId;
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';
import '../../snooker/domain/snooker_engine.dart';
import '../../snooker/presentation/snooker_foul_decision_sheet.dart';
import '../../snooker/presentation/shot_timer_display.dart';
import '../../snooker/presentation/snooker_tactical_controls.dart';
import '../data/points_match_repository.dart';
import '../domain/points_game.dart';
import '../domain/points_club_bill.dart';
import '../domain/points_settlement.dart';
import '../../snooker/presentation/ball_style.dart';
import '../../live_match/presentation/dedicated_scoreboard_screen.dart';
import '../../live_match/presentation/local_mode_scoreboard_mappers.dart';
import 'points_balance_text.dart';
import 'points_settlement_panel.dart';

class PointsModeScreen extends StatelessWidget {
  const PointsModeScreen({
    super.key,
    required this.accountId,
    required this.displayName,
    required this.store,
    this.seatRandom,
    this.runShotClockTicker = true,
    this.clock,
  });
  final String accountId;
  final String displayName;
  final PointsMatchRepository store;
  final Random? seatRandom;
  final bool runShotClockTicker;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Points Mode'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.points)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Multi-player snooker with frame-by-frame circular settlement.',
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('Start Points match'),
          onPressed: () async {
            final match = await Navigator.of(context).push<PointsGameState>(
              MaterialPageRoute(
                builder: (_) => PointsSetupScreen(
                  accountId: accountId,
                  displayName: displayName,
                  store: store,
                  seatRandom: seatRandom,
                ),
              ),
            );
            if (match != null && context.mounted) {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => PointsLiveScreen(
                    match: match,
                    store: store,
                    runShotClockTicker: runShotClockTicker,
                    clock: clock,
                  ),
                ),
              );
            }
          },
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.history),
          label: const Text('Points history'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PointsHistoryScreen(store: store),
            ),
          ),
        ),
        const SizedBox(height: 20),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              'Matches are saved on this device as you score. Remote Points Mode sync is not configured because it needs an approved Supabase schema.',
            ),
          ),
        ),
      ],
    ),
  );
}

class PointsSetupScreen extends StatefulWidget {
  const PointsSetupScreen({
    super.key,
    required this.accountId,
    required this.displayName,
    required this.store,
    this.seatRandom,
  });
  final String accountId;
  final String displayName;
  final PointsMatchRepository store;
  final Random? seatRandom;
  @override
  State<PointsSetupScreen> createState() => _PointsSetupScreenState();
}

class _PointsSetupScreenState extends State<PointsSetupScreen> {
  final _players = <TextEditingController>[];
  final _frames = TextEditingController(text: '3');
  final _rate = TextEditingController(text: '20');
  final _t = TextEditingController(text: '0');
  String _currency = 'PKR';
  String? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _players.add(TextEditingController(text: widget.displayName));
    _players.add(TextEditingController());
  }

  @override
  void dispose() {
    for (final controller in _players) {
      controller.dispose();
    }
    _frames.dispose();
    _rate.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('New Points match'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.points)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Players (${_players.length}/12)',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (var i = 0; i < _players.length; i++)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: _players[i],
              decoration: InputDecoration(
                labelText: 'Player ${i + 1}',
                suffixIcon: _players.length > 2
                    ? IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => setState(() {
                          _players.removeAt(i).dispose();
                        }),
                      )
                    : null,
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _players.length == 12
                ? null
                : () => setState(() => _players.add(TextEditingController())),
            icon: const Icon(Icons.person_add_alt_1),
            label: const Text('Add player'),
          ),
        ),
        TextField(
          controller: _frames,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Planned frames'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 8),
        DropdownButtonFormField<String>(
          initialValue: _currency,
          decoration: const InputDecoration(labelText: 'Currency'),
          items: const [
            DropdownMenuItem(value: 'PKR', child: Text('PKR')),
            DropdownMenuItem(value: 'AED', child: Text('AED')),
            DropdownMenuItem(value: 'USD', child: Text('USD')),
          ],
          onChanged: (v) => setState(() => _currency = v ?? 'PKR'),
        ),
        TextField(
          controller: _rate,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Value per point ($_currency)',
          ),
        ),
        TextField(
          controller: _t,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'T deduction per active player per frame (points)',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Text(
              'Table Bank (T) is a separate points account. T is excluded from the actual club bill and is never converted into table money.',
            ),
          ),
        ),
        ExpansionTile(
          key: const Key('points-t-estimate'),
          title: const Text('Estimate planned T contributions'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(_tEstimate()),
            ),
          ],
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              _error!,
              style: const TextStyle(color: PotiqColors.danger),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _saving ? null : _create,
          child: Text(_saving ? 'Saving…' : 'Create match'),
        ),
      ],
    ),
  );

  Future<void> _create() async {
    final names = _players.map((c) => c.text.trim()).toList();
    final frames = int.tryParse(_frames.text);
    final rate = double.tryParse(_rate.text);
    final t = int.tryParse(_t.text);
    if (names.any((n) => n.isEmpty) ||
        names.toSet().length != names.length ||
        frames == null ||
        frames < 1 ||
        rate == null ||
        rate < 0 ||
        t == null ||
        t < 0) {
      setState(
        () => _error = 'Enter unique player names, a planned frame count, and valid non-negative rates.',
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final match = PointsGameState.start(
        id: newEntityId(),
        createdBy: widget.accountId,
        players: [
          for (var i = 0; i < names.length; i++)
            (i == 0 ? widget.accountId : newEntityId(), names[i]),
        ],
        plannedFrames: frames,
        currencyCode: _currency,
        minorUnitsPerPoint: (rate * 100).round(),
        tDeductionPerPlayer: t,
        seatRandom: widget.seatRandom,
      );
      await widget.store.save(match);
      if (mounted) Navigator.of(context).pop(match);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$error';
        });
      }
    }
  }

  String _tEstimate() {
    final frames = int.tryParse(_frames.text);
    final tPerPlayer = int.tryParse(_t.text);
    if (frames == null || frames < 1 || tPerPlayer == null || tPerPlayer < 0) {
      return 'Enter a positive planned frame count and non-negative T rate to calculate an estimate.';
    }
    final total = frames * _players.length * tPerPlayer;
    return '$total points to T if the planned frames are all played with the current roster and T rate. Joining, leaving, or ending the match earlier changes the actual total.';
  }
}

class PointsLiveScreen extends StatefulWidget {
  const PointsLiveScreen({
    super.key,
    required this.match,
    required this.store,
    this.runShotClockTicker = false,
    this.clock,
  });
  final PointsGameState match;
  final PointsMatchRepository store;
  final bool runShotClockTicker;
  final DateTime Function()? clock;
  @override
  State<PointsLiveScreen> createState() => _PointsLiveScreenState();
}

class _PointsLiveScreenState extends State<PointsLiveScreen>
    with WidgetsBindingObserver {
  late PointsGameState _match = widget.match;
  String? _error;
  bool _busy = false;
  bool _endingMatch = false;
  Timer? _shotClockTicker;
  int _shotClockBaseSeconds = 0;
  int _shotClockElapsedSeconds = 0;
  static const undoKey = Key('points-undo');

  DateTime _now() => (widget.clock?.call() ?? DateTime.now()).toUtc();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _resetShotClock(_match);
    if (widget.runShotClockTicker) {
      _shotClockTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _match.frameBoundary || _match.matchEnded) return;
        setState(() => _shotClockElapsedSeconds++);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(() => _resetShotClock(_match));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _shotClockTicker?.cancel();
    super.dispose();
  }

  void _resetShotClock(PointsGameState match) {
    final elapsed = _now().difference(_shotClockAnchor(match));
    _shotClockBaseSeconds = max(0, elapsed.inSeconds);
    _shotClockElapsedSeconds = 0;
  }

  DateTime _shotClockAnchor(PointsGameState match) {
    final undone = {
      for (final event in match.events)
        if (event.isUndo) event.undoesEventId!,
    };
    final effective = match.events
        .where(
          (event) =>
              event.frameNumber == match.frameNumber &&
              !event.isUndo &&
              !undone.contains(event.id),
        )
        .toList();
    final frameStarted = effective
        .where((event) => event.type == 'frame_started')
        .lastOrNull;
    final lastShot = effective
        .where(
          (event) =>
              event.action != null && isPointsTimedShotAction(event.action!),
        )
        .lastOrNull;
    if (frameStarted != null &&
        (lastShot == null || frameStarted.index > lastShot.index)) {
      return frameStarted.createdAt;
    }
    return lastShot?.createdAt ?? frameStarted?.createdAt ?? match.createdAt;
  }

  @override
  Widget build(BuildContext context) {
    final locked =
        _busy ||
        _match.frameBoundary ||
        _match.matchEnded ||
        _match.table.pending != RefereeDecision.none;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Points · Frame ${_match.frameNumber} of ${_match.plannedFrames}',
        ),
        actions: [
          const RulebookAppBarAction(mode: RulebookMode.points),
          IconButton(
            key: const Key('points-scoreboard'),
            tooltip: 'Scoreboard',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DedicatedScoreboardScreen(
                  viewModel: LocalModeScoreboardMappers.points(_match),
                ),
              ),
            ),
            icon: const Icon(Icons.tv_outlined),
          ),
          IconButton(
            key: undoKey,
            tooltip: 'Undo',
            onPressed: _busy || _match.events.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'History',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    PointsMatchDetailScreen(match: _match, store: widget.store),
              ),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                _error!,
                style: const TextStyle(color: PotiqColors.danger),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _CurrentPlayers(match: _match),
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.tonalIcon(
                      key: const Key('points-see-bank-balance'),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              PointsBankBalanceScreen(match: _match),
                        ),
                      ),
                      icon: const Icon(Icons.account_balance_wallet_outlined),
                      label: const Text('Table Bank'),
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Frame progress',
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                            ),
                            Text(
                              '${_match.frameNumber} of ${_match.plannedFrames} planned',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 9),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: LinearProgressIndicator(
                            minHeight: 8,
                            value: (_match.frameNumber / _match.plannedFrames)
                                .clamp(0.0, 1.0)
                                .toDouble(),
                            backgroundColor: PotiqColors.emeraldSoft,
                            color: PotiqColors.emerald,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'At the table: ${_match.currentPlayer.name}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'On ${_match.ballOn} · ${_match.table.reds} reds remaining · ${SnookerEngine.pointsRemaining(_match.table)} points left',
                        ),
                        Text(
                          'Break ${_match.table.currentBreak} · ${_match.currencyCode} ${(_match.minorUnitsPerPoint / 100).toStringAsFixed(2)} per point',
                        ),
                        const SizedBox(height: 5),
                        Row(
                          key: const Key('points-shot-time'),
                          children: [
                            ShotTimerDisplay(
                              elapsed: Duration(
                                seconds:
                                    _shotClockBaseSeconds +
                                    _shotClockElapsedSeconds,
                              ),
                              size: 58,
                            ),
                            const SizedBox(width: 8),
                            const Text('Shot timer'),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                _PointsLastShot(match: _match),
                if (_match.table.pending != RefereeDecision.none)
                  _DecisionButtons(
                    pending: _match.table.pending,
                    currentName: _match.currentPlayer.name,
                    nextName: _match.participants
                        .firstWhere(
                          (p) =>
                              p.id ==
                              _match.turnOrder[(_match.turnIndex + 1) %
                                  _match.turnOrder.length],
                        )
                        .name,
                    onAction: _commit,
                  ),
                if (_match.frameBoundary) _boundaryPanel(),
                ExpansionTile(
                  title: const Text('Special actions'),
                  children: [
                    ListTile(
                      title: Text(
                        _match.table.flukeArmed
                            ? 'Cancel Fluke marker'
                            : 'Fluke next pot',
                      ),
                      onTap: _busy
                          ? null
                          : () => _commit(
                              SetFlukeMarker(!_match.table.flukeArmed),
                            ),
                    ),
                    if (_match.table.reds >= 2 &&
                        !_match.table.awaitingColour &&
                        !_match.table.coloursPhase)
                      ListTile(
                        title: const Text('Multiple reds on one shot'),
                        onTap: locked ? null : _multipleReds,
                      ),
                    if (_match.openingShotEventId != null &&
                        !_match.breakOffMarked)
                      ListTile(
                        title: Text(
                          'Mark break-off · ${_match.participants.firstWhere((p) => p.id == _match.events.firstWhere((event) => event.id == _match.openingShotEventId).playerId).name}',
                        ),
                        onTap: locked
                            ? null
                            : () => _commit(
                                MarkBreakOff(_match.openingShotEventId!),
                              ),
                      ),
                    ListTile(
                      title: const Text('Touching ball'),
                      onTap: locked ? null : _touchingBall,
                    ),
                    ListTile(
                      title: const Text('Accidental movement'),
                      onTap: locked ? null : _accidentalMovement,
                    ),
                    ListTile(
                      title: const Text('Stalemate / re-rack'),
                      onTap: locked
                          ? null
                          : () => _commit(const DeclareStalemate()),
                    ),
                    ListTile(
                      title: const Text('Concede frame'),
                      onTap: locked ? null : () => _commit(ConcedeFrame()),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
          if (!_match.frameBoundary && !_match.matchEnded) _ballButtons(locked),
          if (!_match.frameBoundary &&
              !_match.matchEnded &&
              _match.table.freeBall &&
              _match.table.nominated != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TextButton(
                onPressed: locked
                    ? null
                    : () => _commit(
                        PotBall(
                          _match.table.nominated!,
                          alsoPottedBallOn: true,
                        ),
                      ),
                child: const Text('Free ball and ball on both potted'),
              ),
            ),
          if (!_match.frameBoundary && !_match.matchEnded)
            SnookerTacticalControls(
              snookered: _match.table.snookerInPlay,
              locked: locked,
              keyPrefix: 'points',
              onMarkSnookered: () => _commit(const MarkSnookerLaid()),
              onSuccessfulEscape: () => _commit(
                const RecordEscapeAttempt(successful: true),
              ),
              onFailedEscape: () => _chooseFoul(
                initialKind: FoulKind.failedToHitBallOn,
                escapeAttempt: true,
              ),
            ),
          if (!_match.frameBoundary && !_match.matchEnded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: locked
                          ? null
                          : () => _commit(const SafetyShot()),
                      child: const Text('Safety'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: locked
                          ? null
                          : () => _commit(const MissedPot()),
                      child: const Text('Miss'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: locked ? null : _chooseFoul,
                      child: const Text('Foul'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: locked
                          ? null
                          : () => _chooseFoul(andMiss: true),
                      child: const Text('Foul + Miss'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _ballButtons(bool locked) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 4),
    child: Wrap(
      alignment: WrapAlignment.center,
      spacing: 3,
      children: [
        for (final ball in SnookerBall.values)
          _PointsBallButton(
            key: Key('points-ball-${ball.name}'),
            ball: ball,
            enabled: !locked && SnookerEngine.canPot(_match.table, ball),
            onPressed: () => _commit(PotBall(ball)),
          ),
      ],
    ),
  );

  Widget _boundaryPanel() => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Frame ${_match.frameNumber} settled',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          Text(
            'Planned target reached? ${_match.frameNumber >= _match.plannedFrames ? 'Yes' : 'No'} · Matches continue until you end them.',
          ),
          if (_match.matchEnded) ...[
            Text(
              'Actual bill: ${_match.clubBillCurrency} ${((_match.clubBillMinorUnits ?? 0) / 100).toStringAsFixed(2)}',
            ),
            const Text('Club bill settlement · T is separate.'),
            FilledButton.icon(
              key: const Key('points-open-final-settlement'),
              icon: const Icon(Icons.receipt_long),
              label: const Text('View final settlement'),
              onPressed: _openFinalSettlement,
            ),
          ] else ...[
            Wrap(
              spacing: 6,
              children: [
                TextButton(onPressed: _changeRates, child: const Text('Rates')),
                TextButton(
                  onPressed: _joinPlayer,
                  child: const Text('Add player'),
                ),
                TextButton(
                  onPressed: _leavePlayer,
                  child: const Text('Player leaves'),
                ),
              ],
            ),
            FilledButton(
              onPressed: _busy ? null : _startNextFrame,
              child: const Text('Start next frame'),
            ),
            OutlinedButton(
              onPressed: _busy || _endingMatch ? null : _endMatch,
              child: const Text('End match and enter club bill'),
            ),
          ],
        ],
      ),
    ),
  );

  Future<void> _commit(SnookerAction action) async {
    final now = _now();
    final shotDurationMs = isPointsTimedShotAction(action)
        ? max(0, now.difference(_shotClockAnchor(_match)).inMilliseconds)
        : null;
    await _apply(
      PointsGameEngine.commit(
        _match,
        action,
        now: now,
        shotDurationMs: shotDurationMs,
      ),
    );
  }

  Future<void> _apply(PointsGameResult result) async {
    if (result is PointsGameRejected) {
      setState(() => _error = result.reason);
      return;
    }
    final next = (result as PointsGameAccepted).state;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.save(next);
      if (mounted) {
        setState(() {
          _match = next;
          _resetShotClock(next);
          _busy = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Local save failed. Score was not accepted: $error';
        });
      }
    }
  }

  Future<void> _undo() async => _apply(PointsGameEngine.undo(_match));
  Future<void> _startNextFrame() async =>
      _apply(PointsGameEngine.startNextFrame(_match));
  Future<void> _multipleReds() async {
    var count = 2;
    final fluked = <int>{};
    final annotations = await showDialog<List<PotAnnotation>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialog) => AlertDialog(
          title: const Text('Reds on this shot'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButton<int>(
                value: count,
                items: [
                  for (var i = 2; i <= _match.table.reds; i++)
                    DropdownMenuItem(value: i, child: Text('$i reds')),
                ],
                onChanged: (value) => setDialog(() {
                  count = value ?? 2;
                  fluked.removeWhere((index) => index >= count);
                }),
              ),
              for (var i = 0; i < count; i++)
                CheckboxListTile(
                  dense: true,
                  title: Text('Red ${i + 1} was fluked'),
                  value: fluked.contains(i),
                  onChanged: (value) => setDialog(() {
                    if (value == true) {
                      fluked.add(i);
                    } else {
                      fluked.remove(i);
                    }
                  }),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, [
                for (var i = 0; i < count; i++)
                  fluked.contains(i)
                      ? PotAnnotation.fluke
                      : PotAnnotation.intentional,
              ]),
              child: const Text('Record shot'),
            ),
          ],
        ),
      ),
    );
    if (annotations != null) await _commit(PotMultipleReds(annotations));
  }

  Future<void> _touchingBall() async {
    final ball = await showDialog<SnookerBall>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Touching ball'),
        children: [
          for (final b in SnookerBall.values)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, b),
              child: Text(b.label),
            ),
        ],
      ),
    );
    if (ball != null) await _commit(DeclareTouchingBall(ball));
  }

  Future<void> _chooseFoul({
    bool andMiss = false,
    bool escapeAttempt = false,
    FoulKind initialKind = FoulKind.failedToHitBallOn,
  }) async {
    final foul = await showModalBottomSheet<DeclareFoul>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SnookerFoulDecisionSheet(
        frame: _match.table,
        initialKind: initialKind,
        initialReplay: andMiss,
        escapeAttempt: escapeAttempt,
      ),
    );
    if (foul == null) return;
    await _commit(foul);
    if (foul.andMiss && mounted) {
      await _commit(const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain));
    }
  }

  Future<void> _accidentalMovement() async {
    final isFoul = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accidental movement'),
        content: const Text('Was the movement judged to be a foul?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('No foul'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Foul'),
          ),
        ],
      ),
    );
    if (isFoul == false) {
      await _commit(const AccidentalMovement(isFoul: false));
    } else if (isFoul == true) {
      await _chooseFoul(initialKind: FoulKind.touchingBall);
    }
  }

  Future<void> _changeRates() async {
    final pointRate = TextEditingController(
      text: (_match.minorUnitsPerPoint / 100).toStringAsFixed(2),
    );
    final t = TextEditingController(text: '${_match.tDeductionPerPlayer}');
    final values = await showDialog<(double, int)>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Rates from next frame'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Currency: ${_match.currencyCode} (fixed for this match)'),
            TextField(
              controller: pointRate,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Value per point'),
            ),
            TextField(
              controller: t,
              keyboardType: TextInputType.number,
              enabled: !_match.hasChangedTableBankRate,
              decoration: const InputDecoration(
                labelText: 'T deduction per player',
                helperText: 'One prospective T-rate change is allowed per match; T stays separate from the club bill.',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final rate = double.tryParse(pointRate.text);
              final tValue = int.tryParse(t.text);
              if (rate != null && tValue != null) {
                Navigator.pop(context, (rate, tValue));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    pointRate.dispose();
    t.dispose();
    if (values != null) {
      await _apply(
        PointsGameEngine.changeRates(
          _match,
          currencyCode: _match.currencyCode,
          minorUnitsPerPoint: (values.$1 * 100).round(),
          tDeductionPerPlayer: values.$2,
        ),
      );
    }
  }

  Future<void> _joinPlayer() async {
    final name = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add player next frame'),
        content: TextField(
          controller: name,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Player name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, name.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    name.dispose();
    if (value != null && value.isNotEmpty) {
      await _apply(
        PointsGameEngine.join(_match, id: newEntityId(), name: value),
      );
    }
  }

  Future<void> _leavePlayer() async {
    final id = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Settle and remove player'),
        children: [
          for (final p in _match.settlement.activePlayers)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, p.id),
              child: Text(p.displayName),
            ),
        ],
      ),
    );
    if (id != null) await _apply(PointsGameEngine.leave(_match, playerId: id));
  }

  Future<void> _endMatch() async {
    if (_busy || _endingMatch || _match.matchEnded) return;
    setState(() => _endingMatch = true);
    try {
      var billText = '';
      final value = await showDialog<int>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Actual club/table bill'),
          content: TextFormField(
            key: const Key('points-final-bill-field'),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount (${_match.currencyCode})',
            ),
            onChanged: (value) => billText = value,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final parsed = double.tryParse(billText);
                if (parsed != null && parsed >= 0) {
                  Navigator.pop(dialogContext, (parsed * 100).round());
                }
              },
              child: const Text('Enter bill'),
            ),
          ],
        ),
      );
      if (value != null && mounted) {
        final result = PointsGameEngine.endMatch(
          _match,
          clubBillMinorUnits: value,
          currencyCode: _match.currencyCode,
        );
        await _apply(result);
        if (mounted && _match.matchEnded) await _openFinalSettlement();
      }
    } finally {
      if (mounted) setState(() => _endingMatch = false);
    }
  }

  Future<void> _openFinalSettlement() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) =>
          PointsFinalSettlementScreen(match: _match, store: widget.store),
    ),
  );
}

class _CurrentPlayers extends StatelessWidget {
  const _CurrentPlayers({required this.match});
  final PointsGameState match;
  @override
  Widget build(BuildContext context) {
    final calculation = PointsFrameCalculation.calculate(
      previousPlayerOrder: match.settlement.activePlayers
          .map((player) => player.id)
          .toList(),
      frameScores: match.frameScores,
      tDeductionPerPlayer: match.tDeductionPerPlayer,
    );
    final seatRows =
        match.participants
            .where((participant) => participant.active)
            .map((participant) => participant.id)
            .toList()
          ..sort(
            (a, b) => match.seatNumbers[a]!.compareTo(match.seatNumbers[b]!),
          );
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 5),
        child: Column(
          children: [
            ListTile(
              dense: true,
              title: const Text('Current frame · fixed seat order'),
              subtitle: Text(
                'Frame ${match.frameNumber} · ranking order is used for settlement',
              ),
            ),
            const Divider(height: 1, indent: 12, endIndent: 12),
            for (var position = 0; position < seatRows.length; position++)
              Builder(
                builder: (context) {
                  final id = seatRows[position];
                  final seatNumber = match.seatNumbers[id]!;
                  final player = match.participants.firstWhere(
                    (p) => p.id == id,
                  );
                  final active = id == match.currentPlayer.id;
                  final sessionEntries = match.settlement.activePlayers.where(
                    (entry) => entry.id == id,
                  );
                  final session = sessionEntries.isEmpty
                      ? null
                      : sessionEntries.first;
                  final frameNet = calculation.playerSettlement[id]!;
                  return AnimatedContainer(
                    key: Key('points-live-seat-$seatNumber'),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    margin: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? PotiqColors.emerald.withValues(alpha: .1)
                          : null,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: active
                            ? PotiqColors.emerald
                            : PotiqColors.borderSubtle,
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 26,
                          height: 26,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: active
                                ? PotiqColors.emerald
                                : PotiqColors.surface,
                          ),
                          child: Text(
                            seatNumber.toString().padLeft(2, '0'),
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(
                                  color: active ? PotiqColors.canvas : null,
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                player.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      color: active
                                          ? PotiqColors.emerald
                                          : null,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                              Text(
                                '${active ? 'At table · ' : ''}Frame score ${match.frameScores[id] ?? 0}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            PointsBalanceText(
                              value: frameNet,
                              label: 'Frame net',
                              style: Theme.of(context).textTheme.labelMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            if (session != null)
                              PointsBalanceText(
                                value: session.balance,
                                label: 'Session',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ListTile(
              dense: true,
              title: Text(
                'Table Bank (T) · ${match.tDeductionPerPlayer} point deduction per player',
              ),
              trailing: PointsBalanceText(
                value: calculation.tableCredit,
                label: 'frame credit',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PointsLastShot extends StatelessWidget {
  const _PointsLastShot({required this.match});

  final PointsGameState match;

  @override
  Widget build(BuildContext context) {
    final undone = {
      for (final event in match.events)
        if (event.isUndo) event.undoesEventId!,
    };
    final shots = match.events
        .where(
          (item) =>
              item.frameNumber == match.frameNumber &&
              item.type == 'shot' &&
              !item.isUndo &&
              !undone.contains(item.id) &&
              item.action != null,
        )
        .toList();
    final recent = shots.reversed.take(5).toList(growable: false);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.history_rounded, color: PotiqColors.emerald),
                const SizedBox(width: 8),
                Text(
                  'Last 5 shots',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ],
            ),
            if (recent.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text('No shots recorded in this frame yet.'),
              ),
            for (final event in recent)
              _PointsRecentShotRow(match: match, event: event),
          ],
        ),
      ),
    );
  }
}

class _PointsRecentShotRow extends StatelessWidget {
  const _PointsRecentShotRow({required this.match, required this.event});

  final PointsGameState match;
  final PointsGameEvent event;

  @override
  Widget build(BuildContext context) {
    final player = event.playerId == null
        ? 'Match'
        : match.participants
              .where((participant) => participant.id == event.playerId)
              .map((participant) => participant.name)
              .firstWhere((_) => true, orElse: () => 'Player');
    final foul = event.details['foulPenaltyPoints'] as int? ?? 0;
    final scored = event.details['pointsToStriker'] as int? ?? 0;
    final value = foul > 0
        ? '−$foul'
        : scored > 0
        ? '+$scored'
        : null;
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(
        children: [
          Icon(_eventIcon(event.action!), size: 18, color: PotiqColors.emerald),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '$player · ${describeAction(event.action!)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (value != null)
            Text(
              value,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: foul > 0 ? PotiqColors.danger : PotiqColors.emerald,
                fontWeight: FontWeight.w700,
              ),
            ),
        ],
      ),
    );
  }

  IconData _eventIcon(SnookerAction action) => switch (action) {
    PotBall() || PotMultipleReds() => Icons.circle,
    SafetyShot() => Icons.shield_outlined,
    MissedPot() => Icons.remove_circle_outline,
    DeclareFoul() => Icons.gavel_outlined,
    _ => Icons.sports_score_outlined,
  };
}

class PointsBankBalanceScreen extends StatelessWidget {
  const PointsBankBalanceScreen({super.key, required this.match});
  final PointsGameState match;

  @override
  Widget build(BuildContext context) {
    final activeBalances = {
      for (final player in match.settlement.activePlayers) player.id: player,
    };
    final departures = {
      for (final departure in match.departures) departure.playerId: departure,
    };
    return Scaffold(
      appBar: AppBar(title: const Text('Table Bank')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Player and Table Bank balances after ${match.settlement.history.length} completed frames',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final participant in match.participants)
            if (activeBalances[participant.id] case final bank?)
              ListTile(
                title: Text(participant.name),
                trailing: PointsBalanceText(value: bank.balance, label: 'pts'),
              )
            else if (departures[participant.id] case final departure?)
              ListTile(
                title: Text(participant.name),
                subtitle: Text('Balance closed after frame ${departure.frameNumber}'),
                trailing: PointsBalanceText(
                  value: departure.pointsBalance,
                  label: 'settled pts',
                ),
              ),
          const Divider(),
          ListTile(
            title: const Text('Table Bank (T)'),
            trailing: PointsBalanceText(
              value: match.settlement.tableBalance,
              label: 'pts',
            ),
          ),
          if (match.settlement.externalSettlementsBalance != 0)
            ListTile(
              title: const Text('Departed player balances closed (accounting only)'),
              trailing: PointsBalanceText(
                value: match.settlement.externalSettlementsBalance,
                label: 'pts',
              ),
            ),
          const Divider(),
          ListTile(
            title: const Text('Current total net position'),
            trailing: PointsBalanceText(
              value: match.settlement.combinedBalance,
              label: 'pts',
            ),
          ),
        ],
      ),
    );
  }
}

class _PointsBallButton extends StatelessWidget {
  const _PointsBallButton({
    super.key,
    required this.ball,
    required this.enabled,
    required this.onPressed,
  });

  final SnookerBall ball;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '${ball.label}, ${ball.points} points',
    child: Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: ballColor(ball),
        shape: const CircleBorder(),
        elevation: enabled ? 2 : 0,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: enabled ? onPressed : null,
          child: SizedBox(
            width: 58,
            height: 58,
            child: Center(
              child: Text(
                '${ball.label}\n${ball.points}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ballInk(ball),
                  fontWeight: FontWeight.w700,
                  fontSize: 11,
                  height: 1.1,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _DecisionButtons extends StatelessWidget {
  const _DecisionButtons({
    required this.pending,
    required this.currentName,
    required this.nextName,
    required this.onAction,
  });
  final RefereeDecision pending;
  final String currentName;
  final String nextName;
  final ValueChanged<SnookerAction> onAction;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Referee decision: ${pending.name}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          if (pending == RefereeDecision.missResolution) ...[
            TextButton(
              onPressed: () =>
                  onAction(const ResolveMiss(MissChoice.opponentPlaysLie)),
              child: Text('$nextName plays the lie'),
            ),
            TextButton(
              onPressed: () =>
                  onAction(const ResolveMiss(MissChoice.strikerPlaysAgain)),
              child: Text('$currentName plays again'),
            ),
            TextButton(
              onPressed: () => onAction(
                const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
              ),
              child: const Text('Replace balls and play again'),
            ),
          ] else if (pending == RefereeDecision.freeBall) ...[
            TextButton(
              onPressed: () => onAction(const DecideFreeBall(awarded: true)),
              child: const Text('Free ball awarded'),
            ),
            TextButton(
              onPressed: () => onAction(const DecideFreeBall(awarded: false)),
              child: const Text('No free ball'),
            ),
          ] else if (pending == RefereeDecision.nominateFreeBall) ...[
            for (final ball in SnookerBall.values)
              TextButton(
                onPressed: () => onAction(NominateFreeBall(ball)),
                child: Text('Nominate ${ball.label}'),
              ),
          ] else if (pending == RefereeDecision.respottedStriker) ...[
            TextButton(
              onPressed: () => onAction(const ChooseRespottedStriker(0)),
              child: Text('$currentName to play'),
            ),
            TextButton(
              onPressed: () => onAction(const ChooseRespottedStriker(1)),
              child: Text('$nextName to play'),
            ),
          ],
        ],
      ),
    ),
  );
}

class PointsHistoryScreen extends StatefulWidget {
  const PointsHistoryScreen({super.key, required this.store});
  final PointsMatchRepository store;
  @override
  State<PointsHistoryScreen> createState() => _PointsHistoryScreenState();
}

class _PointsHistoryScreenState extends State<PointsHistoryScreen> {
  late Future<List<PointsGameState>> _matches;
  @override
  void initState() {
    super.initState();
    _matches = widget.store.loadAll();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Points history')),
    body: FutureBuilder<List<PointsGameState>>(
      future: _matches,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text('History could not be loaded: ${snapshot.error}'),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.data!.isEmpty) {
          return const Center(child: Text('No Points matches yet.'));
        }
        final matches = snapshot.data!;
        final settledFrames = matches.fold<int>(
          0,
          (sum, match) => sum + match.settlement.history.length,
        );
        final recordedEvents = matches.fold<int>(
          0,
          (sum, match) => sum + match.events.length,
        );
        return ListView(
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'Points statistics · ${matches.length} matches · $settledFrames settled frames · $recordedEvents recorded events',
                ),
              ),
            ),
            for (final match in matches)
              ListTile(
                title: Text(match.participants.map((p) => p.name).join(' · ')),
                subtitle: Text(
                  '${match.settlement.history.length} frames · ${match.currencyCode} · ${match.matchEnded ? 'Complete' : 'In progress'}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => PointsMatchDetailScreen(
                      match: match,
                      store: widget.store,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

class PointsFinalSettlementScreen extends StatelessWidget {
  const PointsFinalSettlementScreen({
    super.key,
    required this.match,
    this.store,
  });

  final PointsGameState match;
  final PointsMatchRepository? store;

  @override
  Widget build(BuildContext context) {
    final currency = match.clubBillCurrency ?? match.currencyCode;
    final bill = match.clubBillMinorUnits ?? 0;
    final savedAllocation = match.clubBillAllocation;
    final allocation = savedAllocation ?? _allocationForDisplay(match);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Final settlement'),
        actions: [
          IconButton(
            tooltip: 'Match history',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) =>
                    PointsMatchDetailScreen(match: match, store: store),
              ),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            match.participants.map((player) => player.name).join(' · '),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (savedAllocation == null)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'This saved match predates a stored bill allocation. The breakdown below is reconstructed from the saved bill and unchanged gameplay balances; it does not change match history.',
                ),
              ),
            ),
          switch (allocation) {
            PointsClubBillAllocationPending(:final reason) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(reason),
              ),
            ),
            PointsClubBillAllocationComplete complete => _buildDashboard(
              context,
              complete,
              currency,
              bill,
            ),
          },
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'Table Bank (T) is separate from the club bill. T and players with positive or zero balances are excluded from the payable list.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
            ),
          ),
          if (store != null)
            OutlinedButton.icon(
              key: const Key('points-final-open-history'),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => PointsHistoryScreen(store: store!),
                ),
              ),
              icon: const Icon(Icons.history),
              label: const Text('Points match history'),
            ),
        ],
      ),
    );
  }

  Widget _buildDashboard(
    BuildContext context,
    PointsClubBillAllocationComplete allocation,
    String currency,
    int bill,
  ) {
    final payable = allocation.payableByPlayer.entries.toList()
      ..sort(
        (a, b) =>
            match.seatNumbers[a.key]!.compareTo(match.seatNumbers[b.key]!),
      );
    final totalPayable = payable.fold<int>(0, (sum, row) => sum + row.value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Actual bill: $currency ${_money(bill)}'),
        const SizedBox(height: 10),
        LayoutBuilder(
          builder: (context, constraints) {
            final cardWidth = (constraints.maxWidth - 10) / 2;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _SettlementMetricCard(
                  width: cardWidth,
                  label: 'Negative balance pool',
                  value: '$currency ${_money(allocation.totalDeficits)}',
                ),
                _SettlementMetricCard(
                  width: cardWidth,
                  label: 'Player payable total',
                  value: '$currency ${_money(totalPayable)}',
                ),
                _SettlementMetricCard(
                  width: cardWidth,
                  label: 'Bill shortfall',
                  value: '$currency ${_money(allocation.totalShortfall)}',
                  emphasize: allocation.totalShortfall > 0,
                ),
                _SettlementMetricCard(
                  width: cardWidth,
                  label: 'Surplus redistributed',
                  value: '$currency ${_money(allocation.totalDiscount)}',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        Text(
          'Final amounts payable',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        if (payable.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text('No active player has an amount payable.'),
            ),
          )
        else
          for (final entry in payable)
            Card(
              child: ListTile(
                key: Key('points-final-payable-${entry.key}'),
                title: Text(
                  match.participants
                      .firstWhere((player) => player.id == entry.key)
                      .name,
                ),
                subtitle: const Text('Final amount payable'),
                trailing: Text(
                  '$currency ${_money(entry.value)}',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: PotiqColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        if (allocation.totalShortfall > 0)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                'The negative balance pool does not cover the full bill. The $currency ${_money(allocation.totalShortfall)} shortfall is shown separately and is not charged to positive or zero-balance players.',
              ),
            ),
          ),
      ],
    );
  }

  static String _money(int minor) => (minor / 100).toStringAsFixed(2);
}

class _SettlementMetricCard extends StatelessWidget {
  const _SettlementMetricCard({
    required this.width,
    required this.label,
    required this.value,
    this.emphasize = false,
  });

  final double width;
  final String label;
  final String value;
  final bool emphasize;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: Theme.of(context).textTheme.labelMedium),
            const SizedBox(height: 6),
            Text(
              value,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: emphasize ? PotiqColors.warning : null,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class PointsMatchDetailScreen extends StatelessWidget {
  const PointsMatchDetailScreen({super.key, required this.match, this.store});
  final PointsGameState match;
  final PointsMatchRepository? store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Points match details')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          '${match.participants.map((p) => p.name).join(' · ')} · planned ${match.plannedFrames} frames',
        ),
        if (!match.matchEnded && store != null)
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('Resume match'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => PointsLiveScreen(
                  match: match,
                  store: store!,
                  runShotClockTicker: true,
                ),
              ),
            ),
          ),
        if (match.clubBillMinorUnits != null)
          ListTile(
            title: Text('Actual club bill · ${match.clubBillCurrency}'),
            trailing: Text(
              '${match.clubBillCurrency} ${(match.clubBillMinorUnits! / 100).toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
          ),
        if (match.clubBillMinorUnits != null)
          _ClubBillNotice(match: match, store: store),
        PointsSettlementPanel(
          state: match.settlement,
          moneyTotals: match.moneyTotalsByCurrency,
          playerLabels: {
            for (final player in match.participants) player.id: player.name,
          },
        ),
        _PointsFrameEventHistory(match: match),
        Text(
          'Points statistics',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        ..._trendRows(match),
        if (match.departures.isNotEmpty)
          Text(
            'Departed player closed balances',
            style: Theme.of(context).textTheme.titleSmall,
          ),
        for (final departure in match.departures) ...[
          ListTile(
            title: Text(
              '${match.participants.firstWhere((p) => p.id == departure.playerId).name} · balance closed after frame ${departure.frameNumber}; no payment is processed',
            ),
            trailing: PointsBalanceText(
              value: departure.pointsBalance,
              label: 'pts',
            ),
          ),
          for (final entry in departure.moneyByCurrency.entries)
            ListTile(
              dense: true,
              title: Text('${entry.key} historical balance'),
              trailing: PointsBalanceText(
                value: entry.value,
                currencyCode: entry.key,
                minorUnits: true,
              ),
            ),
        ],
      ],
    ),
  );
}

List<PointsParticipant> _trendOrder(PointsGameState match) {
  final originalOrder = match.participants.map((player) => player.id).toList();
  int totalScore(String playerId) => match.settlement.history.fold<int>(
    0,
    (sum, frame) => sum + (frame.frameScores[playerId] ?? 0),
  );
  return [...match.participants]..sort((a, b) {
    final scoreOrder = totalScore(b.id).compareTo(totalScore(a.id));
    return scoreOrder != 0
        ? scoreOrder
        : originalOrder.indexOf(a.id).compareTo(originalOrder.indexOf(b.id));
  });
}

List<Widget> _trendRows(PointsGameState match) {
  final players = _trendOrder(match);
  return [
    for (var rank = 0; rank < players.length; rank++)
      _PlayerPointsStats(match: match, player: players[rank], rank: rank + 1),
  ];
}

class _PointsFrameEventHistory extends StatelessWidget {
  const _PointsFrameEventHistory({required this.match});
  final PointsGameState match;

  @override
  Widget build(BuildContext context) {
    final frameNumbers =
        match.events.map((event) => event.frameNumber).toSet().toList()..sort();
    if (frameNumbers.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Frame event history',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        for (final frameNumber in frameNumbers)
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text('Frame $frameNumber events'),
            children: [
              for (final event in match.events.where(
                (event) => event.frameNumber == frameNumber,
              ))
                ListTile(
                  dense: true,
                  title: Text(
                    '${event.playerId == null ? 'Match' : match.participants.firstWhere((player) => player.id == event.playerId).name} · ${event.isUndo ? 'Undo' : event.type}',
                  ),
                  subtitle: Text(_eventDetails(event)),
                ),
            ],
          ),
      ],
    );
  }

  String _eventDetails(PointsGameEvent event) {
    final details = <String>[
      if (event.action != null) event.action.runtimeType.toString(),
      if ((event.details['foulPenaltyPoints'] as int? ?? 0) > 0)
        'Foul ${event.details['foulPenaltyPoints']} pts',
      if (event.details['replayDecision'] case final String decision)
        'Replay decision: $decision',
      if ((event.details['replayPotPoints'] as int? ?? 0) > 0)
        'Replay pot: ${event.details['replayPotPoints']} pts',
      if (event.details['frameScoreChanges'] case final Map changes
          when changes.isNotEmpty)
        'Frame score changes: ${changes.entries.map((entry) => '${entry.key} ${entry.value as int > 0 ? '+' : ''}${entry.value}').join(', ')}',
      event.createdAt.toLocal().toString(),
    ];
    return details.join(' · ');
  }
}

class _ClubBillNotice extends StatelessWidget {
  const _ClubBillNotice({required this.match, this.store});
  final PointsGameState match;
  final PointsMatchRepository? store;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Final club bill · ${match.clubBillCurrency}'),
          const Text(
            'Payable amounts are stored separately from match balances.',
          ),
          OutlinedButton.icon(
            key: const Key('points-history-final-settlement'),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) =>
                    PointsFinalSettlementScreen(match: match, store: store),
              ),
            ),
            icon: const Icon(Icons.receipt_long),
            label: const Text('Open final settlement dashboard'),
          ),
        ],
      ),
    ),
  );
}

PointsClubBillAllocation _allocationForDisplay(PointsGameState match) {
  final stored = match.clubBillAllocation;
  if (stored != null) return stored;
  final currency = match.clubBillCurrency;
  final bill = match.clubBillMinorUnits;
  if (currency == null || bill == null) {
    return const PointsClubBillAllocationPending(
      'The saved match has no completed club-bill entry.',
    );
  }
  return const PointsClubBillAllocator().allocate(
    PointsClubBillInput(
      currencyCode: currency,
      billMinorUnits: bill,
      playerMoneyBalances: {
        for (final player in match.settlement.activePlayers)
          player.id: match.moneyTotalsByCurrency[currency]?[player.id] ?? 0,
      },
    ),
  );
}

class _PlayerPointsStats extends StatelessWidget {
  const _PlayerPointsStats({
    required this.match,
    required this.player,
    required this.rank,
  });
  final PointsGameState match;
  final PointsParticipant player;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final frames = match.settlement.history.where(
      (frame) => frame.frameScores.containsKey(player.id),
    );
    final totalScore = frames.fold<int>(
      0,
      (sum, frame) => sum + (frame.frameScores[player.id] ?? 0),
    );
    final totalDifference = frames.fold<int>(
      0,
      (sum, frame) => sum + (frame.circularDifferences[player.id] ?? 0),
    );
    return ListTile(
      key: Key('points-trend-rank-${player.id}'),
      dense: true,
      title: Text('$rank. ${player.name}'),
      subtitle: Text(
        '${frames.length} frames · $totalScore points scored${player.active ? '' : ' · departed'}',
      ),
      trailing: PointsBalanceText(value: totalDifference, label: 'Δ pts'),
    );
  }
}
