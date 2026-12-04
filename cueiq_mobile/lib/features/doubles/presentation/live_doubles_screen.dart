import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';
import '../../snooker/presentation/ball_style.dart';
import '../data/doubles_records.dart';
import '../data/doubles_repository.dart';
import '../domain/doubles_state.dart';
import '../domain/doubles_table.dart';

class LiveDoublesScreen extends StatefulWidget {
  const LiveDoublesScreen({
    super.key,
    required this.match,
    required this.repository,
  });

  final DoublesMatchRecord match;
  final DoublesRepository repository;

  static const undoKey = Key('doubles-undo');

  @override
  State<LiveDoublesScreen> createState() => _LiveDoublesScreenState();
}

class _LiveDoublesScreenState extends State<LiveDoublesScreen> {
  late DoublesMatchRecord _match;
  String? _error;
  String? _notice;
  var _details = false;

  @override
  void initState() {
    super.initState();
    _match = widget.match;
  }

  @override
  Widget build(BuildContext context) {
    final state = _match.state;
    final frame = state.frame;
    final locked =
        state.matchOver ||
        frame.frameOver ||
        frame.pending != RefereeDecision.none;
    final striker = _match.player(frame.striker);
    return Scaffold(
      appBar: AppBar(
        title: Text(_match.mode.label),
        actions: [
          IconButton(
            key: LiveDoublesScreen.undoKey,
            onPressed: _match.events.any((event) => !event.isUndo)
                ? _undo
                : null,
            icon: const Icon(Icons.undo),
            tooltip: 'Undo',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(_match.title(), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Frame ${state.frameNumber} · ${state.framesWon[0]}–${state.framesWon[1]} · Best of ${state.bestOf}',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _TeamScore(
                name: 'Team A',
                score: frame.scores[0],
                active: DoublesRotation.teamOf(frame.striker) == 0,
              ),
              const SizedBox(width: 8),
              _TeamScore(
                name: 'Team B',
                score: frame.scores[1],
                active: DoublesRotation.teamOf(frame.striker) == 1,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            state.matchOver
                ? '${DoublesRotation.teamName(state.matchWinner!)} wins the match'
                : 'At the table: ${DoublesRotation.role(frame.striker)} ${striker.displayName}',
          ),
          Text(
            'Ball on: ${DoublesTable.ballOnLabel(frame)} · Remaining ${DoublesTable.pointsRemaining(frame)}',
          ),
          Text(
            'Break ${frame.currentBreak} · ${DoublesRotation.role(frame.striker)} highest ${state.highestFor(frame.striker)}',
          ),
          if (frame.cueBallInHand) const Text('Cue ball in hand'),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          if (_notice != null) Text(_notice!),
          const SizedBox(height: 8),
          const Text('Saved on this phone.'),
          const SizedBox(height: 12),
          if (frame.pending != RefereeDecision.none)
            _Decision(frame: frame, onAction: _commit),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final ball in SnookerBall.values)
                BallButton(
                  key: Key('doubles-ball-${ball.name}'),
                  ball: ball,
                  enabled: !locked && DoublesTable.canPot(frame, ball),
                  onPressed: locked ? null : () => _commit(PotBall(ball)),
                ),
            ],
          ),
          ExpansionTile(
            title: const Text('Special Actions'),
            tilePadding: EdgeInsets.zero,
            children: [
              ListTile(
                title: Text(
                  frame.flukeArmed ? 'Cancel Fluke marker' : 'Fluke next pot',
                ),
                onTap: locked
                    ? null
                    : () => _commit(SetFlukeMarker(!frame.flukeArmed)),
              ),
              if (frame.reds >= 2 &&
                  !frame.awaitingColour &&
                  !frame.coloursPhase)
                ListTile(
                  title: const Text('Multiple reds on one shot'),
                  onTap: locked ? null : _multipleReds,
                ),
              if (frame.pending == RefereeDecision.none && !_breakOffMarked)
                if (_openingShot case final opening?)
                  ListTile(
                    title: Text(
                      'Mark opening break-off · ${_match.player(opening.playerSlot!).displayName}',
                    ),
                    onTap: locked
                        ? null
                        : () => _commit(MarkBreakOff(opening.id)),
                  ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton(
                onPressed: locked ? null : () => _commit(const MissedPot()),
                child: const Text('Miss'),
              ),
              OutlinedButton(
                onPressed: locked ? null : () => _commit(const SafetyShot()),
                child: const Text('Safety'),
              ),
              OutlinedButton(
                onPressed: locked ? null : _foul,
                child: const Text('Foul'),
              ),
              OutlinedButton(
                onPressed: locked
                    ? null
                    : () => _commit(const DeclareStalemate()),
                child: const Text('Stalemate'),
              ),
              OutlinedButton(
                onPressed: state.matchOver ? null : _concede,
                child: const Text('Concede frame'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() => _details = !_details),
            child: Text(_details ? 'Hide extra details' : 'Extra details'),
          ),
          if (_details) _Details(match: _match),
        ],
      ),
    );
  }

  Future<void> _commit(SnookerAction action) async {
    final result = await widget.repository.commit(_match, action);
    if (!mounted) {
      return;
    }
    setState(() {
      _match = result.match ?? _match;
      _error = result.error;
      _notice = result.notice;
    });
  }

  DoublesEvent? get _openingShot {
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

  Future<void> _undo() async {
    final result = await widget.repository.undo(_match);
    if (!mounted) {
      return;
    }
    setState(() {
      _match = result.match ?? _match;
      _error = result.error;
      _notice = result.notice;
    });
  }

  Future<void> _foul() async {
    final action = await showModalBottomSheet<DeclareFoul>(
      context: context,
      builder: (context) => const _FoulSheet(),
    );
    if (action != null) {
      await _commit(action);
    }
  }

  Future<void> _concede() async {
    final team = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Concede this frame?'),
        content: const Text(
          'The other team wins the frame. The losing team breaks the next frame.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 0),
            child: const Text('Team A concedes'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 1),
            child: const Text('Team B concedes'),
          ),
        ],
      ),
    );
    if (team != null) {
      await _commit(ConcedeFrame(slot: team));
    }
  }
}

