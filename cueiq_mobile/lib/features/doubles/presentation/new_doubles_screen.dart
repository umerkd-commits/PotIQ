import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../authentication/auth_repository.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/data/match_repository.dart';
import '../data/doubles_records.dart';
import '../data/doubles_repository.dart';
import '../domain/doubles_state.dart';

class NewDoublesScreen extends StatefulWidget {
  const NewDoublesScreen({
    super.key,
    required this.account,
    required this.mode,
    required this.doubles,
    required this.profiles,
  });

  final PlayerAccount account;
  final DoublesMode mode;
  final DoublesRepository doubles;
  final MatchRepository profiles;

  static const startKey = Key('start-doubles-match');

  @override
  State<NewDoublesScreen> createState() => _NewDoublesScreenState();
}

class _NewDoublesScreenState extends State<NewDoublesScreen> {
  var _playing = true;
  var _bestOf = 3;
  var _busy = false;
  String? _error;
  late List<_Pick> _picks;
  late final List<TextEditingController> _names;

  @override
  void initState() {
    super.initState();
    _picks = [
      _Pick.me(widget.account),
      const _Pick.empty(),
      const _Pick.empty(),
      const _Pick.empty(),
    ];
    _names = [for (final pick in _picks) TextEditingController(text: pick.name)];
  }

  @override
  void dispose() {
    for (final controller in _names) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const roles = ['A1', 'B1', 'A2', 'B2'];
    return Scaffold(
      appBar: AppBar(title: Text(widget.mode.label)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            widget.mode == DoublesMode.v1
                ? 'Visits go A1, B1, A2, B2. A player keeps the table until the visit ends.'
                : 'After every successful pot, that player’s teammate plays the next shot.',
          ),
          const SizedBox(height: 8),
          const Text('Doubles results stay in their own history and do not affect Elo.'),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I am playing'),
            subtitle: Text(_playing ? 'You are A1.' : 'You are the scorer only.'),
            value: _playing,
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _playing = value;
                    _picks[0] = value ? _Pick.me(widget.account) : const _Pick.empty();
                    _names[0].text = _picks[0].name;
                  }),
          ),
          for (var index = 0; index < 4; index++) ...[
            const SizedBox(height: 8),
            TextField(
              key: Key('doubles-name-$index'),
              enabled: !_busy && !(index == 0 && _playing),
              controller: _names[index],
              decoration: InputDecoration(
                labelText: '${DoublesRotation.teamName(DoublesRotation.teamOf(index))} ${roles[index]}',
              ),
              onChanged: (value) => _picks[index] = _picks[index].named(value),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _busy || (index == 0 && _playing) ? null : () => _search(index),
                child: const Text('Find registered player'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          Text('Match length', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final length in const [1, 3, 5, 7, 9, 11, 13])
                ChoiceChip(
                  label: Text('Best of $length'),
                  selected: _bestOf == length,
                  onSelected: _busy ? null : (_) => setState(() => _bestOf = length),
                ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          const SizedBox(height: 16),
          FilledButton(
            key: NewDoublesScreen.startKey,
            onPressed: _busy ? null : _start,
            child: Text(_busy ? 'Starting…' : 'Start match'),
          ),
        ],
      ),
    );
  }

  Future<void> _search(int index) async {
    final selected = await showDialog<PlayerProfile>(
      context: context,
      builder: (context) => _SearchDialog(repository: widget.profiles),
    );
    if (selected == null) {
      return;
    }
    setState(() {
      _picks[index] = _Pick(
        name: selected.displayName,
        guest: false,
        userId: selected.id,
      );
      _names[index].text = selected.displayName;
    });
  }

  Future<void> _start() async {
    final players = <DoublesPlayer>[];
    for (var index = 0; index < 4; index++) {
      final name = _picks[index].name.trim();
      if (name.isEmpty) {
        setState(() => _error = 'Enter a name for every player.');
        return;
      }
      players.add(
        DoublesPlayer(
          slot: index,
          displayName: name,
          isGuest: _picks[index].userId == null,
          userId: _picks[index].userId,
        ),
      );
    }
    final ids = players.map((player) => player.userId).whereType<String>().toList();
    if (ids.length != ids.toSet().length) {
      setState(() => _error = 'Each registered player can only take one place.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final match = await widget.doubles.startMatch(
        createdBy: widget.account.id,
        mode: widget.mode,
        bestOf: _bestOf,
        players: players,
      );
      if (mounted) {
        Navigator.of(context).pop(match);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The match could not be saved on this phone.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }
}

class _Pick {
  const _Pick({required this.name, required this.guest, this.userId});

  const _Pick.empty() : this(name: '', guest: true);

  factory _Pick.me(PlayerAccount account) {
    return _Pick(
      name: account.displayName.isEmpty ? account.username : account.displayName,
      guest: false,
      userId: account.id,
    );
  }

  final String name;
  final bool guest;
  final String? userId;

  _Pick named(String value) => _Pick(name: value, guest: true);
}

class _SearchDialog extends StatefulWidget {
  const _SearchDialog({required this.repository});

  final MatchRepository repository;

  @override
  State<_SearchDialog> createState() => _SearchDialogState();
}

class _SearchDialogState extends State<_SearchDialog> {
  var _results = const <PlayerProfile>[];
  String? _error;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Find player'),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Name or username'),
              onSubmitted: _search,
            ),
            if (_error != null) Text(_error!),
            for (final player in _results)
              ListTile(
                title: Text(player.displayName),
                subtitle: Text(player.username),
                onTap: () => Navigator.of(context).pop(player),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close'))],
    );
  }

  Future<void> _search(String query) async {
    try {
      final results = await widget.repository.searchPlayers(query);
      if (mounted) {
        setState(() {
          _results = results;
          _error = results.isEmpty ? 'No players found.' : null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Player search is unavailable.');
      }
    }
  }
}
