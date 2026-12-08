import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../../authentication/auth_repository.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/data/match_repository.dart';
import '../../snooker/presentation/ball_style.dart';
import '../../live_match/presentation/dedicated_scoreboard_screen.dart';
import '../../live_match/presentation/local_mode_scoreboard_mappers.dart';
import '../data/century_store.dart';
import '../domain/century_game.dart';
import 'century_ball_style.dart';

class CenturyModeScreen extends StatelessWidget {
  const CenturyModeScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });

  final PlayerAccount account;
  final MatchRepository profiles;
  final CenturyRepository store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Century'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.century)],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Multi-player snooker. Pot colours for their Century values and be the first to reach your target.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            key: const Key('century-new-match'),
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start Century match'),
            onPressed: () => _start(context),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.history),
            label: const Text('Century history and statistics'),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    CenturyHistoryScreen(store: store, createdBy: account.id),
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Century matches are saved on this device and keep a separate history from other snooker modes.',
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Future<void> _start(BuildContext context) async {
    final match = await Navigator.of(context).push<CenturyMatchState>(
      MaterialPageRoute(
        builder: (_) => CenturySetupScreen(
          account: account,
          profiles: profiles,
          store: store,
        ),
      ),
    );
    if (match == null || !context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CenturyLiveScreen(
          match: match,
          store: store,
          runEventTimerTicker: true,
        ),
      ),
    );
  }
}

class CenturySetupScreen extends StatefulWidget {
  const CenturySetupScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });

  final PlayerAccount account;
  final MatchRepository profiles;
  final CenturyRepository store;

  static const startKey = Key('century-start-match');

  @override
  State<CenturySetupScreen> createState() => _CenturySetupScreenState();
}

