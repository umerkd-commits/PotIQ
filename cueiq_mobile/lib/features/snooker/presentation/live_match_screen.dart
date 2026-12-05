import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_frame_strip.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../data/supabase_match_repository.dart';
import '../domain/snooker_actions.dart';
import '../domain/snooker_ball.dart';
import '../domain/snooker_engine.dart';
import 'ball_style.dart';
import 'player_avatar.dart';

class LiveMatchScreen extends StatefulWidget {
  const LiveMatchScreen({
    super.key,
    required this.match,
    required this.repository,
  });

  final SnookerMatch match;
  final MatchRepository repository;

  static const undoKey = Key('scoring-undo');

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> {
  late SnookerMatch _match;
  String? _error;
  var _busy = false;
  DateTime? _shotStarted;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _match = widget.match;
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _match.state;
    final frame = state.frame;
    final locked =
        _busy ||
        state.matchOver ||
        frame.pending != RefereeDecision.none ||
        frame.frameOver;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Standard Snooker'),
            Text(
              'Best of ${state.bestOf}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            key: LiveMatchScreen.undoKey,
            tooltip: 'Undo',
            onPressed: _busy || _match.events.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Match history',
            onPressed: _showMatchHistory,
            icon: const Icon(Icons.history_rounded),
          ),
        ],
      ),
      body: Column(
        children: [
          _Scoreboard(match: _match),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _error!,
                style: const TextStyle(color: PotiqColors.danger),
              ),
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              children: [
                _DecisionPanel(match: _match, onAction: _commit),
                _StatGrid(match: _match),
                const SizedBox(height: 10),
                _RecentShots(match: _match),
                const SizedBox(height: 8),
                ExpansionTile(
                  title: const Text('Special actions'),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _ShotTimer(
                        running: _shotStarted != null,
                        onStart: _startTimer,
                        onStop: () {
                          _ticker?.cancel();
                          setState(() => _shotStarted = null);
                        },
                      ),
                    ),
                    _special(
                      frame.flukeArmed
                          ? 'Cancel Fluke marker'
                          : 'Fluke next pot',
                      () => _commit(SetFlukeMarker(!frame.flukeArmed)),
                    ),
                    if (frame.reds >= 2 &&
                        !frame.awaitingColour &&
                        !frame.coloursPhase)
                      _special('Multiple reds on one shot', _multipleReds),
                    if (frame.pending == RefereeDecision.none &&
                        !_breakOffMarked)
                      if (_openingShot case final opening?)
                        _special(
                          'Mark opening break-off · ${_match.player(opening.playerSlot!).displayName}',
                          () => _commit(MarkBreakOff(opening.id)),
                        ),
                    _special(
                      'Touching ball',
                      () => _pickBall('Which ball is the cue ball touching?', (
                        ball,
                      ) {
                        _commit(DeclareTouchingBall(ball));
                      }),
                    ),
                    _special('Accidental movement', _accidental),
                    _special(
                      'Push stroke',
                      () =>
                          _commit(const DeclareFoul(kind: FoulKind.pushStroke)),
                    ),
                    _special(
                      'Double hit',
                      () =>
                          _commit(const DeclareFoul(kind: FoulKind.doubleHit)),
                    ),
                    _special(
                      'Jump shot',
                      () => _commit(const DeclareFoul(kind: FoulKind.jumpShot)),
                    ),
                    _special(
                      'Ball forced off the table',
                      () => _openFoul(FoulKind.ballOffTable),
                    ),
                    _special(
                      'Wrong ball played',
                      () => _openFoul(FoulKind.wrongBall),
                    ),
                    _special(
                      'Played out of turn',
                      () => _commit(
                        const DeclareFoul(kind: FoulKind.playedOutOfTurn),
                      ),
                    ),
                    _special('Stalemate and re-rack', _stalemate),
                    _special('Concede frame', _concede),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (final ball in SnookerBall.values)
                  BallButton(
                    key: Key('ball-${ball.name}'),
                    ball: ball,
                    enabled: !locked && SnookerEngine.canPot(frame, ball),
                    onPressed: () => _pot(ball),
                  ),
              ],
            ),
          ),
          if (frame.freeBall)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: TextButton(
                onPressed: locked
                    ? null
                    : () => _pot(
                        frame.nominated ?? SnookerBall.yellow,
                        both: true,
                      ),
                child: const Text('Free ball and ball on both potted'),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    _action('Safety', const SafetyShot(), locked),
                    const SizedBox(width: 8),
                    _action('Miss', const MissedPot(), locked),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton(
                        onPressed: locked
                            ? null
                            : () => _openFoul(FoulKind.failedToHitBallOn),
                        child: const Text('Foul'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: locked
                            ? null
                            : () => _openFoul(
                                FoulKind.failedToHitBallOn,
                                andMiss: true,
                              ),
                        child: const Text('Foul and Miss'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: _busy ? null : _undo,
                        child: const Text('Undo'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(String label, SnookerAction action, bool locked) {
    return Expanded(
      child: OutlinedButton(
        onPressed: locked ? null : () => _commit(action),
        child: Text(label),
      ),
    );
  }

  Widget _special(String label, VoidCallback onTap) {
    return ListTile(
      title: Text(label),
      onTap: _busy || _match.state.matchOver ? null : onTap,
    );
  }

  Future<void> _pot(SnookerBall ball, {bool both = false}) {
    return _commit(PotBall(ball, alsoPottedBallOn: both));
  }

  StoredEvent? get _openingShot {
    final undone = {
      for (final event in _match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final shots = _match.events
        .where(
          (event) =>
              !undone.contains(event.id) && _isPhysicalShot(event.action),
        )
        .toList();
    return shots.length == 1 ? shots.single : null;
  }

  bool get _breakOffMarked {
    final undone = {
      for (final event in _match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    return _match.events.any(
      (event) => event.action is MarkBreakOff && !undone.contains(event.id),
    );
  }

  bool _isPhysicalShot(SnookerAction action) =>
      action is PotBall ||
      action is PotMultipleReds ||
      action is SafetyShot ||
      action is MissedPot ||
      action is DeclareFoul ||
      action is AccidentalMovement;

  Future<void> _multipleReds() async {
    final maxReds = _match.state.frame.reds;
    final initiallyFluked = _match.state.frame.flukeArmed ? <int>{0} : <int>{};
    final annotations = await showDialog<List<PotAnnotation>>(
      context: context,
      builder: (context) {
        var count = 2;
        final fluked = Set<int>.from(initiallyFluked);
        return StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: const Text('Reds potted on one shot'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<int>(
                  value: count,
                  isExpanded: true,
                  items: [
                    for (var value = 2; value <= maxReds; value++)
                      DropdownMenuItem(
                        value: value,
                        child: Text('$value reds'),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() {
                        count = value;
                        fluked.removeWhere((index) => index >= count);
                      });
                    }
                  },
                ),
                for (var index = 0; index < count; index++)
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('Red ${index + 1} was a fluke'),
                    value: fluked.contains(index),
                    onChanged: (value) => setDialogState(() {
                      if (value == true) {
                        fluked.add(index);
                      } else {
                        fluked.remove(index);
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
                  for (var index = 0; index < count; index++)
                    fluked.contains(index)
                        ? PotAnnotation.fluke
                        : PotAnnotation.intentional,
                ]),
                child: const Text('Record one shot'),
              ),
            ],
          ),
        );
      },
    );
    if (annotations != null) {
      await _commit(PotMultipleReds(annotations));
    }
  }

  Future<void> _commit(SnookerAction action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final started = _shotStarted;
    final duration = started == null
        ? null
        : DateTime.now().difference(started).inMilliseconds;
    try {
      final result = await widget.repository.commit(
        _match,
        action,
        shotDurationMs: duration,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        if (result.match != null) {
          _match = result.match!;
          _shotStarted = null;
        }
        _error = result.error;
      });
    } on MatchStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _undo() async {
    setState(() => _busy = true);
    try {
      final result = await widget.repository.undo(_match);
      if (!mounted) {
        return;
      }
      setState(() {
        if (result.match != null) {
          _match = result.match!;
        }
        _error = result.error;
      });
    } on MatchStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _showMatchHistory() => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final undone = {
        for (final event in _match.events)
          if (event.undoesEventId != null) event.undoesEventId!,
      };
      final events = _match.events
          .where((event) => event.isUndo || !undone.contains(event.id))
          .toList()
          .reversed
          .toList();
      return SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: .7,
          minChildSize: .35,
          maxChildSize: .92,
          builder: (context, controller) => ListView(
            controller: controller,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Text(
                'Match history',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              for (final event in events)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${event.isUndo ? 'Undo · ' : ''}${_match.player(event.playerSlot ?? 0).displayName} · ${describeAction(event.action)}',
                  ),
                  subtitle: Text(
                    'Frame ${event.frameNumber}${event.pointsAwarded > 0 ? ' · ${event.pointsAwarded} points' : ''}',
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );

  void _startTimer() {
    _ticker?.cancel();
    setState(() => _shotStarted = DateTime.now());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  Future<void> _openFoul(FoulKind kind, {bool andMiss = false}) async {
    final declared = await showModalBottomSheet<DeclareFoul>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _FoulSheet(kind: kind, andMiss: andMiss),
    );
    if (declared != null) {
      await _commit(declared);
    }
  }

  Future<void> _pickBall(
    String title,
    ValueChanged<SnookerBall> onPicked,
  ) async {
    final ball = await showModalBottomSheet<SnookerBall>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(padding: const EdgeInsets.all(16), child: Text(title)),
            Wrap(
              spacing: 8,
              children: [
                for (final ball in SnookerBall.values)
                  BallButton(
                    ball: ball,
                    onPressed: () => Navigator.pop(context, ball),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (ball != null) {
      onPicked(ball);
    }
  }

  Future<void> _accidental() async {
    final foul = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accidental movement'),
        content: const Text(
          'Replace the balls and continue, or call a foul if the referee awards one.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Replace and continue'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Call a foul'),
          ),
        ],
      ),
    );
    if (foul == null || !mounted) {
      return;
    }
    if (!foul) {
      await _commit(const AccidentalMovement(isFoul: false));
      return;
    }
    await _pickBall('Which ball was moved?', (ball) {
      _commit(AccidentalMovement(isFoul: true, ball: ball));
    });
  }

  Future<void> _stalemate() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Re-rack this frame?'),
        content: const Text(
          'Both players must agree the position is a stalemate. The scores stay, and the original breaker starts again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Re-rack'),
          ),
        ],
      ),
    );
    if (agreed == true) {
      await _commit(const DeclareStalemate());
    }
  }

  Future<void> _concede() async {
    final slot = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Concede this frame'),
        content: const Text(
          'The other player wins the frame. The scores already recorded stay in the history.',
        ),
        actions: [
          for (final player in _match.players)
            TextButton(
              onPressed: () => Navigator.pop(context, player.slot),
              child: Text('${player.displayName} concedes'),
            ),
        ],
      ),
    );
    if (slot != null) {
      await _commit(ConcedeFrame(slot: slot));
    }
  }
}