class _TeamScore extends StatelessWidget {
  const _TeamScore({
    required this.name,
    required this.score,
    required this.active,
  });

  final String name;
  final int score;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Card(
        color: active ? PotiqColors.emeraldSoft : null,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Text(name),
              Text('$score', style: Theme.of(context).textTheme.headlineMedium),
            ],
          ),
        ),
      ),
    );
  }
}

class _Details extends StatelessWidget {
  const _Details({required this.match});

  final DoublesMatchRecord match;

  @override
  Widget build(BuildContext context) {
    final state = match.state;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('This frame'),
        for (final player in match.players)
          Text(
            '${DoublesRotation.role(player.slot)} ${player.displayName}: ${state.frame.contributions[player.slot]} points, highest break ${state.highestFor(player.slot)}',
          ),
        const SizedBox(height: 8),
        const Text('Match contributions'),
        for (final player in match.players)
          Text(
            '${DoublesRotation.role(player.slot)} ${player.displayName}: ${state.contributions[player.slot]}',
          ),
        const SizedBox(height: 8),
        Text('${match.events.length} recorded events, including undo.'),
        const SizedBox(height: 8),
        const Text('Scoring history'),
        for (final event in match.events)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(event.isUndo ? 'Undo' : describeAction(event.action)),
            subtitle: Text(
              'Frame ${event.frameNumber}${event.pointsAwarded > 0 ? ' · ${event.pointsAwarded} points' : ''}',
            ),
          ),
      ],
    );
  }
}

class _Decision extends StatelessWidget {
  const _Decision({required this.frame, required this.onAction});

  final DoublesFrame frame;
  final ValueChanged<SnookerAction> onAction;