class _CenturySetupScreenState extends State<CenturySetupScreen> {
  late final List<_CenturyPlayerDraft> _players;
  final _customCommonTarget = TextEditingController(text: '500');
  CenturyTargetMode _targetMode = CenturyTargetMode.common;
  int _commonTarget = 100;
  bool _customTarget = false;
  bool _redInPlay = true;
  bool _playing = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final name = widget.account.displayName.isEmpty
        ? widget.account.username
        : widget.account.displayName;
    _players = [
      _CenturyPlayerDraft(name: name, userId: widget.account.id),
      _CenturyPlayerDraft(),
    ];
  }

  @override
  void dispose() {
    _customCommonTarget.dispose();
    for (final player in _players) {
      player.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('New Century match'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.century)],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I am playing'),
            subtitle: Text(
              _playing
                  ? 'You are included as a player.'
                  : 'You are scoring only.',
            ),
            value: _playing,
            onChanged: _busy || (!_playing && _players.length >= 10)
                ? null
                : _setPlaying,
          ),
          Text(
            'Players (${_players.length}/10)',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          for (var index = 0; index < _players.length; index++)
            _playerEditor(index),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _busy || _players.length == 10
                  ? null
                  : () => setState(() => _players.add(_CenturyPlayerDraft())),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Add player'),
            ),
          ),
          const SizedBox(height: 12),
          Text('Targets', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          SegmentedButton<CenturyTargetMode>(
            segments: const [
              ButtonSegment(
                value: CenturyTargetMode.common,
                label: Text('Common'),
              ),
              ButtonSegment(
                value: CenturyTargetMode.individual,
                label: Text('Individual'),
              ),
            ],
            selected: {_targetMode},
            onSelectionChanged: _busy
                ? null
                : (value) => setState(() => _targetMode = value.first),
          ),
          if (_targetMode == CenturyTargetMode.common) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final target in const [100, 200, 300])
                  ChoiceChip(
                    label: Text('$target'),
                    selected: !_customTarget && _commonTarget == target,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                            _customTarget = false;
                            _commonTarget = target;
                          }),
                  ),
                ChoiceChip(
                  label: const Text('Custom'),
                  selected: _customTarget,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() => _customTarget = true),
                ),
              ],
            ),
            if (_customTarget)
              TextField(
                controller: _customCommonTarget,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Custom target'),
              ),
          ] else ...[
            const SizedBox(height: 8),
            for (var index = 0; index < _players.length; index++)
              TextField(
                key: Key('century-target-$index'),
                controller: _players[index].target,
                enabled: !_busy,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText:
                      '${_players[index].name.text.trim().isEmpty ? 'Player ${index + 1}' : _players[index].name.text.trim()} target',
                ),
              ),
          ],
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include one red'),
            subtitle: Text(
              _redInPlay
                  ? 'Red +10 and red miss −10 are enabled.'
                  : 'No red scoring actions are shown.',
            ),
            value: _redInPlay,
            onChanged: _busy
                ? null
                : (value) => setState(() => _redInPlay = value),
          ),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: Text(
                'Turn order is randomized when the match starts. A potted yellow asks whether to respot the colours; other potted colours return to their original spots.',
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          const SizedBox(height: 14),
          FilledButton(
            key: CenturySetupScreen.startKey,
            onPressed: _busy ? null : _start,
            child: Text(_busy ? 'Saving…' : 'Start match'),
          ),
        ],
      ),
    ),
  );

  Widget _playerEditor(int index) {
    final draft = _players[index];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('century-player-$index'),
                    controller: draft.name,
                    enabled: !_busy,
                    decoration: InputDecoration(
                      labelText: 'Player ${index + 1}',
                      suffixIcon: draft.userId == null
                          ? null
                          : const Icon(
                              Icons.verified_outlined,
                              color: PotiqColors.emerald,
                            ),
                    ),
                    onChanged: (_) => setState(() => draft.userId = null),
                  ),
                ),
                if (index > 0 || !_playing)
                  IconButton(
                    tooltip: 'Remove player',
                    onPressed: _busy
                        ? null
                        : () => setState(() {
                            _players.removeAt(index).dispose();
                          }),
                    icon: const Icon(Icons.close),
                  ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _findPlayer(index),
                icon: const Icon(Icons.search),
                label: const Text('Find registered player'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _findPlayer(int index) async {
    final picked = await showDialog<PlayerProfile>(
      context: context,
      builder: (_) => _CenturyPlayerSearch(repository: widget.profiles),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _players[index]
        ..name.text = picked.displayName
        ..userId = picked.id;
    });
  }

  void _setPlaying(bool value) {
    setState(() {
      if (value) {
        final name = widget.account.displayName.isEmpty
            ? widget.account.username
            : widget.account.displayName;
        _players.insert(
          0,
          _CenturyPlayerDraft(name: name, userId: widget.account.id),
        );
      } else {
        _players.removeAt(0).dispose();
      }
      _playing = value;
    });
  }

  Future<void> _start() async {
    final names = _players.map((player) => player.name.text.trim()).toList();
    if (_players.length < 2 ||
        _players.length > 10 ||
        names.any((name) => name.isEmpty)) {
      setState(
        () => _error = 'Add between two and ten players, with a name for each.',
      );
      return;
    }
    final ids = <String>[];
    for (var index = 0; index < _players.length; index++) {
      ids.add(_players[index].userId ?? 'guest-$index-${newEntityId()}');
    }
    if (ids.toSet().length != ids.length) {
      setState(() => _error = 'A registered player can only take one place.');
      return;
    }
    final common = _targetMode == CenturyTargetMode.common
        ? (_customTarget
              ? int.tryParse(_customCommonTarget.text.trim())
              : _commonTarget)
        : null;
    if (_targetMode == CenturyTargetMode.common &&
        (common == null || common <= 0)) {
      setState(() => _error = 'Enter a positive target.');
      return;
    }
    final targets = <int>[];
    for (final player in _players) {
      final target = _targetMode == CenturyTargetMode.common
          ? common
          : int.tryParse(player.target.text.trim());
      if (target == null || target <= 0) {
        setState(() => _error = 'Set a positive target for every player.');
        return;
      }
      targets.add(target);
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = newEntityId();
      final match = CenturyMatchState.start(
        id: id,
        createdBy: widget.account.id,
        players: [
          for (var index = 0; index < _players.length; index++)
            (id: ids[index], name: names[index], target: targets[index]),
        ],
        targetMode: _targetMode,
        commonTarget: common,
        redInPlay: _redInPlay,
        random: Random.secure(),
      );
      await widget.store.save(match);
      if (mounted) Navigator.of(context).pop(match);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Century match could not be saved on this device.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _CenturyPlayerDraft {
  _CenturyPlayerDraft({String name = '', this.userId})
    : name = TextEditingController(text: name),
      target = TextEditingController(text: '100');

  final TextEditingController name;
  final TextEditingController target;
  String? userId;

  void dispose() {
    name.dispose();
    target.dispose();
  }
}

class _CenturyPlayerSearch extends StatefulWidget {
  const _CenturyPlayerSearch({required this.repository});
  final MatchRepository repository;

  @override
  State<_CenturyPlayerSearch> createState() => _CenturyPlayerSearchState();
}

class _CenturyPlayerSearchState extends State<_CenturyPlayerSearch> {
  final _query = TextEditingController();
  List<PlayerProfile> _results = const [];
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Find registered player'),
    content: SizedBox(
      width: 340,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _query,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Name or username',
              suffixIcon: IconButton(
                onPressed: _busy ? null : _search,
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => _search(),
          ),
          if (_error != null) Text(_error!),
          if (_busy) const LinearProgressIndicator(),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final player in _results)
                  ListTile(
                    title: Text(player.displayName),
                    subtitle: Text(player.username),
                    onTap: () => Navigator.of(context).pop(player),
                  ),
              ],
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Close'),
      ),
    ],
  );

  Future<void> _search() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final results = await widget.repository.searchPlayers(_query.text.trim());
      if (mounted) {
        setState(() {
          _results = results;
          _error = results.isEmpty ? 'No registered players found.' : null;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Player search is unavailable.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class CenturyLiveScreen extends StatefulWidget {
  const CenturyLiveScreen({
    super.key,
    required this.match,
    required this.store,
    this.runEventTimerTicker = false,
    this.clock,
  });
  final CenturyMatchState match;
  final CenturyRepository store;
  final bool runEventTimerTicker;
  final DateTime Function()? clock;

  @override
  State<CenturyLiveScreen> createState() => _CenturyLiveScreenState();
}

class _CenturyLiveScreenState extends State<CenturyLiveScreen>
    with WidgetsBindingObserver {
  late CenturyMatchState _match;
  bool _busy = false;
  bool _yellowPromptShown = false;
  String? _error;
  Timer? _eventTimerTicker;
  int _eventTimerBaseSeconds = 0;
  int _eventTimerElapsedSeconds = 0;

  DateTime _now() => (widget.clock?.call() ?? DateTime.now()).toUtc();

  @override
  void initState() {
    super.initState();
    _match = widget.match;
    WidgetsBinding.instance.addObserver(this);
    _resetEventTimer();
    if (widget.runEventTimerTicker) {
      _eventTimerTicker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || _match.matchEnded) return;
        setState(() => _eventTimerElapsedSeconds++);
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      setState(_resetEventTimer);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _eventTimerTicker?.cancel();
    super.dispose();
  }

  DateTime _eventTimerAnchor(CenturyMatchState match) {
    for (final event in match.effectiveEvents.reversed) {
      if (switch (event.type) {
        'pot' ||
        'yellow_pot' ||
        'target_reached_match_end' ||
        'miss' ||
        'red_miss' ||
        'foul' => true,
        _ => false,
      }) {
        return event.createdAt;
      }
    }
    return match.createdAt;
  }

  void _resetEventTimer() {
    _eventTimerBaseSeconds = max(
      0,
      _now().difference(_eventTimerAnchor(_match)).inSeconds,
    );
    _eventTimerElapsedSeconds = 0;
  }

  String get _eventEntryElapsedText {
    final seconds = _eventTimerBaseSeconds + _eventTimerElapsedSeconds;
    return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _showPendingYellowDecision();
  }

  @override
  Widget build(BuildContext context) {
    final current = _match.currentPlayer;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Century'),
        actions: [
          const RulebookAppBarAction(mode: RulebookMode.century),
          IconButton(
            key: const Key('century-scoreboard'),
            tooltip: 'Scoreboard',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DedicatedScoreboardScreen(
                  viewModel: LocalModeScoreboardMappers.century(_match),
                ),
              ),
            ),
            icon: const Icon(Icons.tv_outlined),
          ),
          IconButton(
            tooltip: 'Match event history',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => CenturyMatchDetailScreen(match: _match),
              ),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            _matchHeader(),
            if (_match.matchEnded) ...[
              const SizedBox(height: 12),
              _resultBanner(),
              if (_hasUndo)
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('century-undo-after-match-end'),
                    onPressed: _busy ? null : () => _apply(const CenturyUndo()),
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo last action'),
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Text('Players', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            for (var index = 0; index < _match.turnOrder.length; index++)
              _playerRow(_match.playerById(_match.turnOrder[index])!, index),
            if (current != null && !_match.matchEnded) ...[
              const SizedBox(height: 14),
              Card(
                color: PotiqColors.surfaceRaised,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'At the table: ${current.name}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Score ${current.score} · Target ${current.target} · ${current.pointsRemaining} to target',
                      ),
                      Text(
                        'Current visit: ${_match.currentVisitPoints} points',
                      ),
                      Text(
                        _match.redInPlay
                            ? 'One red: ${_match.redOnTable ? 'in play' : 'potted'}'
                            : 'No red in this match',
                      ),
                      const SizedBox(height: 5),
                      Row(
                        key: const Key('century-event-entry-time'),
                        children: [
                          const Icon(Icons.timer_outlined, size: 17),
                          const SizedBox(width: 6),
                          Text('Event-entry elapsed · $_eventEntryElapsedText'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'Pot a ball',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) => GridView.count(
                  crossAxisCount: constraints.maxWidth < 360 ? 2 : 3,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                  childAspectRatio: constraints.maxWidth < 360 ? 1.22 : .94,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    for (final ball in CenturyBall.values.where(
                      (ball) => ball != CenturyBall.red || _match.redInPlay,
                    ))
                      _ballButton(ball),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('century-miss'),
                    onPressed: _busy ? null : _confirmMiss,
                    icon: const Icon(Icons.skip_next),
                    label: const Text('Miss · end visit'),
                  ),
                  if (_match.redInPlay && _match.redOnTable)
                    OutlinedButton.icon(
                      key: const Key('century-red-miss'),
                      onPressed: _busy ? null : _redMiss,
                      icon: const Icon(Icons.remove_circle_outline),
                      label: const Text('Miss red · −10'),
                    ),
                  OutlinedButton.icon(
                    key: const Key('century-foul'),
                    onPressed: _busy ? null : _foul,
                    icon: const Icon(Icons.gavel),
                    label: const Text('Foul'),
                  ),
                  OutlinedButton.icon(
                    key: const Key('century-undo'),
                    onPressed: _busy || !_hasUndo
                        ? null
                        : () => _apply(const CenturyUndo()),
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo'),
                  ),
                  if (!_match.matchEnded)
                    TextButton.icon(
                      key: const Key('century-end-match'),
                      onPressed: _busy ? null : _confirmEnd,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('End match'),
                    ),
                ],
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(color: PotiqColors.danger),
                ),
              ],
              if (_busy) const LinearProgressIndicator(),
            ],
            const SizedBox(height: 18),
            Text(
              'Recent events',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 6),
            if (_match.events.isEmpty)
              const Card(child: ListTile(title: Text('No scoring events yet.')))
            else
              for (final event in _match.events.reversed.take(12))
                _eventRow(event),
            if (_match.matchEnded) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                icon: const Icon(Icons.receipt_long_outlined),
                label: const Text('View results and full history'),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => CenturyMatchDetailScreen(match: _match),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  bool get _hasUndo => _match.events.any(
    (event) =>
        !event.isUndo &&
        !_match.events.any((undo) => undo.undoesEventId == event.id),
  );

  Widget _matchHeader() => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _match.matchEnded ? 'Match complete' : 'Match in progress',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            '${_match.players.length} players · ${_match.redInPlay ? 'One red' : 'No red'} · ${_match.targetMode == CenturyTargetMode.common ? 'Common target ${_match.commonTarget}' : 'Individual targets'}',
          ),
          Text(
            'Fixed turn order: ${_match.turnOrder.map((id) => _match.playerById(id)!.name).join(' → ')}',
          ),
        ],
      ),
    ),
  );

  Widget _playerRow(CenturyPlayerState player, int position) {
    final active = !_match.matchEnded && _match.currentPlayer?.id == player.id;
    final color = player.completed
        ? PotiqColors.textDisabled
        : PotiqColors.emerald;
    return Card(
      color: active ? PotiqColors.emeraldTint : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              child: Text('${position + 1}.', style: TextStyle(color: color)),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    player.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                  Text(
                    player.completed
                        ? 'Completed'
                        : active
                        ? 'At the table'
                        : 'Waiting',
                    style: TextStyle(color: color, fontSize: 12),
                  ),
                  const SizedBox(height: 4),
                  LinearProgressIndicator(
                    value: (player.score / player.target)
                        .clamp(0.0, 1.0)
                        .toDouble(),
                    color: player.completed
                        ? PotiqColors.textDisabled
                        : PotiqColors.emerald,
                    backgroundColor: PotiqColors.borderSubtle,
                    minHeight: 3,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '${player.score} / ${player.target}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                Text(
                  player.completed
                      ? 'Target reached'
                      : '${player.pointsRemaining} to target',
                  style: const TextStyle(
                    fontSize: 11,
                    color: PotiqColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _ballButton(CenturyBall ball) {
    final available = ball == CenturyBall.red
        ? _match.redOnTable
        : _match.coloursOnTable.contains(ball);
    return KeyedSubtree(
      key: Key('century-ball-${ball.name}'),
      child: SnookerBallScoringControl(
        name: ball.label,
        points: ball.points,
        color: centuryBallColor(ball),
        enabled: available && !_busy && !_match.pendingYellowDecision,
        onPressed: available && !_busy && !_match.pendingYellowDecision
            ? () => _apply(CenturyPot(ball))
            : null,
        ballDiameter: 42,
      ),
    );
  }

  Widget _eventRow(CenturyEvent event) {
    final actor = event.actorId == null
        ? null
        : _match.playerById(event.actorId!);
    final ballName = event.details['ball'] as String?;
    final ball = ballName == null ? null : CenturyBall.values.byName(ballName);
    final text = switch (event.type) {
      'pot' || 'yellow_pot' || 'target_reached_match_end' =>
        '${actor?.name ?? 'Player'} potted ${ball?.label ?? 'a ball'} +${event.details['points'] ?? 0}${event.details['targetReached'] == true ? ' · target reached' : ''}',
      'miss' =>
        '${actor?.name ?? 'Player'} missed · next ${_nextPlayerName(_match, event)} · no deduction',
      'red_miss' =>
        '${actor?.name ?? 'Player'} missed red · −10 · next ${_nextPlayerName(_match, event)}',
      'foul' =>
        '${actor?.name ?? 'Player'} foul · −${event.details['penalty']} · next ${_nextPlayerName(_match, event)}',
      'yellow_respot_decision' =>
        '${actor?.name ?? 'Player'} ${event.details['respotColours'] == true ? 'respotted all colours' : 'left yellow off its spot'}',
      'undo' => 'Undo · ${event.details['undidType']}',
      'match_ended' => 'Match ended manually',
      _ => event.type,
    };
    final wasUndone = _match.events.any(
      (entry) => entry.undoesEventId == event.id,
    );
    return Card(
      child: ListTile(
        dense: true,
        leading: Icon(
          event.type == 'foul' || event.type == 'red_miss'
              ? Icons.warning_amber
              : Icons.circle,
          size: 18,
          color: event.type == 'foul'
              ? PotiqColors.danger
              : PotiqColors.emerald,
        ),
        title: Text(wasUndone ? 'Undone · $text' : text),
        subtitle: Text(
          '${event.createdAt.toLocal().toString().substring(0, 16)} · event ${event.index + 1}${event.shotDurationMs == null ? '' : ' · Event-entry elapsed ${_formatEventEntryDuration(event.shotDurationMs!)}'}',
        ),
      ),
    );
  }

  Widget _resultBanner() {
    final loser = _match.loserId == null
        ? null
        : _match.playerById(_match.loserId!);
    return Card(
      color: PotiqColors.surfaceRaised,
      child: ListTile(
        leading: const Icon(Icons.flag_outlined, color: PotiqColors.emerald),
        title: Text(
          loser == null
              ? 'Ended by scorer'
              : '${loser.name} is the last player remaining',
        ),
        subtitle: Text(
          loser == null
              ? 'Final scores are recorded below.'
              : 'Last remaining player is the Century loser.',
        ),
      ),
    );
  }

  Future<void> _apply(CenturyAction action) async {
    if (_busy) return;
    final now = _now();
    final shotDurationMs = isCenturyTimedAction(action)
        ? max(0, now.difference(_eventTimerAnchor(_match)).inMilliseconds)
        : null;
    final result = CenturyEngine.apply(
      _match,
      action,
      eventId: newEntityId(),
      now: now,
      shotDurationMs: shotDurationMs,
    );
    if (result is CenturyRejected) {
      setState(() => _error = result.reason);
      return;
    }
    final next = (result as CenturyAccepted).state;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.save(next);
      if (mounted) {
        setState(() {
          _match = next;
          _resetEventTimer();
        });
        _showPendingYellowDecision();
        if (next.matchEnded && !next.pendingYellowDecision) {
          Navigator.of(context).pushReplacement<void, void>(
            MaterialPageRoute<void>(
              builder: (_) =>
                  CenturyMatchDetailScreen(match: next, store: widget.store),
            ),
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The action could not be saved locally. The previous match state is still active.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showPendingYellowDecision() async {
    if (!_match.pendingYellowDecision || _yellowPromptShown || !mounted) return;
    _yellowPromptShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || !_match.pendingYellowDecision) {
        _yellowPromptShown = false;
        return;
      }
      final respot = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: const Text('Yellow potted'),
          content: const Text(
            'Respot all six colours to their original spots, or leave yellow off its spot? Other potted colours return to their spots automatically.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text("Don't Respot"),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Respot Colours'),
            ),
          ],
        ),
      );
      _yellowPromptShown = false;
      if (respot != null && mounted) {
        await _apply(CenturyYellowDecision(respotColours: respot));
      }
    });
  }

  Future<void> _redMiss() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Missed red?'),
        content: const Text(
          'This records a 10 point deduction and passes the turn.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Record −10'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) await _apply(const CenturyRedMiss());
  }

  Future<void> _confirmMiss() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End this visit?'),
        content: const Text(
          'The turn passes to the next active player. No points are deducted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Record miss'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _apply(const CenturyMiss());
  }

  Future<void> _foul() async {
    final ball = await showDialog<CenturyBall?>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record foul'),
        content: const Text(
          'Choose the involved ball if known. The penalty is the higher of 4 points or that ball’s value.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(null),
            child: const Text('Other / minimum 4'),
          ),
          for (final item in CenturyBall.values.where(
            (item) => item != CenturyBall.red || _match.redInPlay,
          ))
            TextButton(
              onPressed: () => Navigator.of(context).pop(item),
              child: Text('${item.label} · −${max(4, item.points)}'),
            ),
        ],
      ),
    );
    if (mounted) await _apply(CenturyFoul(ballInvolved: ball));
  }

  Future<void> _confirmEnd() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End Century match?'),
        content: const Text(
          'This stops scoring and saves the current results and event history.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep playing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('End match'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) await _apply(const CenturyEndMatch());
  }
}

