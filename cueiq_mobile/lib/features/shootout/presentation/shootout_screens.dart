import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../authentication/auth_repository.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/data/match_repository.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';
import '../../snooker/domain/snooker_state.dart';
import '../../snooker/presentation/ball_style.dart';
import '../../snooker/presentation/snooker_foul_decision_sheet.dart';
import '../../snooker/presentation/snooker_tactical_controls.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../data/shootout_store.dart';
import '../data/shootout_audio_service.dart';
import '../domain/shootout_game.dart';
import '../../live_match/presentation/dedicated_scoreboard_screen.dart';
import '../../live_match/presentation/local_mode_scoreboard_mappers.dart';

class ShootoutHomeScreen extends StatelessWidget {
  const ShootoutHomeScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });
  final PlayerAccount account;
  final MatchRepository profiles;
  final ShootoutRepository store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Shootout'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.shootoutTimed)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Fast, timed snooker using the standard PotIQ rules.'),
        const SizedBox(height: 16),
        FilledButton.icon(
          icon: const Icon(Icons.play_arrow),
          label: const Text('New Shootout'),
          onPressed: () async {
            final game = await Navigator.of(context).push<ShootoutGame>(
              MaterialPageRoute(
                builder: (_) => ShootoutSetupScreen(
                  account: account,
                  profiles: profiles,
                  store: store,
                ),
              ),
            );
            if (game != null && context.mounted) {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ShootoutLiveScreen(game: game, store: store),
                ),
              );
            }
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.history),
          label: const Text('Shootout history'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ShootoutHistoryScreen(store: store, createdBy: account.id),
            ),
          ),
        ),
      ],
    ),
  );
}

class ShootoutSetupScreen extends StatefulWidget {
  const ShootoutSetupScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });
  final PlayerAccount account;
  final MatchRepository profiles;
  final ShootoutRepository store;
  @override
  State<ShootoutSetupScreen> createState() => _ShootoutSetupScreenState();
}