class _Scoreboard extends StatelessWidget {
  const _Scoreboard({required this.match});

  final SnookerMatch match;

  @override
  Widget build(BuildContext context) {
    final state = match.state;
    final frame = state.frame;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(9, 9, 9, 11),
        child: Column(
          children: [
            Row(
              children: [
                for (final slot in [0, 1])
                  Expanded(
                    child: _PlayerScore(
                      match: match,
                      slot: slot,
                      active: frame.striker == slot && !state.matchOver,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _lead(match),
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Text(
                  '${state.framesWon[0]} – ${state.framesWon[1]} frames',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 8),
            PotiqFrameStrip(
              frameCount: state.bestOf,
              currentFrame: state.frameNumber,
              currentScore: '${frame.scores[0]}–${frame.scores[1]}',
              completedFrames: [
                for (final result in state.completedFrames)
                  PotiqFrameScore(
                    frameNumber: result.frameNumber,
                    score: '${result.scores[0]}–${result.scores[1]}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _lead(SnookerMatch match) {
    final scores = match.state.frame.scores;
    if (match.state.matchOver) {
      return 'Match complete';
    }
    if (scores[0] == scores[1]) {
      return 'Scores are level';
    }
    final leader = scores[0] > scores[1] ? 0 : 1;
    return '${match.player(leader).displayName} leads by ${(scores[0] - scores[1]).abs()}';
  }
}

class _PlayerScore extends StatelessWidget {
  const _PlayerScore({
    required this.match,
    required this.slot,
    required this.active,
  });

  final SnookerMatch match;
  final int slot;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final player = match.player(slot);
    final score = match.state.frame.scores[slot];
    final frames = match.state.framesWon[slot];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 9),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: active
              ? const [Color(0xFF10493B), Color(0xFF0A241D)]
              : const [PotiqColors.surface, PotiqColors.canvas],
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(
          color: active
              ? PotiqColors.emerald
              : PotiqColors.borderSubtle.withValues(alpha: .8),
          width: active ? 1.5 : .8,
        ),
      ),
      child: Column(
        children: [
          PlayerAvatar(
            name: player.displayName,
            imageUrl: player.avatarUrl,
            guest: player.isGuest,
            radius: 18,
          ),
          const SizedBox(height: 6),
          Text(
            player.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            '$score',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontSize: 38,
              fontWeight: FontWeight.w700,
              height: 1.05,
            ),
          ),
          Text('Frames $frames', style: Theme.of(context).textTheme.bodySmall),
          if (active)
            const Text(
              'At the table',
              style: TextStyle(color: PotiqColors.emerald),
            ),
        ],
      ),
    );
  }
}

class _StatGrid extends StatelessWidget {
  const _StatGrid({required this.match});

  final SnookerMatch match;

  @override
  Widget build(BuildContext context) {
    final state = match.state;
    final frame = state.frame;
    final remaining = SnookerEngine.pointsRemaining(frame);
    final deficit = (frame.scores[0] - frame.scores[1]).abs();
    final trailingNeedsSnookers =
        !state.matchOver &&
        deficit > remaining &&
        frame.scores[0] != frame.scores[1];
    final player = match.player(frame.striker);
    final cells = [
      ('Current break', '${frame.currentBreak}'),
      ('Highest break', '${state.highestBreak}'),
      ('Points left', '$remaining'),
      ('Reds remaining', '${frame.reds}'),
      if (state.lastBreak != null) ('Last break', '${state.lastBreak}'),
      if (frame.cueBallInHand) ('Cue ball', 'In hand'),
      if (frame.touching != null) ('Touching', frame.touching!.label),
      if (trailingNeedsSnookers) ('Needed', 'Snookers'),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.circle, color: PotiqColors.emerald, size: 9),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'At the table: ${player.displayName}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),
            Text(
              'On ${SnookerEngine.ballOnLabel(frame)} · ${frame.reds} reds remaining · $remaining points on table',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final (label, value) in cells)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: PotiqColors.emeraldTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text('$label · $value'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _RecentShots extends StatelessWidget {
  const _RecentShots({required this.match});

  final SnookerMatch match;

  @override
  Widget build(BuildContext context) {
    final undone = {
      for (final event in match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final shots = match.events
        .where(
          (event) =>
              event.frameNumber == match.state.frameNumber &&
              !event.isUndo &&
              !undone.contains(event.id) &&
              (event.action is PotBall ||
                  event.action is PotMultipleReds ||
                  event.action is SafetyShot ||
                  event.action is MissedPot ||
                  event.action is DeclareFoul),
        )
        .toList()
        .reversed
        .take(5)
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 7),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Last 5 shots', style: Theme.of(context).textTheme.titleSmall),
            if (shots.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: 5),
                child: Text('No shots recorded in this frame yet.'),
              )
            else
              for (final event in shots)
                ListTile(
                  dense: true,
                  visualDensity: VisualDensity.compact,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    event.action is PotBall
                        ? Icons.circle
                        : Icons.sports_baseball_outlined,
                    color: event.action is PotBall
                        ? ballColor((event.action as PotBall).ball)
                        : PotiqColors.textSecondary,
                    size: 18,
                  ),
                  title: Text(
                    event.playerSlot == null
                        ? describeAction(event.action)
                        : '${match.player(event.playerSlot!).displayName} · ${describeAction(event.action)}',
                  ),
                  trailing: event.pointsAwarded > 0
                      ? Text('+${event.pointsAwarded}')
                      : null,
                ),
          ],
        ),
      ),
    );
  }
}

class _DecisionPanel extends StatelessWidget {
  const _DecisionPanel({required this.match, required this.onAction});

  final SnookerMatch match;
  final Future<void> Function(SnookerAction action) onAction;

  @override
  Widget build(BuildContext context) {
    final frame = match.state.frame;
    return switch (frame.pending) {
      RefereeDecision.missResolution => _card(context, 'Foul and a miss', [
        _button(
          'Opponent plays',
          const ResolveMiss(MissChoice.opponentPlaysLie),
        ),
        _button(
          'Striker plays again',
          const ResolveMiss(MissChoice.strikerPlaysAgain),
        ),
        _button(
          'Replace balls',
          const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
        ),
      ]),
      RefereeDecision.freeBall => _card(
        context,
        'Is the incoming player awarded a free ball?',
        [
          _button('No free ball', const DecideFreeBall(awarded: false)),
          _button('Award free ball', const DecideFreeBall(awarded: true)),
        ],
      ),
      RefereeDecision.nominateFreeBall => _card(
        context,
        'Nominate the free ball',
        [
          for (final ball in colourSequence)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 8),
              child: BallButton(
                ball: ball,
                onPressed: () => onAction(NominateFreeBall(ball)),
              ),
            ),
        ],
      ),
      RefereeDecision.respottedStriker => _card(
        context,
        'Scores are level. Who plays the re-spotted black?',
        [
          for (final player in match.players)
            _button(player.displayName, ChooseRespottedStriker(player.slot)),
        ],
      ),
      RefereeDecision.none => const SizedBox.shrink(),
    };
  }

