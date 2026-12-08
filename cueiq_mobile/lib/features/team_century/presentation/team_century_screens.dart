import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../../authentication/auth_repository.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../../century/domain/century_game.dart';
import '../../century/presentation/century_ball_style.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/data/match_repository.dart';
import '../../snooker/presentation/ball_style.dart';
import '../../live_match/presentation/dedicated_scoreboard_screen.dart';
import '../../live_match/presentation/local_mode_scoreboard_mappers.dart';
import '../data/team_century_store.dart';
import '../domain/team_century_game.dart';

class TeamCenturyModeScreen extends StatelessWidget {
  const TeamCenturyModeScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });
  final PlayerAccount account;
  final MatchRepository profiles;
  final TeamCenturyRepository store;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Team Century'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.teamCentury)],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Two equal teams play one shared Century target with a fixed alternating turn order.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const Key('team-century-start'),
            onPressed: () async {
              final match = await Navigator.of(context).push<TeamCenturyMatch>(
                MaterialPageRoute(
                  builder: (_) => TeamCenturySetupScreen(
                    account: account,
                    profiles: profiles,
                    store: store,
                  ),
                ),
              );
              if (match != null && context.mounted) {
                await Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => TeamCenturyLiveScreen(
                      match: match,
                      store: store,
                      runEventTimerTicker: true,
                    ),
                  ),
                );
              }
            },
            icon: const Icon(Icons.play_arrow),
            label: const Text('Start Team Century'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => TeamCenturyHistoryScreen(
                  store: store,
                  createdBy: account.id,
                ),
              ),
            ),
            icon: const Icon(Icons.history),
            label: const Text('Team Century history'),
          ),
          const SizedBox(height: 16),
          FutureBuilder<List<TeamCenturyMatch>>(
            future: store.loadAll(),
            builder: (context, snapshot) {
              final active = (snapshot.data ?? const <TeamCenturyMatch>[])
                  .where((m) => m.createdBy == account.id && !m.matchEnded)
                  .toList();
              if (active.isEmpty) return const SizedBox.shrink();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Continue match',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  for (final match in active)
                    Card(
                      child: ListTile(
                        title: Text(
                          '${match.teamAName} ${match.scoreFor(TeamCenturySide.a)} · ${match.teamBName} ${match.scoreFor(TeamCenturySide.b)}',
                        ),
                        subtitle: Text('Target ${match.target}'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => TeamCenturyLiveScreen(
                              match: match,
                              store: store,
                              runEventTimerTicker: true,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

class _TeamPlayerDraft {
  _TeamPlayerDraft({
    String name = '',
    this.team = TeamCenturySide.a,
    this.userId,
  }) : name = TextEditingController(text: name);
  final TextEditingController name;
  TeamCenturySide team;
  String? userId;
  void dispose() => name.dispose();
}

class TeamCenturySetupScreen extends StatefulWidget {
  const TeamCenturySetupScreen({
    super.key,
    required this.account,
    required this.profiles,
    required this.store,
  });
  final PlayerAccount account;
  final MatchRepository profiles;
  final TeamCenturyRepository store;
  @override
  State<TeamCenturySetupScreen> createState() => _TeamCenturySetupScreenState();
}

class _TeamCenturySetupScreenState extends State<TeamCenturySetupScreen> {
  late List<_TeamPlayerDraft> _players;
  final _aName = TextEditingController(text: 'Team A');
  final _bName = TextEditingController(text: 'Team B');
  final _customTarget = TextEditingController(text: '500');
  int _count = 2;
  int _target = 100;
  bool _custom = false;
  bool _red = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final n = widget.account.displayName.isEmpty
        ? widget.account.username
        : widget.account.displayName;
    _players = [
      _TeamPlayerDraft(
        name: n,
        team: TeamCenturySide.a,
        userId: widget.account.id,
      ),
      _TeamPlayerDraft(name: '', team: TeamCenturySide.b),
    ];
  }

  @override
  void dispose() {
    for (final p in _players) {
      p.dispose();
    }
    _aName.dispose();
    _bName.dispose();
    _customTarget.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('New Team Century match'),
      actions: const [RulebookAppBarAction(mode: RulebookMode.teamCentury)],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text('Players', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final count in const [2, 4, 6, 8])
                ChoiceChip(
                  key: Key('team-century-count-$count'),
                  label: Text('$count players'),
                  selected: _count == count,
                  onSelected: _busy ? null : (_) => _setCount(count),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Choose players and assign each to one of two equal teams.',
            style: TextStyle(color: PotiqColors.textSecondary),
          ),
          for (var i = 0; i < _players.length; i++) _playerEditor(i),
          const SizedBox(height: 10),
          Text('Team names', style: Theme.of(context).textTheme.titleMedium),
          TextField(
            controller: _aName,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Team A'),
          ),
          TextField(
            controller: _bName,
            enabled: !_busy,
            decoration: const InputDecoration(labelText: 'Team B'),
          ),
          const SizedBox(height: 12),
          Text('Shared target', style: Theme.of(context).textTheme.titleMedium),
          Wrap(
            spacing: 6,
            children: [
              for (final n in const [100, 200, 300])
                ChoiceChip(
                  label: Text('$n'),
                  selected: !_custom && _target == n,
                  onSelected: _busy
                      ? null
                      : (_) => setState(() {
                          _target = n;
                          _custom = false;
                        }),
                ),
              ChoiceChip(
                label: const Text('Custom'),
                selected: _custom,
                onSelected: _busy
                    ? null
                    : (_) => setState(() => _custom = true),
              ),
            ],
          ),
          if (_custom)
            TextField(
              controller: _customTarget,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Custom target'),
            ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('With red'),
            value: _red,
            onChanged: _busy ? null : (v) => setState(() => _red = v),
          ),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          const SizedBox(height: 12),
          FilledButton(
            key: const Key('team-century-confirm-start'),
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
      margin: const EdgeInsets.only(top: 7),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: Key('team-century-player-$index'),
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
                IconButton(
                  tooltip: 'Find registered player',
                  onPressed: _busy ? null : () => _findPlayer(index),
                  icon: const Icon(Icons.search),
                ),
              ],
            ),
            const SizedBox(height: 6),
            SegmentedButton<TeamCenturySide>(
              segments: TeamCenturySide.values
                  .map(
                    (side) =>
                        ButtonSegment(value: side, label: Text(side.label)),
                  )
                  .toList(),
              selected: {draft.team},
              onSelectionChanged: _busy
                  ? null
                  : (v) => setState(() => draft.team = v.first),
            ),
          ],
        ),
      ),
    );
  }

  void _setCount(int count) => setState(() {
    _count = count;
    while (_players.length < count) {
      final index = _players.length;
      _players.add(
        _TeamPlayerDraft(
          team: index.isEven ? TeamCenturySide.a : TeamCenturySide.b,
        ),
      );
    }
    while (_players.length > count) {
      _players.removeLast().dispose();
    }
  });

  Future<void> _findPlayer(int index) async {
    final found = await showDialog<PlayerProfile>(
      context: context,
      builder: (_) => _TeamPlayerSearch(repository: widget.profiles),
    );
    if (found == null || !mounted) return;
    setState(() {
      _players[index].name.text = found.displayName;
      _players[index].userId = found.id;
    });
  }

  Future<void> _start() async {
    final target = _custom ? int.tryParse(_customTarget.text.trim()) : _target;
    final ids = [
      for (var i = 0; i < _players.length; i++)
        _players[i].userId ?? 'guest-${newEntityId()}',
    ];
    if (target == null ||
        target <= 0 ||
        _aName.text.trim().isEmpty ||
        _bName.text.trim().isEmpty ||
        _players.any((p) => p.name.text.trim().isEmpty) ||
        ids.toSet().length != ids.length ||
        _players.where((p) => p.team == TeamCenturySide.a).length * 2 !=
            _count) {
      setState(
        () => _error = 'Enter a valid target, team names, unique player names and exactly equal teams.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final match = TeamCenturyMatch.start(
        id: newEntityId(),
        createdBy: widget.account.id,
        participants: [
          for (var i = 0; i < _players.length; i++)
            (
              id: ids[i],
              name: _players[i].name.text.trim(),
              team: _players[i].team,
            ),
        ],
        teamAName: _aName.text,
        teamBName: _bName.text,
        target: target,
        redInPlay: _red,
      );
      await widget.store.save(match);
      if (mounted) Navigator.of(context).pop(match);
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = 'Match could not be saved or setup is invalid. $e',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _TeamPlayerSearch extends StatefulWidget {
  const _TeamPlayerSearch({required this.repository});
  final MatchRepository repository;
  @override
  State<_TeamPlayerSearch> createState() => _TeamPlayerSearchState();
}

class _TeamPlayerSearchState extends State<_TeamPlayerSearch> {
  final _query = TextEditingController();
  List<PlayerProfile> _results = const [];
  bool _busy = false;
  String? _error;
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
                onPressed: _search,
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => _search(),
          ),
          if (_busy) const LinearProgressIndicator(),
          if (_error != null) Text(_error!),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final p in _results)
                  ListTile(
                    title: Text(p.displayName),
                    subtitle: Text(p.username),
                    onTap: () => Navigator.of(context).pop(p),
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
          if (results.isEmpty) _error = 'No players found.';
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = 'Player search unavailable.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class TeamCenturyLiveScreen extends StatefulWidget {
  const TeamCenturyLiveScreen({
    super.key,
    required this.match,
    required this.store,
    this.runEventTimerTicker = false,
    this.clock,
  });
  final TeamCenturyMatch match;
  final TeamCenturyRepository store;
  final bool runEventTimerTicker;
  final DateTime Function()? clock;
  @override
  State<TeamCenturyLiveScreen> createState() => _TeamCenturyLiveScreenState();
}

class _TeamCenturyLiveScreenState extends State<TeamCenturyLiveScreen>
    with WidgetsBindingObserver {
  late TeamCenturyMatch _match;
  bool _busy = false;
  bool _yellowDialogShown = false;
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

  DateTime _eventTimerAnchor(TeamCenturyMatch match) {
    for (final event in match.effectiveEvents.reversed) {
      if (switch (event.type) {
        'pot' ||
        'yellow_pot' ||
        'winning_pot' ||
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
    _showYellowDecision();
  }

  @override
  Widget build(BuildContext context) {
    final current = _match.currentPlayer;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Team Century'),
        actions: [
          const RulebookAppBarAction(mode: RulebookMode.teamCentury),
          IconButton(
            key: const Key('team-century-scoreboard'),
            tooltip: 'Scoreboard',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) => DedicatedScoreboardScreen(
                  viewModel: LocalModeScoreboardMappers.teamCentury(_match),
                ),
              ),
            ),
            icon: const Icon(Icons.tv_outlined),
          ),
          IconButton(
            tooltip: 'Match history',
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute(
                builder: (_) =>
                    TeamCenturyDetailScreen(match: _match, store: widget.store),
              ),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: PotiqPageBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 26),
          children: [
            _scoreboard(),
            if (current != null && !_match.matchEnded)
              Card(
                color: PotiqColors.emeraldTint,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.sports),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'At the table: ${current.name}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${_match.nameFor(current.team)} · visit ${_match.currentVisitPoints} points',
                      ),
                      const SizedBox(height: 4),
                      Row(
                        key: const Key('team-century-event-entry-time'),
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
            if (_match.matchEnded) _winnerCard(),
            const SizedBox(height: 8),
            Text('Turn order', style: Theme.of(context).textTheme.titleMedium),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (var i = 0; i < _match.turnOrder.length; i++) _turnChip(i),
              ],
            ),
            const SizedBox(height: 8),
            ExpansionTile(
              title: const Text('Extra Details'),
              children: [
                for (final side in TeamCenturySide.values) _teamDetails(side),
              ],
            ),
            if (current != null &&
                !_match.matchEnded &&
                !_match.pendingYellowDecision) ...[
              const SizedBox(height: 8),
              Text(
                'Pot a ball',
                style: Theme.of(context).textTheme.titleMedium,
              ),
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
                      (b) => b != CenturyBall.red || _match.redInPlay,
                    ))
                      _ballControl(ball),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (_match.redInPlay && _match.redOnTable)
                    OutlinedButton(
                      key: const Key('team-century-red-miss'),
                      onPressed: _busy ? null : _redMiss,
                      child: const Text('Miss red · −10'),
                    ),
                  OutlinedButton(
                    key: const Key('team-century-miss'),
                    onPressed: _busy ? null : _confirmMiss,
                    child: const Text('Miss · no deduction'),
                  ),
                  OutlinedButton(
                    key: const Key('team-century-foul'),
                    onPressed: _busy ? null : _foul,
                    child: const Text('Foul'),
                  ),
                  OutlinedButton(
                    key: const Key('team-century-undo'),
                    onPressed: _busy || !_hasUndo
                        ? null
                        : () => _apply(const TeamCenturyUndo()),
                    child: const Text('Undo'),
                  ),
                ],
              ),
            ],
            if (_match.matchEnded && _hasUndo)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const Key('team-century-undo-after-win'),
                  onPressed: _busy
                      ? null
                      : () => _apply(const TeamCenturyUndo()),
                  icon: const Icon(Icons.undo),
                  label: const Text('Undo last action'),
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
            if (_busy) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Text(
              'Match event history',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final event in _match.events.reversed.take(40))
              _eventTile(event),
          ],
        ),
      ),
    );
  }

  Widget _scoreboard() => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Text(
            _match.matchEnded ? 'Match complete' : 'Target ${_match.target}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _teamScore(TeamCenturySide.a)),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Text('VS'),
              ),
              Expanded(child: _teamScore(TeamCenturySide.b)),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Difference ${(_match.scoreFor(TeamCenturySide.a) - _match.scoreFor(TeamCenturySide.b)).abs()}',
          ),
        ],
      ),
    ),
  );
  Widget _teamScore(TeamCenturySide side) {
    final score = _match.scoreFor(side);
    return Column(
      children: [
        Text(
          _match.nameFor(side),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: PotiqColors.emerald,
            fontWeight: FontWeight.w700,
          ),
        ),
        Text(
          '$score',
          style: const TextStyle(fontSize: 38, fontWeight: FontWeight.w800),
        ),
        Text('$score / ${_match.target}'),
      ],
    );
  }

  Widget _turnChip(int index) {
    final id = _match.turnOrder[index];
    final player = _match.playerById(id)!;
    final active = !_match.matchEnded && index == _match.turnIndex;
    return Chip(
      avatar: active ? const Icon(Icons.play_arrow, size: 16) : null,
      label: Text('${index + 1}. ${player.name}'),
      backgroundColor: active ? PotiqColors.emeraldTint : null,
    );
  }

  Widget _teamDetails(TeamCenturySide side) => Card(
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${_match.nameFor(side)} · ${_match.scoreFor(side)}',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final p in _match.players.where((p) => p.team == side))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(p.name),
              subtitle: Text(
                'Pots: ${CenturyBall.values.where((b) => (p.pots[b] ?? 0) > 0).map((b) => '${b.label} ${p.pots[b]}').join(' · ').ifEmpty('none')} · Fouls ${p.fouls} · Deductions ${p.deductions}',
              ),
              trailing: Text(
                '${p.score}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
        ],
      ),
    ),
  );
  Widget _ballControl(CenturyBall ball) {
    final available = ball == CenturyBall.red
        ? _match.redOnTable
        : _match.coloursOnTable.contains(ball);
    return SnookerBallScoringControl(
      key: Key('team-century-ball-${ball.name}'),
      name: ball.label,
      points: ball.points,
      color: centuryBallColor(ball),
      enabled: available && !_busy,
      onPressed: available && !_busy
          ? () => _apply(TeamCenturyPot(ball))
          : null,
      ballDiameter: 42,
    );
  }

  Widget _winnerCard() => Card(
    color: PotiqColors.emeraldTint,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Text(
        '${_match.nameFor(_match.winner!)} wins at ${_match.target} points',
        style: Theme.of(context).textTheme.titleLarge,
      ),
    ),
  );
  bool get _hasUndo => _match.effectiveEvents.isNotEmpty;
  Widget _eventTile(TeamCenturyEvent event) {
    final actor = event.actorId == null
        ? null
        : _match.playerById(event.actorId!);
    final ballName = event.details['ball'] as String?;
    final type = event.type;
    final text = switch (type) {
      'pot' || 'yellow_pot' || 'winning_pot' =>
        '${actor?.name ?? 'Player'} potted ${ballName == null ? 'ball' : CenturyBall.values.byName(ballName).label} +${event.details['points']}',
      'miss' => '${actor?.name ?? 'Player'} missed · no deduction',
      'red_miss' => '${actor?.name ?? 'Player'} missed red · −10',
      'foul' =>
        '${actor?.name ?? 'Player'} foul · −${event.details['penalty']}',
      'yellow_respot_decision' =>
        event.details['respotColours'] == true
            ? 'All colours respotted'
            : 'Yellow left off its spot',
      'undo' => 'Undo · ${event.details['undidType']}',
      _ => type,
    };
    final undone = _match.events.any((e) => e.undoesEventId == event.id);
    return Card(
      child: ListTile(
        dense: true,
        leading: Icon(
          type == 'foul' || type == 'red_miss'
              ? Icons.warning_amber
              : Icons.circle,
          color: type == 'foul' || type == 'red_miss'
              ? PotiqColors.danger
              : PotiqColors.emerald,
          size: 18,
        ),
        title: Text(undone ? 'Undone · $text' : text),
        subtitle: Text(
          'Event ${event.index + 1} · ${event.createdAt.toLocal()}${event.shotDurationMs == null ? '' : ' · Event-entry elapsed ${_formatEventEntryDuration(event.shotDurationMs!)}'}',
        ),
      ),
    );
  }

  Future<void> _apply(TeamCenturyAction action) async {
    if (_busy) return;
    final now = _now();
    final shotDurationMs = isTeamCenturyTimedAction(action)
        ? max(0, now.difference(_eventTimerAnchor(_match)).inMilliseconds)
        : null;
    final result = TeamCenturyEngine.apply(
      _match,
      action,
      eventId: newEntityId(),
      now: now,
      shotDurationMs: shotDurationMs,
    );
    if (result is TeamCenturyRejected) {
      setState(() => _error = result.reason);
      return;
    }
    final next = (result as TeamCenturyAccepted).state;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.store.save(next);
      if (!mounted) return;
      setState(() {
        _match = next;
        _resetEventTimer();
      });
      if (next.pendingYellowDecision) _showYellowDecision();
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'The action could not be saved locally; the match state was not advanced.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _showYellowDecision() async {
    if (!_match.pendingYellowDecision || _yellowDialogShown) return;
    _yellowDialogShown = true;
    final respot = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Yellow potted'),
        content: const Text('Would you like to respot all six colours?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text("Don't Respot"),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Respot all colours'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    _yellowDialogShown = false;
    if (respot != null) {
      await _apply(TeamCenturyYellowDecision(respotColours: respot));
    }
  }

  Future<void> _confirmMiss() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('End visit?'),
        content: const Text('A normal miss passes play with no deduction.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Miss'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _apply(const TeamCenturyMiss());
  }

  Future<void> _redMiss() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Missed red?'),
        content: const Text(
          'This deducts 10 points from the active team and ends the visit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await _apply(const TeamCenturyRedMiss());
  }

  Future<void> _foul() async {
    final choice = await showDialog<({bool confirmed, CenturyBall? ball})>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Record foul'),
        content: const Text(
          'Choose the involved ball for a minimum 4-point deduction. Leave blank for 4.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, (confirmed: true, ball: null)),
            child: const Text('No ball · 4'),
          ),
          for (final b in CenturyBall.values.where(
            (b) => b != CenturyBall.red || _match.redInPlay,
          ))
            TextButton(
              onPressed: () =>
                  Navigator.pop(context, (confirmed: true, ball: b)),
              child: Text('${b.label} · ${b.points}'),
            ),
        ],
      ),
    );
    if (mounted && choice?.confirmed == true) {
      await _apply(TeamCenturyFoul(ballInvolved: choice!.ball));
    }
  }
}