class _ShootoutSetupScreenState extends State<ShootoutSetupScreen> {
  late final TextEditingController _first = TextEditingController(
    text: widget.account.displayName,
  );
  final _second = TextEditingController();
  final _custom = TextEditingController(text: '10');
  final _search = TextEditingController();
  final _firstSearch = TextEditingController();
  List<PlayerProfile> _found = const [];
  List<PlayerProfile> _foundFirst = const [];
  bool _playing = true;
  bool _timed = true, _customSelected = false, _busy = false;
  int _duration = 15, _bestOf = 1;
  String? _firstId, _secondId, _error;
  bool _firstGuest = false, _secondGuest = false;
  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    _custom.dispose();
    _search.dispose();
    _firstSearch.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('New Shootout'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.shootoutTimed)],
    ),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Players', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('I am playing'),
          value: _playing,
          onChanged: (value) => setState(() {
            _playing = value;
            _firstId = value ? widget.account.id : null;
            _firstGuest = !value;
            _first.text = value ? widget.account.displayName : '';
            _foundFirst = const [];
          }),
        ),
        if (!_playing) ...[
          TextField(
            controller: _firstSearch,
            decoration: const InputDecoration(
              labelText: 'Search registered player 1',
            ),
            onChanged: (value) => _searchPlayers(value, first: true),
          ),
          for (final player in _foundFirst)
            ListTile(
              title: Text(player.displayName),
              subtitle: Text(player.username),
              onTap: () => setState(() {
                _first.text = player.displayName;
                _firstId = player.id;
                _firstGuest = false;
                _foundFirst = const [];
              }),
            ),
        ],
        TextField(
          controller: _first,
          decoration: const InputDecoration(labelText: 'Player 1 (you)'),
          enabled: !_playing,
          onChanged: (_) => setState(() {
            _firstId = null;
            _firstGuest = true;
          }),
        ),
        TextField(
          controller: _search,
          decoration: const InputDecoration(
            labelText: 'Search registered player 2',
          ),
          onChanged: _searchPlayers,
        ),
        for (final player in _found)
          ListTile(
            title: Text(player.displayName),
            subtitle: Text(player.username),
            onTap: () => setState(() {
              _second.text = player.displayName;
              _secondId = player.id;
              _secondGuest = false;
              _found = const [];
            }),
          ),
        TextField(
          controller: _second,
          decoration: const InputDecoration(
            labelText: 'Player 2 or guest name',
          ),
          onChanged: (_) => setState(() {
            _secondId = null;
            _secondGuest = true;
          }),
        ),
        const SizedBox(height: 16),
        Text('Match duration', style: Theme.of(context).textTheme.titleMedium),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('Timed')),
            ButtonSegment(value: false, label: Text('Unlimited')),
          ],
          selected: {_timed},
          onSelectionChanged: (v) => setState(() => _timed = v.first),
        ),
        if (_timed) ...[
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: '15', label: Text('15 min')),
              ButtonSegment(value: '20', label: Text('20 min')),
              ButtonSegment(value: '30', label: Text('30 min')),
              ButtonSegment(value: 'custom', label: Text('Custom')),
            ],
            selected: {_customSelected ? 'custom' : '$_duration'},
            onSelectionChanged: (v) => setState(() {
              _customSelected = v.first == 'custom';
              if (!_customSelected) _duration = int.parse(v.first);
            }),
          ),
          if (_customSelected)
            TextField(
              controller: _custom,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Custom duration (minutes)',
              ),
              onChanged: (_) => setState(() {}),
            ),
        ],
        const SizedBox(height: 16),
        Text('Frames', style: Theme.of(context).textTheme.titleMedium),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 1, label: Text('1')),
            ButtonSegment(value: 3, label: Text('3')),
            ButtonSegment(value: 5, label: Text('5')),
            ButtonSegment(value: 7, label: Text('7')),
          ],
          selected: {_bestOf},
          onSelectionChanged: (v) => setState(() => _bestOf = v.first),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              _error!,
              style: const TextStyle(color: PotiqColors.danger),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: _busy ? null : _start,
          child: Text(_busy ? 'Saving…' : 'Start Shootout'),
        ),
      ],
    ),
  );

  Future<void> _searchPlayers(String text, {bool first = false}) async {
    if (text.trim().isEmpty) {
      setState(() {
        if (first) {
          _foundFirst = const [];
        } else {
          _found = const [];
        }
      });
      return;
    }
    try {
      final result = await widget.profiles.searchPlayers(text);
      if (mounted) {
        setState(() {
          if (first) {
            _foundFirst = result;
          } else {
            _found = result;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'Player search is unavailable. You can enter a guest name.',
        );
      }
    }
  }

  Future<void> _start() async {
    final firstName = _first.text.trim(), secondName = _second.text.trim();
    final customMinutes = _customSelected
        ? int.tryParse(_custom.text.trim())
        : null;
    final duration = !_timed
        ? null
        : _customSelected
        ? customMinutes
        : _duration;
    if (firstName.isEmpty ||
        secondName.isEmpty ||
        firstName.toLowerCase() == secondName.toLowerCase()) {
      setState(() => _error = 'Enter two different players.');
      return;
    }
    if (_firstId != null && _firstId == _secondId) {
      setState(() => _error = 'Choose two different registered players.');
      return;
    }
    if (_timed && (duration == null || duration <= 0)) {
      setState(() => _error = 'Enter a valid positive duration in minutes.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final now = DateTime.now().toUtc();
      final game = ShootoutEngine.start(
        id: newEntityId(),
        createdBy: widget.account.id,
        bestOf: _bestOf,
        durationMinutes: duration,
        now: now,
        players: [
          MatchParticipant(
            slot: 0,
            displayName: firstName,
            isGuest: _firstGuest,
            userId: _firstGuest ? null : (_firstId ?? widget.account.id),
          ),
          MatchParticipant(
            slot: 1,
            displayName: secondName,
            isGuest: _secondGuest,
            userId: _secondGuest ? null : _secondId,
          ),
        ],
      );
      await widget.store.save(game);
      if (mounted) Navigator.of(context).pop(game);
    } catch (_) {
      if (mounted) setState(() => _error = 'Shootout could not be started.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class ShootoutLiveScreen extends StatefulWidget {
  ShootoutLiveScreen({
    super.key,
    required this.game,
    required this.store,
    ShootoutAudioService? audio,
    ShootoutAudioPreferences? preferences,
    this.playStartCue = true,
    this.clock,
  }) : audio = audio ?? DeviceShootoutAudioService(),
       preferences = preferences ?? ShootoutAudioPreferences();
  final ShootoutGame game;
  final ShootoutRepository store;
  final ShootoutAudioService audio;
  final ShootoutAudioPreferences preferences;
  final bool playStartCue;
  final DateTime Function()? clock;
  @override
  State<ShootoutLiveScreen> createState() => _ShootoutLiveScreenState();
}

class _ShootoutLiveScreenState extends State<ShootoutLiveScreen>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  late ShootoutGame _game = widget.game;
  Timer? _ticker;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  int? _lastBeep;
  bool _saving = false;
  DateTime get _now => (widget.clock?.call() ?? DateTime.now()).toUtc();
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reconcile();
    _ticker = Timer.periodic(
      const Duration(milliseconds: 100),
      (_) => _reconcile(),
    );
    _restoreAudioPreferences();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ticker?.cancel();
    _pulse.dispose();
    unawaited(widget.audio.dispose());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reconcile();
      if (_game.audio.contains(ShootoutAudioSetting.music) &&
          !_game.audio.contains(ShootoutAudioSetting.muted) &&
          !_game.isComplete) {
        widget.audio.startMusic();
      }
    } else {
      widget.audio.stopMusic();
      widget.audio.stopEffects();
    }
  }

  Future<void> _reconcile() async {
    if (_saving || !mounted) return;
    final before = _game;
    final step = ShootoutEngine.reconcile(_game, _now);
    final next = step.game;
    final previousTransition = before.transitionUntil;
    if (next != before ||
        next.match.events.length != before.match.events.length) {
      setState(() => _game = next);
      await _save();
      if (next.transitionUntil != null &&
          previousTransition == null &&
          next.audio.contains(ShootoutAudioSetting.effects) &&
          !next.audio.contains(ShootoutAudioSetting.muted)) {
        widget.audio.playTransition();
      }
      if (next.auditEvents.length > before.auditEvents.length &&
          next.auditEvents.last.type == 'timeout' &&
          next.audio.contains(ShootoutAudioSetting.effects) &&
          !next.audio.contains(ShootoutAudioSetting.muted)) {
        widget.audio.playTimeout();
      }
      if (next.isComplete) {
        widget.audio.stopMusic();
        if (next.completionReason == 'overall_expired' ||
            next.completionReason == 'overall_timeout') {
          widget.audio.stopEffects();
        } else if (_effectsEnabled(next)) {
          widget.audio.playMatchEnd();
        }
      }
    }
    final seconds = ShootoutEngine.remainingShotSeconds(_game, _now);
    if (seconds != null && seconds <= 5 && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if ((seconds == null || seconds > 5) && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
    if (seconds != null &&
        seconds > 0 &&
        seconds <= 5 &&
        seconds != _lastBeep) {
      _lastBeep = seconds;
      if (_game.audio.contains(ShootoutAudioSetting.effects) &&
          !_game.audio.contains(ShootoutAudioSetting.muted)) {
        if (seconds == 5) {
          widget.audio.finalCountdownWarning();
        } else {
          widget.audio.countdownBeep();
        }
      }
    }
    if (seconds != _lastBeep && seconds != null && seconds > 5) {
      _lastBeep = null;
    }
    if (mounted) setState(() {});
  }

  Future<void> _save() async {
    _saving = true;
    try {
      await widget.store.save(_game);
    } finally {
      _saving = false;
    }
  }

  bool _effectsEnabled(ShootoutGame game) =>
      game.audio.contains(ShootoutAudioSetting.effects) &&
      !game.audio.contains(ShootoutAudioSetting.muted);

  Future<void> _restoreAudioPreferences() async {
    ShootoutAudioPreferenceState preferences;
    try {
      preferences = await widget.preferences.load();
    } catch (_) {
      preferences = const ShootoutAudioPreferenceState(
        music: true,
        effects: true,
        muted: false,
        volume: .35,
      );
    }
    if (!mounted) return;
    setState(() => _game = _game.copy(audio: preferences.settings));
    await widget.audio.setMasterVolume(preferences.volume);
    await _save();
    if (_game.audio.contains(ShootoutAudioSetting.music) &&
        !_game.audio.contains(ShootoutAudioSetting.muted) &&
        !_game.isComplete) {
      await widget.audio.startMusic();
    }
    if (widget.playStartCue && _effectsEnabled(_game)) {
      await widget.audio.playMatchStart();
    }
  }

  Future<void> _act(SnookerAction action) async {
    if (_saving || _game.isComplete || _game.isInTransition) return;
    final result = ShootoutEngine.commit(_game, action, now: _now);
    if (!result.accepted) {
      if (result.error != null) _message(result.error!);
      return;
    }
    setState(() => _game = result.game);
    await _save();
    if (_effectsEnabled(_game)) {
      if (action is PotBall) await widget.audio.playPot();
      if (action is DeclareFoul) await widget.audio.playFoul();
      if (_game.isComplete) await widget.audio.playMatchEnd();
    }
    if (_game.isComplete) await widget.audio.stopMusic();
  }

  void _message(String value) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> _foul({bool escapeAttempt = false}) async {
    final action = await showModalBottomSheet<DeclareFoul>(
      context: context,
      isScrollControlled: true,
      builder: (_) => SnookerFoulDecisionSheet(
        frame: _game.match.state.frame,
        initialKind: FoulKind.failedToHitBallOn,
        escapeAttempt: escapeAttempt,
      ),
    );
    if (action != null) await _act(action);
  }

  Future<void> _touchingBall() async {
    final ball = await showModalBottomSheet<SnookerBall>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Which ball is touching the cue ball?')),
            for (final ball in SnookerBall.values)
              ListTile(
                title: Text(ball.label),
                onTap: () => Navigator.pop(context, ball),
              ),
          ],
        ),
      ),
    );
    if (ball != null) await _act(DeclareTouchingBall(ball));
  }

  Future<void> _accidentalMovement() async {
    final isFoul = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Accidental movement'),
        content: const Text('Was a foul called by the referee?'),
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
    if (isFoul == true) {
      await _foul();
    } else if (isFoul == false) {
      await _act(const AccidentalMovement(isFoul: false));
    }
  }

  Future<void> _stalemate() async {
    final agreed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Stalemate and re-rack'),
        content: const Text(
          'Both players must agree that the frame is a stalemate.',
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
    if (agreed == true) await _act(const DeclareStalemate());
  }

  Future<void> _concedeFrame() async {
    final slot = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Concede frame'),
        content: const Text('Select the player conceding this frame.'),
        actions: [
          for (final player in _game.match.players)
            TextButton(
              onPressed: () => Navigator.pop(context, player.slot),
              child: Text('${player.displayName} concedes'),
            ),
        ],
      ),
    );
    if (slot != null) await _act(ConcedeFrame(slot: slot));
  }

  Future<void> _manualEnd() async {
    if (_saving || _game.isComplete) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Shootout?'),
        content: const Text('The current scores will be frozen.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Continue'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End match'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      setState(() => _game = ShootoutEngine.finishManually(_game, _now));
      await _save();
      if (_effectsEnabled(_game)) await widget.audio.playMatchEnd();
      await widget.audio.stopMusic();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = _game.match.state;
    final frame = state.frame;
    final overall = ShootoutEngine.remainingOverallSeconds(_game, _now);
    final shot = ShootoutEngine.remainingShotSeconds(_game, _now);
    final transitioning = _game.isInTransition && !_game.isComplete;
    final finished = _game.isComplete;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Shootout'),
        actions: [
          RulebookAppBarAction(
            mode: _game.durationMinutes == null
                ? RulebookMode.shootoutUnlimited
                : RulebookMode.shootoutTimed,
          ),
          IconButton(
            key: const Key('shootout-scoreboard'),
            tooltip: 'Scoreboard',
            icon: const Icon(Icons.tv_outlined),
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DedicatedScoreboardScreen(
                  viewModel: LocalModeScoreboardMappers.shootout(_game),
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Audio settings',
            icon: const Icon(Icons.volume_up_outlined),
            onPressed: _audioSettings,
          ),
          IconButton(
            tooltip: 'End match',
            icon: const Icon(Icons.stop_circle_outlined),
            onPressed: finished ? null : _manualEnd,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              children: [
                Expanded(
                  child: _clockCard(
                    'MATCH',
                    overall == null ? 'Unlimited' : _format(overall),
                  ),
                ),
                Expanded(
                  child: _clockCard(
                    'SHOT CLOCK',
                    transitioning || shot == null ? '—' : '$shot',
                    urgent: shot != null && shot <= 5,
                  ),
                ),
              ],
            ),
            if (transitioning)
              Card(
                color: PotiqColors.emeraldTint,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    children: [
                      Text(
                        'NEXT PLAYER · ${_game.match.player(frame.striker).displayName}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        '${max(0, (_game.transitionUntil!.difference(_now).inMilliseconds / 1000).ceil())}',
                        style: Theme.of(context).textTheme.headlineMedium,
                      ),
                      LinearProgressIndicator(
                        value:
                            (1 -
                                    (_game.transitionUntil!
                                            .difference(_now)
                                            .inMilliseconds /
                                        ShootoutEngine
                                            .transition
                                            .inMilliseconds))
                                .clamp(0.0, 1.0)
                                .toDouble(),
                      ),
                    ],
                  ),
                ),
              ),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Text(
                      'Frame ${state.frameNumber} of ${state.bestOf}',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    Text(
                      'Frames won  ${state.framesWon[0]} – ${state.framesWon[1]}',
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        _score(0, frame),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('VS'),
                        ),
                        _score(1, frame),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'At the table: ${_game.match.player(frame.striker).displayName}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'On: ${frame.respottedBlack
                          ? 'Black'
                          : frame.coloursPhase
                          ? colourSequence[frame.nextColourIndex].label
                          : frame.awaitingColour
                          ? 'Colour'
                          : 'Red'}  ·  ${frame.reds} reds remaining',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (!finished && !transitioning)
              SnookerTacticalControls(
                snookered: frame.snookerInPlay,
                locked: frame.pending != RefereeDecision.none,
                keyPrefix: 'shootout',
                onMarkSnookered: () => _act(const MarkSnookerLaid()),
                onSuccessfulEscape: () =>
                    _act(const RecordEscapeAttempt(successful: true)),
                onFailedEscape: () => _foul(escapeAttempt: true),
              ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final ball in SnookerBall.values)
                  BallButton(
                    ball: ball,
                    enabled:
                        !finished &&
                        !transitioning &&
                        frame.pending == RefereeDecision.none,
                    onPressed: () => _act(PotBall(ball)),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [
                OutlinedButton(
                  onPressed: finished || transitioning
                      ? null
                      : () => _act(const SafetyShot()),
                  child: const Text('Safety'),
                ),
                OutlinedButton(
                  onPressed: finished || transitioning
                      ? null
                      : () => _act(const MissedPot()),
                  child: const Text('Miss'),
                ),
                OutlinedButton(
                  onPressed: finished || transitioning ? null : _foul,
                  child: const Text('Foul'),
                ),
              ],
            ),
            if (frame.pending == RefereeDecision.missResolution)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    onPressed: () =>
                        _act(const ResolveMiss(MissChoice.opponentPlaysLie)),
                    child: const Text('Opponent plays lie'),
                  ),
                  TextButton(
                    onPressed: () =>
                        _act(const ResolveMiss(MissChoice.strikerPlaysAgain)),
                    child: const Text('Striker again'),
                  ),
                  TextButton(
                    onPressed: () => _act(
                      const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
                    ),
                    child: const Text('Replace & replay'),
                  ),
                ],
              ),
            if (frame.pending == RefereeDecision.freeBall)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  TextButton(
                    onPressed: () => _act(const DecideFreeBall(awarded: true)),
                    child: const Text('Free ball'),
                  ),
                  TextButton(
                    onPressed: () => _act(const DecideFreeBall(awarded: false)),
                    child: const Text('No free ball'),
                  ),
                ],
              ),
            if (frame.pending == RefereeDecision.nominateFreeBall)
              Wrap(
                children: [
                  for (final ball in SnookerBall.values.where(
                    (ball) => ball != SnookerBall.red,
                  ))
                    TextButton(
                      onPressed: () => _act(NominateFreeBall(ball)),
                      child: Text(ball.label),
                    ),
                ],
              ),
            if (frame.pending == RefereeDecision.respottedStriker)
              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  for (final player in _game.match.players)
                    TextButton(
                      onPressed: () =>
                          _act(ChooseRespottedStriker(player.slot)),
                      child: Text('${player.displayName} takes the black'),
                    ),
                ],
              ),
            Card(
              child: ExpansionTile(
                title: const Text('Special actions'),
                children: [
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed:
                            finished ||
                                transitioning ||
                                frame.pending != RefereeDecision.none
                            ? null
                            : _touchingBall,
                        child: const Text('Touching ball'),
                      ),
                      OutlinedButton(
                        onPressed:
                            finished ||
                                transitioning ||
                                frame.pending != RefereeDecision.none
                            ? null
                            : _accidentalMovement,
                        child: const Text('Accidental movement'),
                      ),
                      OutlinedButton(
                        onPressed:
                            finished ||
                                transitioning ||
                                frame.pending != RefereeDecision.none
                            ? null
                            : _stalemate,
                        child: const Text('Stalemate / re-rack'),
                      ),
                      OutlinedButton(
                        onPressed:
                            finished ||
                                transitioning ||
                                frame.pending != RefereeDecision.none
                            ? null
                            : _concedeFrame,
                        child: const Text('Concede frame'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: finished || transitioning ? null : _undo,
                  icon: const Icon(Icons.undo),
                  label: const Text('Undo'),
                ),
                TextButton.icon(
                  onPressed: finished ? null : _history,
                  icon: const Icon(Icons.receipt_long),
                  label: const Text('Events'),
                ),
              ],
            ),
            if (finished) _resultCard(),
          ],
        ),
      ),
    );
  }

  Widget _clockCard(String label, String value, {bool urgent = false}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              color: PotiqColors.textSecondary,
              fontSize: 11,
            ),
          ),
          AnimatedBuilder(
            animation: _pulse,
            builder: (context, child) => Transform.scale(
              scale: urgent ? 1 + _pulse.value * .09 : 1,
              child: child,
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                color: urgent ? PotiqColors.danger : PotiqColors.emerald,
              ),
            ),
          ),
        ],
      ),
    ),
  );
  Widget _score(int slot, FrameState frame) => Expanded(
    child: Column(
      children: [
        Text(
          _game.match.player(slot).displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        Text(
          '${frame.scores[slot]}',
          style: Theme.of(context).textTheme.headlineLarge
              ?.copyWith(fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
  String _format(int seconds) =>
      '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  Widget _resultCard() {
    final state = _game.match.state;
    final scores = state.frame.scores;
    final frameWinner = _game.completionReason == 'frames_complete'
        ? state.matchWinner
        : scores[0] == scores[1]
        ? null
        : scores[0] > scores[1]
        ? 0
        : 1;
    final winner = frameWinner == null
        ? 'Draw'
        : '${_game.match.player(frameWinner).displayName} wins';
    return Card(
      color: PotiqColors.emeraldTint,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Text(winner, style: Theme.of(context).textTheme.headlineSmall),
            Text(
              'Shootout · ${_game.durationMinutes == null ? 'Unlimited' : '${_game.durationMinutes} minutes'}',
            ),
            Text(
              '${_game.match.player(0).displayName} ${scores[0]}  –  ${scores[1]} ${_game.match.player(1).displayName}',
            ),
            Text('Frames won  ${state.framesWon[0]} – ${state.framesWon[1]}'),
            Text('Highest break  ${state.frame.frameHighestBreak}'),
            Text('Ended ${_game.completedAt?.toLocal()}'),
          ],
        ),
      ),
    );
  }

  Future<void> _undo() async {
    if (_saving) return;
    final step = ShootoutEngine.undo(_game, now: _now);
    if (!step.accepted) {
      _message(step.error ?? 'Undo unavailable.');
      return;
    }
    setState(() => _game = step.game);
    await _save();
  }

  Future<void> _history() async {
    final undoneEventIds = {
      for (final event in _game.match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final entries = <_ShootoutHistoryEntry>[
      for (final audit in _game.auditEvents)
        if (audit.type != 'frame_completed' ||
            !undoneEventIds.contains(audit.sourceEventId))
          _ShootoutHistoryEntry(
            at: audit.createdAt,
            title: switch (audit.type) {
              'timeout' => 'Shot clock timeout · no foul points',
              'frame_completed' => 'Frame completed',
              'match_completed' => 'Match completed',
              'overall_expired' => 'Overall match time expired',
              'manual_end' => 'Match ended manually',
              _ => 'Shootout event',
            },
            subtitle: audit.sourceEventId == null
                ? audit.createdAt.toLocal().toString()
                : '${_playerForEvent(audit.sourceEventId)} · ${audit.createdAt.toLocal()}',
            icon: audit.type == 'timeout' || audit.type == 'overall_expired'
                ? Icons.timer_off
                : Icons.flag_outlined,
          ),
      for (final event in _game.match.events)
        if (!_game.timeoutEventIds.contains(event.id))
          _ShootoutHistoryEntry(
            at: event.createdAt,
            title: event.isUndo
                ? 'Undo · ${describeAction(event.action)}'
                : describeAction(event.action),
            subtitle:
                '${event.playerSlot == null ? '' : _game.match.player(event.playerSlot!).displayName} · ${event.createdAt.toLocal()}',
            icon: Icons.sports,
          ),
    ]..sort((a, b) => b.at.compareTo(a.at));
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final event in entries)
              ListTile(
                leading: Icon(event.icon),
                title: Text(event.title),
                subtitle: Text(event.subtitle),
              ),
          ],
        ),
      ),
    );
  }

  String _playerForEvent(String? id) {
    if (id == null) return 'Shootout';
    for (final event in _game.match.events) {
      if (event.id == id && event.playerSlot != null) {
        return _game.match.player(event.playerSlot!).displayName;
      }
    }
    return 'Shootout';
  }

  Future<void> _audioSettings() async {
    var volume = .35;
    try {
      volume = (await widget.preferences.load()).volume;
    } catch (_) {}
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Text('Shootout audio'),
              ),
              for (final setting in ShootoutAudioSetting.values)
                SwitchListTile(
                  title: Text(switch (setting) {
                    ShootoutAudioSetting.music => 'Background music',
                    ShootoutAudioSetting.effects => 'Sound effects',
                    ShootoutAudioSetting.muted => 'Mute all audio',
                  }),
                  value: _game.audio.contains(setting),
                  onChanged: (value) {
                    final next = {..._game.audio};
                    value ? next.add(setting) : next.remove(setting);
                    setState(() => _game = _game.copy(audio: next));
                    setModal(() {});
                    _save();
                    widget.preferences.save(
                      ShootoutAudioPreferenceState(
                        music: next.contains(ShootoutAudioSetting.music),
                        effects: next.contains(ShootoutAudioSetting.effects),
                        muted: next.contains(ShootoutAudioSetting.muted),
                        volume: volume,
                      ),
                    );
                    widget.audio.setMasterVolume(volume);
                    if (_game.audio.contains(ShootoutAudioSetting.muted) ||
                        !_game.audio.contains(ShootoutAudioSetting.music)) {
                      widget.audio.stopMusic();
                    } else if (!_game.isComplete) {
                      widget.audio.startMusic();
                    }
                    if (!_effectsEnabled(_game)) {
                      widget.audio.stopEffects();
                    }
                  },
                ),
              ListTile(
                title: const Text('Master volume'),
                subtitle: Slider(
                  key: const Key('shootout-master-volume'),
                  value: volume,
                  min: 0,
                  max: 1,
                  onChanged: (value) {
                    volume = value;
                    setModal(() {});
                    widget.audio.setMasterVolume(value);
                    widget.preferences.save(
                      ShootoutAudioPreferenceState(
                        music: _game.audio.contains(ShootoutAudioSetting.music),
                        effects: _game.audio.contains(
                          ShootoutAudioSetting.effects,
                        ),
                        muted: _game.audio.contains(ShootoutAudioSetting.muted),
                        volume: value,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShootoutHistoryEntry {
  const _ShootoutHistoryEntry({
    required this.at,
    required this.title,
    required this.subtitle,
    required this.icon,
  });
  final DateTime at;
  final String title;
  final String subtitle;
  final IconData icon;
}

class ShootoutHistoryScreen extends StatefulWidget {
  const ShootoutHistoryScreen({
    super.key,
    required this.store,
    required this.createdBy,
  });
  final ShootoutRepository store;
  final String createdBy;
  @override
  State<ShootoutHistoryScreen> createState() => _ShootoutHistoryScreenState();
}

class _ShootoutHistoryScreenState extends State<ShootoutHistoryScreen> {
  late Future<List<ShootoutGame>> _games = _loadGames();

  Future<List<ShootoutGame>> _loadGames() async =>
      (await widget.store.loadAll())
          .where((game) => game.match.createdBy == widget.createdBy)
          .toList();
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Shootout history')),
    body: FutureBuilder<List<ShootoutGame>>(
      future: _games,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final games = snapshot.data!;
        if (games.isEmpty) {
          return const Center(child: Text('No Shootout matches yet.'));
        }
        return ListView(
          children: [
            for (final game in games)
              Card(
                child: ListTile(
                  title: Text(
                    '${game.match.player(0).displayName} ${game.match.state.frame.scores[0]} – ${game.match.state.frame.scores[1]} ${game.match.player(1).displayName}',
                  ),
                  subtitle: Text(
                    '${game.isComplete ? 'Completed' : 'In progress'} · ${game.durationMinutes == null ? 'Unlimited' : '${game.durationMinutes} min'} · ${game.match.startedAt.toLocal()}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => ShootoutLiveScreen(
                          game: game,
                          store: widget.store,
                          playStartCue: false,
                        ),
                      ),
                    );
                    if (mounted) {
                      setState(() => _games = _loadGames());
                    }
                  },
                ),
              ),
          ],
        );
      },
    ),
  );
}