  Widget _card(BuildContext context, String title, List<Widget> children) {
    return Card(
      color: PotiqColors.emeraldSoft,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Wrap(children: children),
          ],
        ),
      ),
    );
  }

  Widget _button(String label, SnookerAction action) {
    return Padding(
      padding: const EdgeInsets.only(right: 8, bottom: 8),
      child: FilledButton(
        onPressed: () => onAction(action),
        child: Text(label),
      ),
    );
  }
}

class _ShotTimer extends StatelessWidget {
  const _ShotTimer({
    required this.running,
    required this.onStart,
    required this.onStop,
  });

  final bool running;
  final VoidCallback onStart;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Expanded(child: Text('Shot timer')),
        TextButton(
          onPressed: running ? onStop : onStart,
          child: Text(running ? 'Stop timer' : 'Start timer'),
        ),
      ],
    );
  }
}

class _FoulSheet extends StatefulWidget {
  const _FoulSheet({required this.kind, required this.andMiss});

  final FoulKind kind;
  final bool andMiss;

  @override
  State<_FoulSheet> createState() => _FoulSheetState();
}

class _FoulSheetState extends State<_FoulSheet> {
  late FoulKind _kind = widget.kind;
  SnookerBall? _involved;
  var _cueOff = false;
  final _off = <SnookerBall>{};
  final _potted = <SnookerBall>{};

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.andMiss ? 'Foul and a miss' : 'Foul',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            const Text(
              'The penalty is at least 4, or the value of the ball on or the ball involved when that is higher.',
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                for (final kind in FoulKind.values)
                  ChoiceChip(
                    label: Text(_kindLabel(kind)),
                    selected: _kind == kind,
                    onSelected: widget.andMiss
                        ? null
                        : (selected) {
                            if (selected) {
                              setState(() => _kind = kind);
                            }
                          },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            const Text('Ball involved, if any'),
            Wrap(
              spacing: 8,
              children: [
                for (final ball in SnookerBall.values)
                  FilterChip(
                    label: Text(ball.label),
                    selected: _involved == ball,
                    onSelected: (selected) =>
                        setState(() => _involved = selected ? ball : null),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Cue ball potted or off the table'),
              value: _cueOff,
              onChanged: (value) => setState(() => _cueOff = value),
            ),
            const Text('Object balls off the table'),
            _balls(_off),
            const Text('Balls potted on the foul'),
            _balls(_potted),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                Navigator.pop(
                  context,
                  DeclareFoul(
                    kind: _kind,
                    ballInvolved: _involved,
                    cueBallOff: _cueOff,
                    objectBallsOff: _off.toList(),
                    ballsPotted: _potted.toList(),
                    andMiss: widget.andMiss,
                  ),
                );
              },
              child: const Text('Apply foul'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _balls(Set<SnookerBall> selected) {
    return Wrap(
      spacing: 8,
      children: [
        for (final ball in SnookerBall.values)
          FilterChip(
            label: Text(ball.label),
            selected: selected.contains(ball),
            onSelected: (value) => setState(() {
              if (value) {
                selected.add(ball);
              } else {
                selected.remove(ball);
              }
            }),
          ),
      ],
    );
  }
}

String _kindLabel(FoulKind kind) {
  return switch (kind) {
    FoulKind.failedToHitBallOn => 'Failed to hit the ball on',
    FoulKind.inOff => 'In-off',
    FoulKind.wrongBall => 'Wrong ball',
    FoulKind.ballNotOnPotted => 'Potted a ball not on',
    FoulKind.ballOffTable => 'Ball off the table',
    FoulKind.cueBallOffTable => 'Cue ball off the table',
    FoulKind.pushStroke => 'Push stroke',
    FoulKind.doubleHit => 'Double hit',
    FoulKind.jumpShot => 'Jump shot',
    FoulKind.feetOffFloor => 'Both feet off the floor',
    FoulKind.ballNotAtRest => 'Played before balls were at rest',
    FoulKind.touchingBall => 'Moved a touching ball',
    FoulKind.playedOutOfTurn => 'Played out of turn',
  };
}
