import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import 'friends_repository.dart';
import '../player_profile/player_avatar.dart';

enum _FriendsSection { friends, requests, search, activity, privacy, blocked }

class FriendsScreen extends StatefulWidget {
  const FriendsScreen({super.key, this.repository, this.onCopyPotIQId});
  final FriendsRepository? repository;
  final Future<void> Function(String id)? onCopyPotIQId;

  @override
  State<FriendsScreen> createState() => _FriendsScreenState();
}

class _FriendsScreenState extends State<FriendsScreen> {
  final _query = TextEditingController();
  final _searchFocus = FocusNode();
  var _section = _FriendsSection.friends;
  var _incoming = true;
  var _refreshing = false;
  var _searching = false;
  var _activityLoading = false;
  var _hasSearched = false;
  var _searchSequence = 0;
  String? _error;
  String? _searchError;
  String? _activityError;
  List<FriendProfile> _friends = const [];
  FriendProfile? _currentProfile;
  List<FriendProfile> _blocked = const [];
  List<FriendRequest> _requests = const [];
  List<FriendRequest> _incomingRequests = const [];
  List<FriendRequest> _sentRequests = const [];
  List<FriendProfile> _results = const [];
  List<FriendActivityItem> _activity = const [];
  PlayerVisibility _visibility = const PlayerVisibility();
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _refresh();
    _loadCurrentProfile();
  }

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final repository = widget.repository;
    if (repository == null) return;
    setState(() {
      _refreshing = true;
      _error = null;
    });
    try {
      final values = await Future.wait<Object>([
        repository.listFriends(),
        repository.listRequests(incoming: true),
        repository.listRequests(incoming: false),
        repository.listBlockedPlayers(),
        repository.loadVisibility(),
      ]);
      if (!mounted) return;
      setState(() {
        _friends = values[0] as List<FriendProfile>;
        _incomingRequests = values[1] as List<FriendRequest>;
        _sentRequests = values[2] as List<FriendRequest>;
        _requests = _incoming ? _incomingRequests : _sentRequests;
        _blocked = values[3] as List<FriendProfile>;
        _visibility = values[4] as PlayerVisibility;
      });
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _loadCurrentProfile() async {
    final repository = widget.repository;
    if (repository is! FriendsIdentityRepository) return;
    try {
      final identityRepository = repository as FriendsIdentityRepository;
      final profile = await identityRepository.loadCurrentProfile();
      if (mounted) setState(() => _currentProfile = profile);
    } catch (_) {
      // Keep discovery usable when an older backend has not provisioned the
      // self-profile query yet. Friend requests and visibility remain owned by
      // the authenticated repository.
    }
  }

  Future<void> _copyOwnPotIQId() async {
    final id = _currentProfile?.potiqId.trim() ?? '';
    if (id.isEmpty) return;
    final copy = widget.onCopyPotIQId;
    if (copy == null) {
      await Clipboard.setData(ClipboardData(text: id));
    } else {
      await copy(id);
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('PotIQ ID copied')));
  }

  Future<void> _search() async {
    final repository = widget.repository;
    if (repository == null) return;
    final query = normalizeFriendsSearchQuery(_query.text);
    if (query.length < 3) {
      setState(() {
        _hasSearched = false;
        _searchError = 'Enter at least 3 characters to search.';
        _results = const [];
      });
      return;
    }
    final sequence = ++_searchSequence;
    setState(() {
      _searching = true;
      _hasSearched = true;
      _searchError = null;
    });
    try {
      final result = await repository.searchPlayers(query);
      if (mounted && sequence == _searchSequence) {
        setState(() => _results = result);
      }
    } catch (error) {
      if (mounted && sequence == _searchSequence) {
        setState(() {
          _results = const [];
          _searchError = '$error';
        });
      }
    } finally {
      if (mounted && sequence == _searchSequence) {
        setState(() => _searching = false);
      }
    }
  }

  Future<void> _loadActivity() async {
    final repository = widget.repository;
    if (repository == null) return;
    setState(() {
      _activityLoading = true;
      _activityError = null;
    });
    try {
      final items = await repository.listActivity();
      if (mounted) setState(() => _activity = items);
    } catch (error) {
      if (mounted) setState(() => _activityError = '$error');
    } finally {
      if (mounted) setState(() => _activityLoading = false);
    }
  }

  List<Widget> _activityContent() {
    if (_activityLoading && _activity.isEmpty) {
      return const [
        Padding(
          padding: EdgeInsets.all(28),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_activityError != null && _activity.isEmpty) {
      return [
        _Message(text: _activityError!, isError: true),
        TextButton.icon(
          onPressed: _activityLoading ? null : _loadActivity,
          icon: const Icon(Icons.refresh),
          label: const Text('Try again'),
        ),
      ];
    }
    if (_activity.isEmpty) {
      return [
        const _Message(
          text: 'No completed matches are visible in your activity feed.',
        ),
        TextButton.icon(
          onPressed: _activityLoading ? null : _loadActivity,
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh activity'),
        ),
      ];
    }
    return [
      for (final item in _activity)
        Card(
          child: ListTile(
            leading: const Icon(Icons.sports_score_outlined),
            title: Text('${item.playerName} completed a match'),
            subtitle: Text(
              '${item.modeLabel} · ${MaterialLocalizations.of(context).formatMediumDate(item.completedAt)}',
            ),
          ),
        ),
      TextButton.icon(
        onPressed: _activityLoading ? null : _loadActivity,
        icon: const Icon(Icons.refresh),
        label: const Text('Refresh activity'),
      ),
    ];
  }

  Future<void> _run(String id, Future<void> Function() action) async {
    if (widget.repository == null || _busyId != null) return;
    setState(() {
      _busyId = id;
      _error = null;
    });
    try {
      await action();
      await _refresh();
      if (mounted) setState(() => _results = const []);
    } catch (error) {
      if (mounted) setState(() => _error = '$error');
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _saveVisibility(PlayerVisibility value) async {
    final repository = widget.repository;
    if (repository == null) return;
    final previousVisibility = _visibility;
    setState(() {
      _visibility = value;
      _busyId = 'privacy';
      _error = null;
    });
    try {
      await repository.updateVisibility(value);
    } catch (error) {
      if (mounted) {
        setState(() {
          _visibility = previousVisibility;
          _error = '$error';
        });
      }
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Friends'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: _refreshing ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
        PopupMenuButton<_FriendsSection>(
          tooltip: 'Privacy and blocked players',
          icon: const Icon(Icons.tune),
          onSelected: (section) => setState(() => _section = section),
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: _FriendsSection.privacy,
              child: Text('Privacy controls'),
            ),
            PopupMenuItem(
              value: _FriendsSection.blocked,
              child: Text('Blocked players'),
            ),
          ],
        ),
      ],
    ),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        children: [
          if (_currentProfile != null) _identityCard(_currentProfile!),
          const Text(
            'Play with friends, manage requests and follow their progress.',
            style: TextStyle(color: PotiqColors.textSecondary, height: 1.5),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final section in [
                        _FriendsSection.friends,
                        _FriendsSection.requests,
                        _FriendsSection.search,
                        _FriendsSection.activity,
                      ]) ...[
                        ChoiceChip(
                          label: Text(_label(section)),
                          selected: _section == section,
                          onSelected: (_) {
                            setState(() => _section = section);
                            if (section == _FriendsSection.activity) {
                              _loadActivity();
                            }
                          },
                        ),
                        const SizedBox(width: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            _Message(text: _error!, isError: true),
          ],
          if (_refreshing && _section != _FriendsSection.search)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: LinearProgressIndicator(minHeight: 2),
            ),
          if (widget.repository == null)
            const _Message(
              text: 'Friends is unavailable until the authenticated service is configured.',
            )
          else
            ..._sectionContent(),
        ],
      ),
    ),
  );

  List<Widget> _sectionContent() => switch (_section) {
    _FriendsSection.friends => _friendsContent(),
    _FriendsSection.requests => _requestsContent(),
    _FriendsSection.search => _searchContent(),
    _FriendsSection.activity => _activityContent(),
    _FriendsSection.privacy => _privacyContent(),
    _FriendsSection.blocked => _blockedContent(),
  };

  Widget _identityCard(FriendProfile profile) => Card(
    color: PotiqColors.surface,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          PlayerAvatar(avatarId: profile.avatarId, size: 44),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.displayName.isEmpty
                      ? profile.username
                      : profile.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '@${profile.username} · ${profile.potiqId.isEmpty ? 'PotIQ ID unavailable' : profile.potiqId}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: PotiqColors.textSecondary),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Copy PotIQ ID',
            onPressed: profile.potiqId.isEmpty ? null : _copyOwnPotIQId,
            icon: const Icon(Icons.copy_outlined),
          ),
        ],
      ),
    ),
  );

  List<Widget> _friendsContent() => _friends.isEmpty
      ? [const _Message(text: 'Your friends will appear here.')]
      : [
          for (final friend in _friends)
            _profileCard(
              friend,
              trailing: PopupMenuButton<String>(
                onSelected: (action) {
                  if (action == 'remove') {
                    _run(
                      friend.id,
                      () => widget.repository!.removeFriend(friend.id),
                    );
                  } else if (action == 'block') {
                    _run(
                      friend.id,
                      () => widget.repository!.blockPlayer(friend.id),
                    );
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'remove', child: Text('Remove friend')),
                  PopupMenuItem(value: 'block', child: Text('Block player')),
                ],
              ),
            ),
        ];

  List<Widget> _requestsContent() => [
    SegmentedButton<bool>(
      segments: const [
        ButtonSegment(value: true, label: Text('Received')),
        ButtonSegment(value: false, label: Text('Sent')),
      ],
      selected: {_incoming},
      onSelectionChanged: (value) {
        setState(() {
          _incoming = value.first;
          _requests = _incoming ? _incomingRequests : _sentRequests;
        });
      },
    ),
    const SizedBox(height: 8),
    if (_requests.isEmpty)
      const _Message(text: 'No friend requests.')
    else
      for (final request in _requests)
        _profileCard(
          request.profile,
          trailing: request.isIncoming
              ? Wrap(
                  children: [
                    IconButton(
                      tooltip: 'Accept request',
                      onPressed: _busyId == request.id
                          ? null
                          : () => _run(
                              request.id,
                              () => widget.repository!.respondToRequest(
                                request.id,
                                accept: true,
                              ),
                            ),
                      icon: const Icon(Icons.check_circle_outline),
                    ),
                    IconButton(
                      tooltip: 'Decline request',
                      onPressed: _busyId == request.id
                          ? null
                          : () => _run(
                              request.id,
                              () => widget.repository!.respondToRequest(
                                request.id,
                                accept: false,
                              ),
                            ),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                )
              : IconButton(
                  tooltip: 'Cancel request',
                  onPressed: _busyId == request.id
                      ? null
                      : () => _run(
                          request.id,
                          () => widget.repository!.cancelRequest(
                            request.profile.id,
                          ),
                        ),
                  icon: const Icon(Icons.cancel_outlined),
                ),
        ),
  ];

  List<Widget> _searchContent() => [
    Row(
      children: [
        Expanded(
          child: TextField(
            key: const Key('friends-search-input'),
            controller: _query,
            focusNode: _searchFocus,
            enabled: widget.repository != null,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _search(),
            decoration: InputDecoration(
              labelText: 'Find a player',
              hintText: 'Name, username or PotIQ ID',
              prefixIcon: Icon(Icons.search),
              suffixIcon: _query.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      onPressed: () {
                        _searchSequence++;
                        _query.clear();
                        setState(() {
                          _results = const [];
                          _searchError = null;
                          _hasSearched = false;
                          _searching = false;
                        });
                      },
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 96,
          child: FilledButton(
            onPressed: _searching ? null : _search,
            child: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Search', maxLines: 1, softWrap: false),
            ),
          ),
        ),
      ],
    ),
    if (_searching) ...[
      const SizedBox(height: 14),
      const LinearProgressIndicator(minHeight: 2),
      const SizedBox(height: 8),
      const _Message(text: 'Searching PotIQ players…'),
    ] else if (_searchError != null) ...[
      const SizedBox(height: 10),
      _Message(text: _searchError!, isError: true),
      TextButton.icon(
        onPressed: _searching ? null : _search,
        icon: const Icon(Icons.refresh),
        label: const Text('Try again'),
      ),
    ] else if (_results.isEmpty) ...[
      const SizedBox(height: 10),
      _Message(
        text: _hasSearched
            ? 'No players found. Check the name, username or PotIQ ID and try again.'
            : 'Search by display name, username or PotIQ ID.',
      ),
    ],
    for (final profile in _results)
      _profileCard(profile, trailing: _searchResultAction(profile)),
  ];

  Widget _searchResultAction(FriendProfile profile) {
    if (_friends.any((friend) => friend.id == profile.id)) {
      return const Chip(
        avatar: Icon(Icons.check, size: 16),
        label: Text('Friends'),
      );
    }
    if (_sentRequests.any((request) => request.profile.id == profile.id)) {
      return const Chip(
        avatar: Icon(Icons.schedule, size: 16),
        label: Text('Request sent'),
      );
    }
    final incomingMatches = _incomingRequests
        .where((request) => request.profile.id == profile.id)
        .toList();
    if (incomingMatches.isNotEmpty) {
      final incoming = incomingMatches.first;
      return TextButton.icon(
        onPressed: _busyId == profile.id
            ? null
            : () => _run(
                incoming.id,
                () => widget.repository!.respondToRequest(
                  incoming.id,
                  accept: true,
                ),
              ),
        icon: const Icon(Icons.check),
        label: const Text('Accept'),
      );
    }
    return IconButton(
      tooltip: 'Send friend request',
      onPressed: _busyId == profile.id
          ? null
          : () => _run(
              profile.id,
              () => widget.repository!.sendRequest(profile.id),
            ),
      icon: const Icon(Icons.person_add_alt_1),
    );
  }

  List<Widget> _privacyContent() => [
    const _Message(
      text: 'Visibility is enforced by Supabase policies, not only hidden in this app.',
    ),
    for (final item in [
      (
        'Match results',
        _visibility.matchResults,
        (v) => _visibility.copyWith(matchResults: v),
      ),
      (
        'Statistics',
        _visibility.statistics,
        (v) => _visibility.copyWith(statistics: v),
      ),
      (
        'Rankings',
        _visibility.rankings,
        (v) => _visibility.copyWith(rankings: v),
      ),
      ('Profile', _visibility.profile, (v) => _visibility.copyWith(profile: v)),
      (
        'Activity',
        _visibility.activity,
        (v) => _visibility.copyWith(activity: v),
      ),
    ])
      Card(
        child: ListTile(
          title: Text(item.$1),
          trailing: DropdownButton<VisibilityLevel>(
            value: item.$2,
            items: [
              for (final level in VisibilityLevel.values)
                DropdownMenuItem(
                  value: level,
                  child: Text(_visibilityLabel(level)),
                ),
            ],
            onChanged: _busyId == 'privacy' || widget.repository == null
                ? null
                : (value) {
                    if (value != null) _saveVisibility(item.$3(value));
                  },
          ),
        ),
      ),
    if (_busyId == 'privacy') const LinearProgressIndicator(),
  ];

  List<Widget> _blockedContent() => _blocked.isEmpty
      ? [const _Message(text: 'You have not blocked any players.')]
      : [
          for (final profile in _blocked)
            _profileCard(
              profile,
              trailing: TextButton(
                onPressed: _busyId == profile.id
                    ? null
                    : () => _run(
                        profile.id,
                        () => widget.repository!.unblockPlayer(profile.id),
                      ),
                child: const Text('Unblock'),
              ),
            ),
        ];

  Widget _profileCard(FriendProfile profile, {required Widget trailing}) =>
      Card(
        child: ListTile(
          key: Key('friend-search-result-${profile.id}'),
          leading: PlayerAvatar(avatarId: profile.avatarId, size: 44),
          title: Text(
            profile.displayName.isEmpty
                ? profile.username
                : profile.displayName,
          ),
          subtitle: Text('@${profile.username} · ${profile.potiqId}'),
          trailing: trailing,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => _PlayerProfileView(profile: profile),
            ),
          ),
        ),
      );

  String _label(_FriendsSection section) => switch (section) {
    _FriendsSection.friends => 'Friends',
    _FriendsSection.requests => 'Requests',
    _FriendsSection.search => 'Search',
    _FriendsSection.activity => 'Activity',
    _FriendsSection.privacy => 'Privacy',
    _FriendsSection.blocked => 'Blocked',
  };

  String _visibilityLabel(VisibilityLevel level) => switch (level) {
    VisibilityLevel.public => 'Public',
    VisibilityLevel.friends => 'Friends',
    VisibilityLevel.private => 'Private',
  };
}

class _PlayerProfileView extends StatelessWidget {
  const _PlayerProfileView({required this.profile});
  final FriendProfile profile;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Player profile')),
    body: PotiqPageBackground(
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(20),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                PlayerAvatar(avatarId: profile.avatarId, size: 76),
                const SizedBox(height: 12),
                Text(
                  profile.displayName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text('@${profile.username}'),
                const SizedBox(height: 8),
                Text('PotIQ ID  ${profile.potiqId}'),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.text, this.isError = false});
  final String text;
  final bool isError;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Text(
        text,
        style: TextStyle(
          color: isError
              ? Theme.of(context).colorScheme.error
              : PotiqColors.textSecondary,
        ),
      ),
    ),
  );
}
