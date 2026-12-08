import 'package:material_ui/material_ui.dart';

import '../domain/snooker_actions.dart';
import '../domain/snooker_ball.dart';
import '../domain/snooker_engine.dart';
import '../domain/snooker_state.dart';

/// Common referee/scorer input for snooker fouls. The selected action is still
/// interpreted by the owning game mode's scoring engine.
class SnookerFoulDecisionSheet extends StatefulWidget {
  const SnookerFoulDecisionSheet({
    super.key,
    required this.frame,
    this.initialKind = FoulKind.failedToHitBallOn,
    this.initialReplay = false,
    this.escapeAttempt = false,
  });

  final FrameState frame;
  final FoulKind initialKind;
  final bool initialReplay;
  final bool escapeAttempt;

  @override
  State<SnookerFoulDecisionSheet> createState() =>
      _SnookerFoulDecisionSheetState();
}

class _SnookerFoulDecisionSheetState extends State<SnookerFoulDecisionSheet> {
  late FoulKind _kind = widget.initialKind;
  SnookerBall? _involved;
  bool _cueOff = false;
  final _off = <SnookerBall>{};
  final _potted = <SnookerBall>{};
  late bool _replay = widget.initialReplay;
  bool _freeBallTaken = false;
  late final TextEditingController _confirmed = TextEditingController();
  bool _submitting = false;

  List<int> get _involvedValues => [
    if (_involved != null) _involved!.points,
    ..._off.map((ball) => ball.points),
    ..._potted.map((ball) => ball.points),
  ];

  int get _automatic => SnookerEngine.foulPenalty(
    ballOnValue: SnookerEngine.ballOnValue(widget.frame),
    involved: _involvedValues,
  );

  @override
  void initState() {
    super.initState();
    _lastAutomatic = _automatic;
    _confirmed.text = '$_automatic';
  }

  @override
  void dispose() {
    _confirmed.dispose();
    super.dispose();
  }

  void _refreshAutomatic() {
    final oldAuto = _lastAutomatic;
    setState(() {
      if (_confirmed.text == '$oldAuto') _confirmed.text = '$_automatic';
      _lastAutomatic = _automatic;
    });
  }

  int? _lastAutomatic;

  void _dismissKeyboard() => FocusManager.instance.primaryFocus?.unfocus();