  @override
  Widget build(BuildContext context) {
    final children = switch (frame.pending) {
      RefereeDecision.freeBall => [
        _button('Free ball awarded', const DecideFreeBall(awarded: true)),
        _button('No free ball', const DecideFreeBall(awarded: false)),
      ],
      RefereeDecision.nominateFreeBall => [
        for (final ball in colourSequence)
          _button(ball.label, NominateFreeBall(ball)),
      ],
      RefereeDecision.missResolution => [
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
      ],
      RefereeDecision.respottedStriker => [
        for (var slot = 0; slot < 4; slot++)
          _button(
            '${DoublesRotation.role(slot)} plays',
            ChooseRespottedStriker(slot),
          ),
      ],
      RefereeDecision.none => <Widget>[],
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Wrap(spacing: 8, runSpacing: 8, children: children),
      ),
    );
  }

  Widget _button(String label, SnookerAction action) {
    return OutlinedButton(
      onPressed: () => onAction(action),
      child: Text(label),
    );
  }
}

class _FoulSheet extends StatelessWidget {
  const _FoulSheet();

  @override
  Widget build(BuildContext context) {
    Future<void> plain(
      FoulKind kind, {
      bool andMiss = false,
      bool cueOff = false,
    }) async {
      Navigator.pop(
        context,
        DeclareFoul(kind: kind, andMiss: andMiss, cueBallOff: cueOff),
      );
    }

    Future<void> withBall(
      FoulKind kind, {
      bool potted = false,
      bool offTable = false,
    }) async {
      final ball = await showDialog<SnookerBall>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Which ball?'),
          children: [
            for (final ball in SnookerBall.values)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, ball),
                child: Text(ball.label),
              ),
          ],
        ),
      );
      if (ball == null || !context.mounted) {
        return;
      }
      Navigator.pop(
        context,
        DeclareFoul(
          kind: kind,
          ballInvolved: ball,
          ballsPotted: potted ? [ball] : const [],
          objectBallsOff: offTable ? [ball] : const [],
        ),
      );
    }

    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: const Text('Failed to hit ball on'),
            onTap: () => plain(FoulKind.failedToHitBallOn),
          ),
          ListTile(
            title: const Text('In-off'),
            onTap: () => plain(FoulKind.inOff, cueOff: true),
          ),
          ListTile(
            title: const Text('Foul and a miss'),
            onTap: () => plain(FoulKind.failedToHitBallOn, andMiss: true),
          ),
          ListTile(
            title: const Text('Wrong ball'),
            onTap: () => withBall(FoulKind.wrongBall),
          ),
          ListTile(
            title: const Text('Ball not on potted'),
            onTap: () => withBall(FoulKind.ballNotOnPotted, potted: true),
          ),
          ListTile(
            title: const Text('Ball off the table'),
            onTap: () => withBall(FoulKind.ballOffTable, offTable: true),
          ),
          ListTile(
            title: const Text('Cue ball off the table'),
            onTap: () => plain(FoulKind.cueBallOffTable, cueOff: true),
          ),
          ListTile(
            title: const Text('Push stroke'),
            onTap: () => plain(FoulKind.pushStroke),
          ),
          ListTile(
            title: const Text('Double hit'),
            onTap: () => plain(FoulKind.doubleHit),
          ),
          ListTile(
            title: const Text('Jump shot'),
            onTap: () => plain(FoulKind.jumpShot),
          ),
          ListTile(
            title: const Text('Both feet off the floor'),
            onTap: () => plain(FoulKind.feetOffFloor),
          ),
          ListTile(
            title: const Text('Ball not at rest'),
            onTap: () => plain(FoulKind.ballNotAtRest),
          ),
          ListTile(
            title: const Text('Touching ball moved'),
            onTap: () => withBall(FoulKind.touchingBall),
          ),
          ListTile(
            title: const Text('Played out of turn'),
            onTap: () => plain(FoulKind.playedOutOfTurn),
          ),
        ],
      ),
    );
  }
}