String _formatEventEntryDuration(int milliseconds) {
  final seconds = milliseconds ~/ 1000;
  return '${(seconds ~/ 60).toString().padLeft(2, '0')}:${(seconds % 60).toString().padLeft(2, '0')}';
}

class TeamCenturyHistoryScreen extends StatelessWidget {
  const TeamCenturyHistoryScreen({
    super.key,
    required this.store,
    this.createdBy,
  });
  final TeamCenturyRepository store;
  final String? createdBy;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Team Century history')),
    body: PotiqPageBackground(
      child: FutureBuilder<List<TeamCenturyMatch>>(
        future: store.loadAll(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'Team Century history could not be loaded: ${snapshot.error}',
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final matches = snapshot.data!
              .where((m) => createdBy == null || m.createdBy == createdBy)
              .toList();
          if (matches.isEmpty) {
            return const Center(child: Text('No Team Century matches saved.'));
          }
          return ListView(
            children: [
              for (final m in matches)
                Card(
                  child: ListTile(
                    title: Text(
                      '${m.teamAName} ${m.scoreFor(TeamCenturySide.a)} · ${m.teamBName} ${m.scoreFor(TeamCenturySide.b)}',
                    ),
                    subtitle: Text(
                      'Target ${m.target} · ${m.winner == null ? 'In progress' : '${m.nameFor(m.winner!)} won'} · ${m.createdAt.toLocal()}',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) => m.matchEnded
                            ? TeamCenturyDetailScreen(match: m, store: store)
                            : TeamCenturyLiveScreen(
                                match: m,
                                store: store,
                                runEventTimerTicker: true,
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

class TeamCenturyDetailScreen extends StatelessWidget {
  const TeamCenturyDetailScreen({super.key, required this.match, this.store});
  final TeamCenturyMatch match;
  final TeamCenturyRepository? store;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Team Century result')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Text(
                    match.winner == null
                        ? 'Match in progress'
                        : '${match.nameFor(match.winner!)} wins',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(
                    'Target ${match.target} · ${match.redInPlay ? 'With red' : 'Without red'}',
                  ),
                  for (final side in TeamCenturySide.values)
                    Text(
                      '${match.nameFor(side)}: ${match.scoreFor(side)}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                ],
              ),
            ),
          ),
          for (final side in TeamCenturySide.values)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      match.nameFor(side),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final p in match.players.where((p) => p.team == side))
                      ListTile(
                        title: Text(p.name),
                        subtitle: Text(
                          'Pots ${CenturyBall.values.where((b) => (p.pots[b] ?? 0) > 0).map((b) => '${b.label} ${p.pots[b]}').join(', ').ifEmpty('none')} · Fouls ${p.fouls} · deductions ${p.deductions}',
                        ),
                        trailing: Text('${p.score}'),
                      ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Full event history',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final e in match.events)
            ListTile(
              dense: true,
              title: Text('${e.index + 1}. ${e.type}'),
              subtitle: Text(
                '${e.actorId == null ? '' : match.playerById(e.actorId!)?.name ?? ''} ${e.details}${e.shotDurationMs == null ? '' : ' · Event-entry elapsed ${_formatEventEntryDuration(e.shotDurationMs!)}'}',
              ),
            ),
        ],
      ),
    ),
  );
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
