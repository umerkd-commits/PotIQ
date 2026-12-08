import 'dart:async';

import 'package:flutter/services.dart';
import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/friends/friends_repository.dart';
import 'package:cueiq_mobile/features/friends/friends_screen.dart';
import 'package:cueiq_mobile/features/player_profile/profile_screen.dart';
import 'package:cueiq_mobile/core/theme/potiq_theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('search form lays out with PotIQ full-width button theme', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: PotiqTheme.dark(),
        home: FriendsScreen(repository: _FriendsRepository()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('friends-search-input')), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Search'), findsOneWidget);
  });

  testWidgets('accepted friends load and can be removed', (tester) async {
    final repository = _FriendsRepository()
      ..friends.add(_friend('friend-1', 'Umair Khan'));
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Umair Khan'), findsOneWidget);
    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove friend'));
    await tester.pumpAndSettle();

    expect(repository.removedUserIds, ['friend-1']);
    expect(find.text('Your friends will appear here.'), findsOneWidget);
  });

  testWidgets('incoming request can be accepted from the live screen', (
    tester,
  ) async {
    final repository = _FriendsRepository()
      ..requests.add(
        FriendRequest(
          id: 'request-1',
          profile: _friend('requester-1', 'Ali Raza'),
          isIncoming: true,
          createdAt: DateTime.utc(2026),
        ),
      );
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Requests'));
    await tester.pumpAndSettle();
    expect(find.text('Ali Raza'), findsOneWidget);

    await tester.tap(find.byTooltip('Accept request'));
    await tester.pumpAndSettle();

    expect(repository.responses, {'request-1': true});
    expect(
      repository.friends.map((friend) => friend.id),
      contains('requester-1'),
    );
    expect(find.text('No friend requests.'), findsOneWidget);
  });

  testWidgets('search results can send a real repository request', (
    tester,
  ) async {
    final repository = _FriendsRepository()
      ..searchResults.add(_friend('player-2', 'Umer Durrani'));
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'umer');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.text('Umer Durrani'), findsNWidgets(2));

    await tester.tap(find.byTooltip('Send friend request'));
    await tester.pumpAndSettle();

    expect(repository.sentUserIds, ['player-2']);
  });

  testWidgets('search remains interactive while friend lists are loading', (
    tester,
  ) async {
    final repository = _FriendsRepository()
      ..friendsGate = Completer<List<FriendProfile>>()
      ..searchResults.add(_friend('player-3', 'Umer Khan'));
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pump();

    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('friends-search-input'));
    await tester.tap(field);
    await tester.enterText(field, 'Umer');
    expect(tester.widget<TextField>(field).focusNode!.hasFocus, isTrue);
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();

    expect(repository.searchQueries, ['Umer']);
    expect(find.text('Umer Khan'), findsOneWidget);
    repository.friendsGate!.complete(const []);
    await tester.pumpAndSettle();
  });

  testWidgets('search accepts an @username and sends the normalized value', (
    tester,
  ) async {
    final repository = _FriendsRepository()
      ..searchResults.add(_friend('player-4', 'Umer Durrani'));
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('friends-search-input'));
    await tester.enterText(field, '@Umer');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();

    expect(repository.searchQueries, ['Umer']);
    expect(
      find.byKey(const Key('friend-search-result-player-4')),
      findsOneWidget,
    );
  });

  testWidgets('search shows existing relationship and request statuses', (
    tester,
  ) async {
    final friend = _friend('friend-1', 'Ali Friend');
    final sent = _friend('sent-1', 'Sara Pending');
    final incoming = _friend('incoming-1', 'Zara Request');
    final repository = _FriendsRepository()
      ..friends.add(friend)
      ..requests.addAll([
        FriendRequest(
          id: 'sent-request',
          profile: sent,
          isIncoming: false,
          createdAt: DateTime.utc(2026),
        ),
        FriendRequest(
          id: 'incoming-request',
          profile: incoming,
          isIncoming: true,
          createdAt: DateTime.utc(2026),
        ),
      ])
      ..searchResults.addAll([
        friend,
        sent,
        incoming,
        _friend('new', 'New Player'),
      ]);
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('friends-search-input')),
      'Player',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(Chip, 'Friends'), findsOneWidget);
    expect(find.widgetWithText(Chip, 'Request sent'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Accept'), findsOneWidget);
    expect(find.byTooltip('Send friend request'), findsOneWidget);
  });

  testWidgets('short queries and service failures have clear search states', (
    tester,
  ) async {
    final repository = _FriendsRepository()..searchFailure = true;
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    final field = find.byKey(const Key('friends-search-input'));
    await tester.enterText(field, 'Al');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();
    expect(find.text('Enter at least 3 characters to search.'), findsOneWidget);
    expect(repository.searchQueries, isEmpty);

    await tester.enterText(field, 'Ali');
    await tester.tap(find.widgetWithText(FilledButton, 'Search'));
    await tester.pumpAndSettle();
    expect(find.text('Friends service is offline.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('Friends shows the permanent PotIQ ID with a copy action', (
    tester,
  ) async {
    String? copied;
    final repository = _FriendsRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: FriendsScreen(
          repository: repository,
          onCopyPotIQId: (id) async {
            copied = id;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.identityLoads, 1);
    expect(find.textContaining('PIQ-SELF'), findsOneWidget);
    await tester.tap(find.byTooltip('Copy PotIQ ID'));
    await tester.pumpAndSettle();
    expect(find.text('PotIQ ID copied'), findsOneWidget);
    expect(copied, 'PIQ-SELF');
  });

  testWidgets('Profile displays and copies the server-assigned PotIQ ID', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final data = Map<String, dynamic>.from(call.arguments as Map);
          copied.add(data['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    final repository = _FriendsRepository();

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          account: const PlayerAccount(
            id: 'self',
            email: 'umer@example.test',
            displayName: 'Umer Durrani',
            username: 'umer',
          ),
          onSignOut: () async {},
          friendsRepository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(repository.identityLoads, 1);
    expect(find.text('PIQ-SELF'), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile-copy-potiq-id')));
    await tester.pumpAndSettle();
    expect(copied.last, 'PIQ-SELF');

    await tester.tap(find.byKey(const Key('profile-share-potiq-id')));
    await tester.pumpAndSettle();
    expect(copied.last, 'Find me on PotIQ: PIQ-SELF');
  });

  testWidgets('privacy selection rolls back when the save fails', (
    tester,
  ) async {
    final repository = _FriendsRepository()..failVisibilitySave = true;
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Privacy and blocked players'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Privacy controls'));
    await tester.pumpAndSettle();
    final dropdowns = find.byType(DropdownButton<VisibilityLevel>);
    expect(dropdowns, findsNWidgets(5));
    await tester.tap(dropdowns.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Private').last);
    await tester.pumpAndSettle();

    final resultsVisibility = tester.widget<DropdownButton<VisibilityLevel>>(
      dropdowns.first,
    );
    expect(resultsVisibility.value, VisibilityLevel.friends);
    expect(find.text('Could not save privacy settings.'), findsOneWidget);
  });

  testWidgets('activity section loads and displays persisted friend events', (
    tester,
  ) async {
    final repository = _FriendsRepository()
      ..activity.add(
        FriendActivityItem(
          id: 'activity-1',
          playerName: 'Umair Khan',
          gameMode: 'snooker_standard',
          completedAt: DateTime(2026, 12, 5),
        ),
      );
    await tester.pumpWidget(
      MaterialApp(home: FriendsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();

    expect(find.text('Umair Khan completed a match'), findsOneWidget);
    expect(find.textContaining('Standard Snooker'), findsOneWidget);
  });
}

class _FriendsRepository
    implements FriendsRepository, FriendsIdentityRepository {
  PlayerVisibility visibility = const PlayerVisibility();
  bool failVisibilitySave = false;
  bool searchFailure = false;
  var identityLoads = 0;
  Completer<List<FriendProfile>>? friendsGate;
  final searchQueries = <String>[];
  FriendProfile? currentProfile = FriendProfile(
    id: 'self',
    potiqId: 'PIQ-SELF',
    username: 'umer',
    displayName: 'Umer Durrani',
  );
  final friends = <FriendProfile>[];
  final requests = <FriendRequest>[];
  final searchResults = <FriendProfile>[];
  final sentUserIds = <String>[];
  final removedUserIds = <String>[];
  final responses = <String, bool>{};
  final activity = <FriendActivityItem>[];

  @override
  Future<List<FriendProfile>> searchPlayers(String query) async {
    searchQueries.add(query);
    if (searchFailure) {
      throw const FriendsServiceException('Friends service is offline.');
    }
    return searchResults;
  }

  @override
  Future<FriendProfile?> loadCurrentProfile() async {
    identityLoads++;
    return currentProfile;
  }

  @override
  Future<List<FriendProfile>> listFriends() async =>
      friendsGate?.future ?? friends;

  @override
  Future<List<FriendRequest>> listRequests({required bool incoming}) async =>
      requests.where((request) => request.isIncoming == incoming).toList();

  @override
  Future<void> sendRequest(String userId) async => sentUserIds.add(userId);

  @override
  Future<void> respondToRequest(
    String requestId, {
    required bool accept,
  }) async {
    responses[requestId] = accept;
    final request = requests.firstWhere((item) => item.id == requestId);
    requests.remove(request);
    if (accept) friends.add(request.profile);
  }

  @override
  Future<void> cancelRequest(String userId) async {}

  @override
  Future<void> removeFriend(String userId) async {
    removedUserIds.add(userId);
    friends.removeWhere((friend) => friend.id == userId);
  }

  @override
  Future<List<FriendProfile>> listBlockedPlayers() async => const [];

  @override
  Future<void> blockPlayer(String userId) async {}

  @override
  Future<void> unblockPlayer(String userId) async {}

  @override
  Future<PlayerVisibility> loadVisibility() async => visibility;

  @override
  Future<void> updateVisibility(PlayerVisibility value) async {
    if (failVisibilitySave) {
      throw const FriendsServiceException('Could not save privacy settings.');
    }
    visibility = value;
  }

  @override
  Future<List<FriendActivityItem>> listActivity({int limit = 50}) async =>
      activity.take(limit).toList();
}

FriendProfile _friend(String id, String displayName) => FriendProfile(
  id: id,
  potiqId: 'PIQ-${id.toUpperCase()}',
  username: id.replaceAll('-', '_'),
  displayName: displayName,
);