String _formatEventEntryDuration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class CenturyHistoryScreen extends StatelessWidget {
  const CenturyHistoryScreen({super.key, required this.store, this.createdBy});
  final CenturyRepository store;
  final String? createdBy;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Century history')),
    body: PotiqPageBackground(
      child: FutureBuilder<List<CenturyMatchState>>(
        future: store.loadAll(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Century history could not be loaded. ${snapshot.error}',
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final matches = snapshot.data!
              .where(
                (match) => createdBy == null || match.createdBy == createdBy,
              )
              .toList();
          if (matches.isEmpty) {
            return const Center(child: Text('No Century matches saved yet.'));
          }
          final totalPots = matches.fold<int>(
            0,
            (sum, match) =>
                sum +
                match.effectiveEvents
                    .where(
                      (event) =>
                          event.type == 'pot' ||
                          event.type == 'yellow_pot' ||
                          event.type == 'target_reached_match_end',
                    )
                    .length,
          );
          final fouls = matches.fold<int>(
            0,
            (sum, match) =>
                sum +
                match.effectiveEvents
                    .where((event) => event.type == 'foul')
                    .length,
          );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: ListTile(
                  title: Text('${matches.length} Century matches'),
                  subtitle: Text('$totalPots pots · $fouls fouls'),
                ),
              ),
              for (final match in matches)
                Card(
                  child: ListTile(
                    key: Key('century-history-${match.id}'),
                    leading: Icon(
                      match.matchEnded
                          ? Icons.check_circle_outline
                          : Icons.sports_score,
                      color: PotiqColors.emerald,
                    ),
                    title: Text(
                      '${match.players.length} players · ${match.createdAt.toLocal().toString().substring(0, 10)}',
                    ),
                    subtitle: Text(
                      match.players
                          .map(
                            (player) =>
                                '${player.name} ${player.score}/${player.target}',
                          )
                          .join(' · '),
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => CenturyMatchDetailScreen(
                          match: match,
                          store: store,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class CenturyMatchDetailScreen extends StatelessWidget {
  const CenturyMatchDetailScreen({super.key, required this.match, this.store});
  final CenturyMatchState match;
  final CenturyRepository? store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Century results')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    match.matchEnded ? 'Completed match' : 'Match in progress',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    '${match.targetMode == CenturyTargetMode.common ? 'Common target ${match.commonTarget}' : 'Individual targets'} · ${match.redInPlay ? 'With one red' : 'Without red'}',
                  ),
                  Text(
                    'Turn order: ${match.turnOrder.map((id) => match.playerById(id)!.name).join(' → ')}',
                  ),
                  if (match.loserId != null)
                    Text(
                      'Century loser: ${match.playerById(match.loserId!)?.name}',
                    ),
                ],
              ),
            ),
          ),
          for (final player in match.players)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      player.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      'Score ${player.score} · Target ${player.target} · ${player.completed ? 'Target reached' : 'Did not reach target'}',
                    ),
                    Text('Fouls: ${_playerFouls(match, player.id)}'),
                    Text('Pots: ${_ballPotSummary(match, player.id)}'),
                    if (match.redInPlay)
                      Text(
                        'Red: ${_playerBallPots(match, player.id, CenturyBall.red)} pots · ${_playerRedMisses(match, player.id)} misses',
                      ),
                  ],
                ),
              ),
            ),
          if (!match.matchEnded && store != null)
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: const Text('Continue match'),
              onPressed: () => Navigator.of(context).pushReplacement(
                MaterialPageRoute<void>(
                  builder: (_) => CenturyLiveScreen(
                    match: match,
                    store: store!,
                    runEventTimerTicker: true,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            'Full event history',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final event in match.events)
            ListTile(
              dense: true,
              leading: Text('${event.index + 1}.'),
              title: Text(
                match.events.any((entry) => entry.undoesEventId == event.id)
                    ? 'Undone · ${_detailEvent(match, event)}'
                    : _detailEvent(match, event),
              ),
              subtitle: Text(
                '${event.createdAt.toLocal().toString().substring(0, 16)} · ${event.id}${event.shotDurationMs == null ? '' : ' · Event-entry elapsed ${_formatEventEntryDuration(event.shotDurationMs!)}'}',
              ),
            ),
        ],
      ),
    ),
  );
}

