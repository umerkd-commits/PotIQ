import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/friends/friends_repository.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/subscription_rewards.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('the five player tabs open their own screens', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final friendsRepository = _FakeFriendsRepository();
    final rewardsRepository = _FakeSubscriptionRewardsRepository();
    final authRepository = FakeAuthRepository();
    await tester.pumpWidget(
      PotiqApp(
        authRepository: authRepository,
        friendsRepository: friendsRepository,
        subscriptionRewardsRepository: rewardsRepository,
      ),
    );
    await tester.enterText(find.byKey(SignInScreen.emailKey), 'alex@potiq.app');
    await tester.enterText(find.byKey(SignInScreen.passwordKey), 'longenough');
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await tester.pumpAndSettle();

    expect(find.text('Start a Match'), findsOneWidget);
    expect(find.text('Hello, Alex Player'), findsOneWidget);

    await _openTab(tester, 'Play');
    expect(find.text('Choose a game mode'), findsOneWidget);
    for (final mode in const [
      'Standard Snooker',
      'Doubles Snooker',
      'Century',
      'Team Century',
      'Shootout',
      'Points Mode',
    ]) {
      expect(find.text(mode), findsOneWidget);
    }
    expect(find.text('American Pool'), findsNothing);
    expect(find.text('Shared Multiplayer'), findsNothing);
    expect(find.text('Doubles Snooker V1'), findsNothing);
    expect(find.text('Doubles Snooker V2'), findsNothing);
    await tester.tap(find.byKey(PlayScreen.startPointsKey));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Points Mode with PotIQ Premium.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _openTab(tester, 'Statistics');
    expect(
      find.text('Basic Standard Snooker and Doubles statistics'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Unlock Statistics and Rankings with PotIQ Premium.'),
      findsNothing,
    );
    expect(find.text('View Rankings'), findsNothing);

    await _openTab(tester, 'Friends');
    expect(find.text('Premium is not configured'), findsOneWidget);
    expect(
      find.text('Unlock Friends and Community with PotIQ Premium.'),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _openTab(tester, 'Profile');
    expect(find.text('Alex Player'), findsWidgets);
    expect(find.text('alex@potiq.app'), findsOneWidget);
    expect(find.byKey(const Key('profile-featured-badge')), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile-edit')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('profile-edit-display-name')),
      'Alex Durrani',
    );
    await tester.enterText(
      find.byKey(const Key('profile-edit-username')),
      'alex_durrani',
    );
    await tester.tap(find.byKey(const Key('profile-edit-save')));
    await tester.pumpAndSettle();
    expect(authRepository.currentAccount?.displayName, 'Alex Durrani');
    expect(authRepository.currentAccount?.username, 'alex_durrani');
    expect(find.text('Alex Durrani'), findsWidgets);
    expect(find.text('@alex_durrani'), findsOneWidget);
    await tester.tap(find.byKey(const Key('profile-privacy')));
    await tester.pumpAndSettle();
    expect(find.text('Privacy controls'), findsOneWidget);
    expect(find.text('Match results'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<VisibilityLevel>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Private').last);
    await tester.pumpAndSettle();
    expect(friendsRepository.visibility.profile, VisibilityLevel.private);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('profile-achievements')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('profile-achievements')));
    await tester.pumpAndSettle();
    expect(find.text('Achievements'), findsOneWidget);
    expect(find.text('Earned badges'), findsOneWidget);
    expect(find.text('Your collection'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.byKey(const Key('profile-subscription-rewards')),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('profile-subscription-rewards')));
    await tester.pumpAndSettle();
    expect(find.text('Subscription rewards'), findsOneWidget);
    expect(find.text('Credit wallet'), findsOneWidget);
    expect(find.text('No subscription credits yet.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _openTab(tester, 'Home');
    expect(find.text('Start a Match'), findsOneWidget);
    expect(find.text('Snooker ranking eligibility'), findsNothing);
    await tester.tap(find.text('Start a Match'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a game mode'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Choose a game mode'), findsOneWidget);
    await _openTab(tester, 'Play');
    expect(tester.takeException(), isNull);
  });
}

class _FakeFriendsRepository implements FriendsRepository {
  PlayerVisibility visibility = const PlayerVisibility();
  @override
  Future<void> blockPlayer(String userId) async {}
  @override
  Future<void> cancelRequest(String userId) async {}
  @override
  Future<List<FriendProfile>> listBlockedPlayers() async => const [];
  @override
  Future<List<FriendProfile>> listFriends() async => const [
    FriendProfile(
      id: 'friend-1',
      potiqId: 'POTIQ-ABC123',
      username: 'umerkhan',
      displayName: 'Umer Khan',
    ),
  ];
  @override
  Future<List<FriendRequest>> listRequests({required bool incoming}) async =>
      const [];
  @override
  Future<PlayerVisibility> loadVisibility() async => visibility;
  @override
  Future<void> removeFriend(String userId) async {}
  @override
  Future<void> respondToRequest(
    String requestId, {
    required bool accept,
  }) async {}
  @override
  Future<List<FriendProfile>> searchPlayers(String query) async => const [];
  @override
  Future<void> sendRequest(String userId) async {}
  @override
  Future<void> unblockPlayer(String userId) async {}
  @override
  Future<void> updateVisibility(PlayerVisibility visibility) async {
    this.visibility = visibility;
  }

  @override
  Future<List<FriendActivityItem>> listActivity({int limit = 50}) async =>
      const [];
}

class _FakeSubscriptionRewardsRepository
    implements SubscriptionRewardsRepository {
  @override
  Future<SubscriptionRewardsSnapshot> loadSnapshot() async =>
      const SubscriptionRewardsSnapshot(
        wallet: [],
        pendingBalances: [],
        referrals: [],
        history: [],
        historyHasMore: false,
        loyaltyProgress: SubscriptionLoyaltyProgress(
          status: 'not_configured',
          completedPaidMonths: null,
          containsWeeklyPeriod: false,
          milestones: [],
        ),
        redemptionAvailable: false,
        redemptionMessage: 'Redemption is not configured.',
      );

  @override
  Future<SubscriptionCreditHistoryPage> loadHistory({
    SubscriptionCreditHistoryCursor? before,
    int pageSize = 50,
  }) async =>
      const SubscriptionCreditHistoryPage(transactions: [], hasMore: false);
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}
