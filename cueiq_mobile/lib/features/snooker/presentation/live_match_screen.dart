import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_frame_strip.dart';
import '../../live_match/presentation/dedicated_scoreboard_screen.dart';
import '../../live_match/presentation/scoreboard_mappers.dart';
import '../../subscriptions/domain/premium_entitlement.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../data/supabase_match_repository.dart';
import '../domain/snooker_actions.dart';
import '../domain/snooker_ball.dart';
import '../domain/snooker_engine.dart';
import 'ball_style.dart';
import 'player_avatar.dart';
import 'snooker_foul_decision_sheet.dart';
import 'shot_timer_display.dart';
import 'snooker_tactical_controls.dart';
import 'quick_scoring_panel.dart';

class LiveMatchScreen extends StatefulWidget {
  const LiveMatchScreen({
    super.key,
    required this.match,
    required this.repository,
    this.hasPremiumAccess = false,
    this.onPremiumRequired,
  });

  final SnookerMatch match;
  final MatchRepository repository;
  final bool hasPremiumAccess;
  final ValueChanged<PremiumFeature>? onPremiumRequired;

  static const undoKey = Key('scoring-undo');
  static const scoreboardKey = Key('scoring-dedicated-scoreboard');

  @override
  State<LiveMatchScreen> createState() => _LiveMatchScreenState();
}

class _LiveMatchScreenState extends State<LiveMatchScreen> {
  late SnookerMatch _match;
  String? _error;
  var _busy = false;
  late final Stopwatch _shotClock;
  Timer? _ticker;
  var _quickScoring = false;