int _playerFouls(CenturyMatchState match, String playerId) => match
    .effectiveEvents
    .where((event) => event.actorId == playerId && event.type == 'foul')
    .length;

int _playerBallPots(
  CenturyMatchState match,
  String playerId,
  CenturyBall ball,
) => match.effectiveEvents
    .where(
      (event) =>
          event.actorId == playerId && event.details['ball'] == ball.name,
    )
    .length;

int _playerRedMisses(CenturyMatchState match, String playerId) => match
    .effectiveEvents
    .where((event) => event.actorId == playerId && event.type == 'red_miss')
    .length;

String _ballPotSummary(CenturyMatchState match, String playerId) => CenturyBall
    .values
    .where((ball) => ball.isColour)
    .map((ball) => '${ball.label} ${_playerBallPots(match, playerId, ball)}')
    .join(' · ');

String _nextPlayerName(CenturyMatchState match, CenturyEvent event) {
  final id = event.details['nextPlayerId'] as String?;
  return id == null
      ? 'no active player'
      : match.playerById(id)?.name ?? 'player';
}

String _detailEvent(CenturyMatchState match, CenturyEvent event) {
  final name = event.actorId == null
      ? 'Scorer'
      : match.playerById(event.actorId!)?.name ?? 'Player';
  return switch (event.type) {
    'pot' || 'yellow_pot' || 'target_reached_match_end' =>
      '$name potted ${CenturyBall.values.byName(event.details['ball'] as String).label} +${event.details['points']}${event.details['targetReached'] == true ? ' · target reached' : ''}',
    'miss' =>
      '$name missed · next ${_nextPlayerName(match, event)} · no deduction',
    'red_miss' =>
      '$name missed red · −10 · next ${_nextPlayerName(match, event)}',
    'foul' =>
      '$name foul · −${event.details['penalty']} · next ${_nextPlayerName(match, event)}',
    'yellow_respot_decision' =>
      '$name ${event.details['respotColours'] == true ? 'respotted colours' : 'left yellow off its spot'}',
    'undo' => 'Undo · ${event.details['undidType']}',
    'match_ended' => 'Match ended manually',
    _ => event.type,
  };
}
