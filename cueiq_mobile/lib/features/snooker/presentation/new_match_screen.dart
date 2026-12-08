import 'package:material_ui/material_ui.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../authentication/auth_repository.dart';
import '../../rulebook/domain/rulebook_content.dart';
import '../../rulebook/presentation/rulebook_screen.dart';
import '../data/match_records.dart';
import '../data/match_repository.dart';
import '../data/supabase_match_repository.dart';
import 'player_avatar.dart';

class NewMatchScreen extends StatefulWidget {
  const NewMatchScreen({
    super.key,
    required this.account,
    required this.repository,
  });

  final PlayerAccount account;
  final MatchRepository repository;

  static const startKey = Key('start-snooker-match');

  @override
  State<NewMatchScreen> createState() => _NewMatchScreenState();
}

class _NewMatchScreenState extends State<NewMatchScreen> {
  static const _presetBestOf = [1, 3, 5, 7, 9, 11, 13, 17];
  final _customBestOfController = TextEditingController();
  var _playing = true;
  var _bestOf = 1;
  var _customLength = false;
  var _busy = false;
  String? _error;
  _SlotPick _first = const _SlotPick.empty();
  _SlotPick _second = const _SlotPick.empty();

  @override
  void dispose() {
    _customBestOfController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _first = _SlotPick.me(widget.account);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('New snooker match'),
        actions: const [RulebookAppBarAction(mode: RulebookMode.standard)],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'Standard snooker singles',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'You can play, or score for two other players. Guests do not need an account.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('I am playing'),
            subtitle: Text(
              _playing ? 'You are player 1.' : 'You are the scorer only.',
            ),
            value: _playing,
            onChanged: _busy
                ? null
                : (value) => setState(() {
                    _playing = value;
                    _first = value
                        ? _SlotPick.me(widget.account)
                        : const _SlotPick.empty();
                  }),
          ),
          const SizedBox(height: 8),
          _SlotEditor(
            label: 'Player 1',
            pick: _first,
            locked: _playing,
            account: widget.account,
            repository: widget.repository,
            onChanged: (pick) => setState(() => _first = pick),
          ),
          const SizedBox(height: 16),
          _SlotEditor(
            label: 'Player 2',
            pick: _second,
            locked: false,
            account: widget.account,
            repository: widget.repository,
            onChanged: (pick) => setState(() => _second = pick),
          ),
          const SizedBox(height: 20),
          Text('Match length', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final value in _presetBestOf)
                ChoiceChip(
                  label: Text('$value'),
                  selected: !_customLength && _bestOf == value,
                  onSelected: _busy
                      ? null
                      : (selected) {
                          if (selected) {
                            setState(() {
                              _bestOf = value;
                              _customLength = false;
                              _error = null;
                            });
                          }
                        },
                ),
              ChoiceChip(
                label: const Text('Custom'),
                selected: _customLength,
                onSelected: _busy
                    ? null
                    : (selected) => setState(() {
                        _customLength = selected;
                        _error = null;
                      }),
              ),
            ],
          ),
          if (_customLength) ...[
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('standard-custom-best-of'),
              controller: _customBestOfController,
              enabled: !_busy,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Custom positive odd frame count',
                helperText: '1–${MatchBook.maximumBestOf} frames',
                errorText: _error == 'Enter a positive odd frame count.'
                    ? 'Enter a positive odd number.'
                    : null,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
          ],
          const SizedBox(height: 20),
          FilledButton(
            key: NewMatchScreen.startKey,
            onPressed: _busy ? null : _start,
            child: Text(_busy ? 'Starting…' : 'Start match'),
          ),
        ],
      ),
    );
  }

  Future<void> _start() async {
    if (_customLength) {
      final custom = int.tryParse(_customBestOfController.text.trim());
      if (custom == null || !MatchBook.validStandardBestOf(custom)) {
        setState(() => _error = 'Enter a positive odd frame count.');
        return;
      }
      _bestOf = custom;
    }
    final first = _asParticipant(_first, 0);
    final second = _asParticipant(_second, 1);
    if (first == null || second == null) {
      setState(() => _error = 'Choose two players. A guest needs a name.');
      return;
    }
    if (first.userId != null && first.userId == second.userId) {
      setState(() => _error = 'Choose two different registered players.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final match = await widget.repository.startMatch(
        createdBy: widget.account.id,
        bestOf: _bestOf,
        players: [first, second],
      );
      if (mounted) {
        Navigator.of(context).pop(match);
      }
    } on MatchStorageException catch (error) {
      if (mounted) {
        setState(() => _error = error.message);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'The match could not be started.');
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  MatchParticipant? _asParticipant(_SlotPick pick, int slot) {
    final name = pick.displayName.trim();
    if (name.isEmpty) {
      return null;
    }
    if (pick.guest) {
      return MatchParticipant(slot: slot, displayName: name, isGuest: true);
    }
    if (pick.userId == null) {
      return null;
    }
    return MatchParticipant(
      slot: slot,
      displayName: name,
      isGuest: false,
      userId: pick.userId,
      avatarUrl: pick.avatarUrl,
      avatarId: pick.avatarId,
    );
  }
}

class _SlotPick {
  const _SlotPick({
    required this.displayName,
    required this.guest,
    this.userId,
    this.avatarUrl,
    this.avatarId = 'cue_01',
  });

  const _SlotPick.empty() : this(displayName: '', guest: false);

  factory _SlotPick.me(PlayerAccount account) {
    return _SlotPick(
      displayName: account.displayName.isEmpty
          ? account.username
          : account.displayName,
      guest: false,
      userId: account.id,
      avatarId: account.avatarId,
    );
  }

  final String displayName;
  final bool guest;
  final String? userId;
  final String? avatarUrl;
  final String avatarId;
}

class _SlotEditor extends StatefulWidget {
  const _SlotEditor({
    required this.label,
    required this.pick,
    required this.locked,
    required this.account,
    required this.repository,
    required this.onChanged,
  });

  final String label;
  final _SlotPick pick;
  final bool locked;
  final PlayerAccount account;
  final MatchRepository repository;
  final ValueChanged<_SlotPick> onChanged;

  @override
  State<_SlotEditor> createState() => _SlotEditorState();
}

class _SlotEditorState extends State<_SlotEditor> {
  final _search = TextEditingController();
  final _guest = TextEditingController();
  List<PlayerProfile> _results = const [];
  String? _searchError;

  @override
  void dispose() {
    _search.dispose();
    _guest.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pick = widget.pick;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.label, style: Theme.of(context).textTheme.titleMedium),
            if (pick.displayName.isNotEmpty)
              PlayerChip(
                player: MatchParticipant(
                  slot: 0,
                  displayName: pick.displayName,
                  isGuest: pick.guest,
                  userId: pick.userId,
                  avatarUrl: pick.avatarUrl,
                  avatarId: pick.avatarId,
                ),
                trailing: widget.locked
                    ? null
                    : IconButton(
                        onPressed: () =>
                            widget.onChanged(const _SlotPick.empty()),
                        icon: const Icon(Icons.close),
                      ),
              )
            else ...[
              if (!widget.locked)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () =>
                        widget.onChanged(_SlotPick.me(widget.account)),
                    child: const Text('Add me'),
                  ),
                ),
              TextField(
                controller: _search,
                decoration: const InputDecoration(
                  labelText: 'Search registered players',
                ),
                onChanged: _onSearch,
              ),
              if (_searchError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _searchError!,
                    style: const TextStyle(color: PotiqColors.danger),
                  ),
                ),
              for (final player in _results)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: PlayerAvatar(
                    name: player.displayName,
                    imageUrl: player.avatarUrl,
                    avatarId: player.avatarId,
                  ),
                  title: Text(player.displayName),
                  subtitle: Text(player.username),
                  onTap: () {
                    widget.onChanged(
                      _SlotPick(
                        displayName: player.displayName,
                        guest: false,
                        userId: player.id,
                        avatarUrl: player.avatarUrl,
                        avatarId: player.avatarId,
                      ),
                    );
                    setState(() => _results = const []);
                  },
                ),
              const SizedBox(height: 8),
              TextField(
                key: Key('guest-name-${widget.label}'),
                controller: _guest,
                decoration: const InputDecoration(labelText: 'Guest name'),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () {
                    final name = _guest.text.trim();
                    if (name.isEmpty) {
                      return;
                    }
                    widget.onChanged(_SlotPick(displayName: name, guest: true));
                  },
                  child: const Text('Add guest'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _onSearch(String value) async {
    try {
      final results = await widget.repository.searchPlayers(value);
      if (mounted) {
        setState(() {
          _results = results;
          _searchError = null;
        });
      }
    } on MatchStorageException catch (error) {
      if (mounted) {
        setState(() => _searchError = error.message);
      }
    }
  }
}