  @override
  void initState() {
    super.initState();
    _match = widget.match;
    _quickScoring = _match.state.quickScoring;
    _shotClock = Stopwatch()..start();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _shotClock.stop();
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
          const RulebookAppBarAction(mode: RulebookMode.standard),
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
          IconButton(
            key: LiveMatchScreen.scoreboardKey,
            tooltip: 'Open read-only scoreboard',
            onPressed: _showDedicatedScoreboard,
            icon: const Icon(Icons.tv_outlined),
          ),
        ],
      ),
      body: Column(
        children: [
          _Scoreboard(match: _match),
          if (!_quickScoring)
            _EventShotTimer(
              elapsed: _shotClock.elapsed,
              running: _shotClock.isRunning,
              onToggle: _toggleShotTimer,
            ),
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
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: false,
                      label: Text('Detailed scoring'),
                    ),
                    ButtonSegment(value: true, label: Text('Quick scoring')),
                  ],
                  selected: {_quickScoring},
                  onSelectionChanged: locked
                      ? null
                      : (selection) =>
                            _setQuickScoring(selection.first),
                ),
                const SizedBox(height: 8),
                if (_quickScoring)
                  QuickScoringPanel(
                    names: [
                      _match.player(0).displayName,
                      _match.player(1).displayName,
                    ],
                    scores: frame.scores,
                    locked: locked,
                    canUndo: _match.events.isNotEmpty,
                    onAddPoints: (side, points) =>
                        _commit(QuickAddPoints(side: side, points: points)),
                    onFoul: (side, points) =>
                        _commit(QuickFoul(offenderSide: side, points: points)),
                    onUndo: _undo,
                    onEndFrame: _endQuickFrame,
                  )
                else ...[
                  _DecisionPanel(match: _match, onAction: _commit),
                  _StatGrid(match: _match),
                  SnookerTacticalControls(
                    snookered: frame.snookerInPlay,
                    locked: locked,
                    onMarkSnookered: () => _commit(const MarkSnookerLaid()),
                    onSuccessfulEscape: () =>
                        _commit(const RecordEscapeAttempt(successful: true)),
                    onFailedEscape: () => _openFoul(
                      FoulKind.failedToHitBallOn,
                      escapeAttempt: true,
                    ),
                    keyPrefix: 'snooker',
                  ),
                  const SizedBox(height: 10),
                  _RecentShots(match: _match),
                  const SizedBox(height: 8),
                  ExpansionTile(
                    title: const Text('Special actions'),
                    children: [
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
                        () => _pickBall(
                          'Which ball is the cue ball touching?',
                          (ball) {
                            _commit(DeclareTouchingBall(ball));
                          },
                        ),
                      ),
                      _special('Accidental movement', _accidental),
                      _special(
                        'Push stroke',
                        () => _openFoul(FoulKind.pushStroke),
                      ),
                      _special(
                        'Double hit',
                        () => _openFoul(FoulKind.doubleHit),
                      ),
                      _special('Jump shot', () => _openFoul(FoulKind.jumpShot)),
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
                        () => _openFoul(FoulKind.playedOutOfTurn),
                      ),
                      _special('Stalemate and re-rack', _stalemate),
                      _special('Concede frame', _concede),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (!_quickScoring)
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
          if (!_quickScoring && frame.freeBall)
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
          if (!_quickScoring)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('fluke-marker'),
                          onPressed: locked
                              ? null
                              : () =>
                                    _commit(SetFlukeMarker(!frame.flukeArmed)),
                          icon: Icon(
                            frame.flukeArmed
                                ? Icons.auto_awesome
                                : Icons.auto_awesome_outlined,
                            color: frame.flukeArmed
                                ? PotiqColors.warning
                                : null,
                          ),
                          label: Text(
                            frame.flukeArmed ? 'Fluke armed' : 'Fluke',
                          ),
                          style: frame.flukeArmed
                              ? OutlinedButton.styleFrom(
                                  foregroundColor: PotiqColors.warning,
                                  side: const BorderSide(
                                    color: PotiqColors.warning,
                                  ),
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      _action('Safety', const SafetyShot(), locked),
                      const SizedBox(width: 8),
                      _action('Miss', const MissedPot(), locked),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: locked
                              ? null
                              : () => _openFoul(FoulKind.failedToHitBallOn),
                          icon: const Icon(Icons.gavel_outlined),
                          label: const Text('Foul'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: locked
                              ? null
                              : () => _openFoul(
                                  FoulKind.failedToHitBallOn,
                                  andMiss: true,
                                ),
                          icon: const Icon(Icons.gavel_outlined),
                          label: const Text('Foul and Miss'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: _busy ? null : _undo,
                          icon: const Icon(Icons.undo_rounded),
                          label: const Text('Undo'),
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
      child: OutlinedButton.icon(
        onPressed: locked ? null : () => _commit(action),
        icon: Icon(_actionIcon(action)),
        label: Text(label),
      ),
    );
  }

  IconData _actionIcon(SnookerAction action) => switch (action) {
    SafetyShot() => Icons.shield_outlined,
    MissedPot() => Icons.remove_circle_outline,
    DeclareFoul() => Icons.gavel_outlined,
    _ => Icons.sports_score_outlined,
  };

  Future<void> _endQuickFrame() async {
    final winner = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End frame'),
        content: const Text('Select the player who won this frame.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          for (final side in [0, 1])
            FilledButton.tonal(
              key: Key('quick-winner-$side'),
              onPressed: () => Navigator.pop(context, side),
              child: Text('${_match.player(side).displayName} wins'),
            ),
        ],
      ),
    );
    if (winner == null || !mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm frame result'),
        content: Text(
          '${_match.player(winner).displayName} will be recorded as the frame winner.',
        ),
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
    if (confirmed == true && mounted) await _commit(EndQuickFrame(winner));
  }

  Widget _special(String label, VoidCallback onTap) {
    return ListTile(
      leading: Icon(_specialIcon(label), color: PotiqColors.emerald),
      title: Text(label),
      onTap: _busy || _match.state.matchOver ? null : onTap,
    );
  }

  IconData _specialIcon(String label) => switch (label) {
    'Multiple reds on one shot' => Icons.filter_2_rounded,
    'Mark opening break-off' => Icons.sports_score_outlined,
    'Touching ball' => Icons.circle_outlined,
    'Accidental movement' => Icons.touch_app_outlined,
    'Push stroke' ||
    'Double hit' ||
    'Jump shot' ||
    'Wrong ball played' ||
    'Played out of turn' ||
    'Ball forced off the table' => Icons.gavel_outlined,
    'Stalemate and re-rack' => Icons.refresh_rounded,
    'Concede frame' => Icons.flag_outlined,
    _ => Icons.more_horiz,
  };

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
      action is RecordQuickVisit ||
      action is SafetyShot ||
      action is MissedPot ||
      action is DeclareFoul ||
      action is AccidentalMovement ||
      action is MarkSnookerLaid ||
      action is RecordEscapeAttempt;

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
    final physicalShot = _isPhysicalShot(action);
    final duration = physicalShot && action is! RecordQuickVisit
        ? _shotClock.elapsedMilliseconds
        : null;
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
          _quickScoring = _match.state.quickScoring;
          if (physicalShot) _shotClock.reset();
          final frame = _match.state.frame;
          if (_match.state.matchOver ||
              frame.frameOver ||
              frame.pending != RefereeDecision.none) {
            _shotClock.stop();
          } else if (!_shotClock.isRunning) {
            _shotClock.start();
          }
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

  Future<void> _setQuickScoring(bool enabled) async {
    setState(() => _quickScoring = enabled);
    await _commit(SetQuickScoring(enabled));
    if (mounted && _match.state.quickScoring != enabled) {
      setState(() => _quickScoring = _match.state.quickScoring);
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
          _quickScoring = _match.state.quickScoring;
          _shotClock.reset();
          if (_match.state.matchOver ||
              _match.state.frame.frameOver ||
              _match.state.frame.pending != RefereeDecision.none) {
            _shotClock.stop();
          } else {
            _shotClock.start();
          }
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

  Future<void> _showDedicatedScoreboard() => Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      builder: (_) => DedicatedScoreboardScreen(
        viewModel: ScoreboardMappers.standardSnooker(_match),
      ),
    ),
  );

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
    if (!_shotClock.isRunning) _shotClock.start();
    if (mounted) setState(() {});
  }

  void _toggleShotTimer() {
    if (_shotClock.isRunning) {
      _shotClock.stop();
      if (mounted) setState(() {});
    } else {
      _startTimer();
    }
  }

  Future<void> _openFoul(
    FoulKind kind, {
    bool andMiss = false,
    bool escapeAttempt = false,
  }) async {
    final declared = await showModalBottomSheet<DeclareFoul>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SnookerFoulDecisionSheet(
        frame: _match.state.frame,
        initialKind: kind,
        initialReplay: andMiss,
        escapeAttempt: escapeAttempt,
      ),
    );
    if (declared != null) {
      await _commit(declared);
      if (declared.andMiss && mounted) {
        await _commit(
          const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
        );
      }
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
    await _openFoul(FoulKind.touchingBall);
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
                      active:
                          !state.quickScoring &&
                          frame.striker == slot &&
                          !state.matchOver,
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
            avatarId: player.avatarId,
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
    final trailingSlot = frame.scores[0] < frame.scores[1] ? 0 : 1;
    final pointsNeededToDraw =
        frame.scores[trailingSlot == 0 ? 1 : 0] - frame.scores[trailingSlot];
    final penaltyPointsNeededToStayInContention = deficit > remaining
        ? deficit - remaining
        : 0;
    final player = match.player(frame.striker);
    final cells = [
      ('Current break', '${frame.currentBreak}'),
      ('Highest break', '${state.highestBreak}'),
      ('Points left', '$remaining'),
      ('Reds remaining', '${frame.reds}'),
      ('Score difference', '$deficit'),
      if (pointsNeededToDraw > 0) ...[
        ('Trailing player to draw', '$pointsNeededToDraw'),
        ('Trailing player to win', '${pointsNeededToDraw + 1}'),
      ],
      if (penaltyPointsNeededToStayInContention > 0)
        (
          'Penalty needed to stay in contention',
          '$penaltyPointsNeededToStayInContention',
        ),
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
                  event.action is RecordQuickVisit ||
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

class _EventShotTimer extends StatelessWidget {
  const _EventShotTimer({
    required this.elapsed,
    required this.running,
    required this.onToggle,
  });

  final Duration elapsed;
  final bool running;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.fromLTRB(10, 7, 10, 0),
      color: PotiqColors.emeraldTint,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          children: [
            ShotTimerDisplay(elapsed: elapsed),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [const Text('Shot timer')],
              ),
            ),
            IconButton(
              tooltip: running ? 'Pause shot timing' : 'Resume shot timing',
              onPressed: onToggle,
              icon: Icon(
                running ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