  void _submit(int confirmed) {
    if (_submitting) return;
    _submitting = true;
    _dismissKeyboard();
    Navigator.of(context).pop(
      DeclareFoul(
        kind: _kind,
        ballInvolved: _involved,
        cueBallOff:
            _cueOff ||
            _kind == FoulKind.inOff ||
            _kind == FoulKind.cueBallOffTable,
        objectBallsOff: {
          ..._off,
          if (_kind == FoulKind.ballOffTable && _involved != null) _involved!,
        }.toList(),
        ballsPotted: {
          ..._potted,
          if (_kind == FoulKind.ballNotOnPotted && _involved != null)
            _involved!,
        }.toList(),
        andMiss: _kind != FoulKind.playedOutOfTurn && _replay,
        automaticPenalty: _automatic,
        confirmedPenalty: confirmed,
        freeBallTaken: _freeBallTaken,
        escapeAttempt: widget.escapeAttempt,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _lastAutomatic ??= _automatic;
    final confirmed = int.tryParse(_confirmed.text);
    final canReplay = _kind != FoulKind.playedOutOfTurn;
    final needsBall =
        _kind == FoulKind.wrongBall ||
        _kind == FoulKind.ballOffTable ||
        _kind == FoulKind.ballNotOnPotted ||
        _kind == FoulKind.touchingBall;
    final viewInsets = MediaQuery.viewInsetsOf(context);
    final screenHeight = MediaQuery.sizeOf(context).height;
    final availableHeight = (screenHeight - viewInsets.bottom - 24).clamp(
      240.0,
      680.0,
    );
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      padding: EdgeInsets.only(bottom: viewInsets.bottom),
      child: SafeArea(
        child: SizedBox(
          height: availableHeight,
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Foul decision',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final kind in FoulKind.values)
                            ChoiceChip(
                              label: Text(_kindLabel(kind)),
                              selected: _kind == kind,
                              onSelected: (selected) {
                                if (!selected) return;
                                setState(() {
                                  _kind = kind;
                                  _involved = null;
                                  _off.clear();
                                  _potted.clear();
                                  _cueOff = false;
                                  if (kind == FoulKind.playedOutOfTurn) {
                                    _replay = false;
                                  }
                                });
                                _refreshAutomatic();
                              },
                            ),
                        ],
                      ),
                      if (needsBall) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<SnookerBall>(
                          initialValue: _involved,
                          decoration: const InputDecoration(
                            labelText: 'Ball involved',
                          ),
                          items: [
                            for (final ball in SnookerBall.values)
                              DropdownMenuItem(
                                value: ball,
                                child: Text(ball.label),
                              ),
                          ],
                          onChanged: (ball) {
                            setState(() => _involved = ball);
                            _refreshAutomatic();
                          },
                        ),
                      ],
                      if (_kind == FoulKind.inOff ||
                          _kind == FoulKind.cueBallOffTable)
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Cue ball off the table'),
                          value: _cueOff,
                          onChanged: (value) => setState(() => _cueOff = value),
                        ),
                      if (_kind == FoulKind.ballOffTable) ...[
                        const Text('Object ball(s) off the table'),
                        _ballChips(_off),
                      ],
                      if (_kind == FoulKind.ballNotOnPotted) ...[
                        const Text('Ball(s) potted on the foul'),
                        _ballChips(_potted),
                      ],
                      const SizedBox(height: 8),
                      Text('Automatically calculated foul value: $_automatic'),
                      TextField(
                        key: const Key('confirmed-foul-value'),
                        controller: _confirmed,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _dismissKeyboard(),
                        onTapOutside: (_) => _dismissKeyboard(),
                        decoration: const InputDecoration(
                          labelText: 'Confirmed foul value (4–7)',
                          suffixIcon: _KeyboardDoneButton(),
                        ),
                        onChanged: (_) => setState(() {}),
                      ),
                      const SizedBox(height: 8),
                      const Text('Free ball taken?'),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('No')),
                          ButtonSegment(value: true, label: Text('Yes')),
                        ],
                        selected: {_freeBallTaken},
                        onSelectionChanged: _replay
                            ? null
                            : (values) =>
                                  setState(() => _freeBallTaken = values.first),
                      ),
                      const SizedBox(height: 8),
                      const Text('What happens next?'),
                      RadioGroup<bool>(
                        groupValue: _replay,
                        onChanged: (value) => setState(() {
                          _replay = value ?? false;
                          if (_replay) _freeBallTaken = false;
                        }),
                        child: Column(
                          children: [
                            RadioListTile<bool>(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Incoming player plays from current positions',
                              ),
                              value: false,
                            ),
                            RadioListTile<bool>(
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Offending player replays the original shot',
                              ),
                              value: true,
                              enabled: canReplay,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    key: const Key('confirm-foul-decision'),
                    onPressed:
                        _submitting ||
                            confirmed == null ||
                            confirmed < 4 ||
                            confirmed > 7 ||
                            (_kind == FoulKind.wrongBall && _involved == null)
                        ? null
                        : () => _submit(confirmed),
                    child: const Text('Confirm foul decision'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ballChips(Set<SnookerBall> selected) => Wrap(
    spacing: 6,
    children: [
      for (final ball in SnookerBall.values)
        FilterChip(
          label: Text(ball.label),
          selected: selected.contains(ball),
          onSelected: (value) {
            setState(() => value ? selected.add(ball) : selected.remove(ball));
            _refreshAutomatic();
          },
        ),
    ],
  );

  String _kindLabel(FoulKind kind) => switch (kind) {
    FoulKind.failedToHitBallOn => 'Failed to hit ball on',
    FoulKind.inOff => 'In-off',
    FoulKind.wrongBall => 'Wrong ball',
    FoulKind.ballNotOnPotted => 'Ball not on potted',
    FoulKind.ballOffTable => 'Ball off table',
    FoulKind.cueBallOffTable => 'Cue ball off table',
    FoulKind.pushStroke => 'Push stroke',
    FoulKind.doubleHit => 'Double hit',
    FoulKind.jumpShot => 'Jump shot',
    FoulKind.feetOffFloor => 'Feet off floor',
    FoulKind.ballNotAtRest => 'Ball not at rest',
    FoulKind.touchingBall => 'Touching ball',
    FoulKind.playedOutOfTurn => 'Played out of turn',
  };
}

class _KeyboardDoneButton extends StatelessWidget {
  const _KeyboardDoneButton();

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => FocusManager.instance.primaryFocus?.unfocus(),
    child: const Text('Done'),
  );
}
