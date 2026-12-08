import 'dart:async';

import 'package:cueiq_mobile/features/subscriptions/domain/subscription_rewards.dart';
import 'package:cueiq_mobile/features/subscriptions/presentation/subscription_rewards_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('shows loading state while trusted rewards data is pending', (
    tester,
  ) async {
    final repository = _DelayedRewardsRepository();
    await tester.pumpWidget(_app(repository));

    expect(find.byKey(const Key('rewards-loading')), findsOneWidget);
    expect(find.byKey(const Key('rewards-loading-message')), findsOneWidget);
    repository.snapshot.complete(_snapshot());
    repository.history.complete(
      const SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rewards-balance-AED')), findsOneWidget);
  });

  testWidgets('shows server wallet, referral, loyalty, and redemption data', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(),
      pages: [
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-1', 1500)],
          hasMore: false,
        ),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('AED 15.50'), findsOneWidget);
    expect(find.textContaining('Attributed 1 Dec 2026'), findsOneWidget);
    expect(find.text('Status: Subscribed'), findsOneWidget);
    expect(find.text('Reward: Available'), findsOneWidget);
    expect(find.text('6 completed paid month(s)'), findsOneWidget);
    expect(find.text('6-month milestone'), findsOneWidget);
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-transaction-credit-1')),
    );
    expect(find.text('AED 15.00'), findsNWidgets(2));
    await _scrollTo(tester, find.byKey(const Key('rewards-redemption-status')));
    expect(find.text('Credits are not redeemable yet.'), findsOneWidget);
    expect(find.byKey(const Key('rewards-redemption-status')), findsOneWidget);
    expect(find.text('Redeem'), findsNothing);
    expect(repository.snapshotCalls, 1);
    expect(repository.historyCalls, 1);
  });

  testWidgets('copies the authenticated player referral code and safe link', (
    tester,
  ) async {
    const referralUrl = 'https://www.potiq.ae/r/ABCD1234EF56';
    final copiedValues = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          final data = Map<String, dynamic>.from(call.arguments as Map);
          copiedValues.add(data['text'] as String);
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
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        referralCode: 'ABCD1234EF56',
        shareUrl: Uri.parse(referralUrl),
        referrals: const [],
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('ABCD1234EF56'), findsOneWidget);
    expect(
      find.text('No referral attributions are recorded yet.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('rewards-copy-referral-code')));
    await tester.pumpAndSettle();
    expect(copiedValues, ['ABCD1234EF56']);
    expect(find.text('Referral code copied'), findsOneWidget);

    ScaffoldMessenger.of(tester.element(find.byType(Scaffold)))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('rewards-copy-referral-link')));
    await tester.pumpAndSettle();
    expect(copiedValues, ['ABCD1234EF56', referralUrl]);
    expect(find.text('Referral link copied'), findsOneWidget);
  });

  testWidgets('eligible players can submit a referral code from Rewards', (
    tester,
  ) async {
    final repository = _AttributableRewardsRepository(
      snapshot: _snapshot(referrals: const []),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('rewards-enter-referral-code')),
      'abcdef123456',
    );
    await tester.tap(find.byKey(const Key('rewards-submit-referral-code')));
    await tester.pumpAndSettle();

    expect(repository.submittedCode, 'ABCDEF123456');
    expect(find.textContaining('Referral recorded.'), findsOneWidget);
  });

  testWidgets('does not copy a referral URL outside the PotIQ HTTPS domain', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        referralCode: 'ABCD1234EF56',
        shareUrl: Uri.parse('https://example.attacker.test/r/ABCD1234EF56'),
        referrals: const [],
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rewards-copy-referral-code')), findsOneWidget);
    expect(find.byKey(const Key('rewards-copy-referral-link')), findsNothing);
    expect(
      find.byKey(const Key('rewards-referral-link-unavailable')),
      findsOneWidget,
    );
  });

  testWidgets('shows empty wallet, pending, referral, and history states', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        wallet: const [],
        pendingBalances: const [],
        referrals: const [],
        history: const [],
        loyaltyProgress: const SubscriptionLoyaltyProgress(
          status: 'tracking',
          completedPaidMonths: 0,
          containsWeeklyPeriod: false,
          milestones: [],
        ),
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('No subscription credits yet.'), findsOneWidget);
    expect(find.text('No pending rewards.'), findsOneWidget);
    expect(
      find.text('No referral attributions are recorded yet.'),
      findsOneWidget,
    );
    await _scrollTo(tester, find.byKey(const Key('rewards-history-empty')));
    expect(find.text('No reward transactions recorded yet.'), findsOneWidget);
  });

  testWidgets('shows amounts separately from unconfigured pending rewards', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        pendingBalances: const [
          PendingSubscriptionRewardBalance(
            currency: 'PKR',
            pendingMinor: 2500,
            configurationPendingCount: 0,
          ),
          PendingSubscriptionRewardBalance(
            currency: 'AED',
            pendingMinor: 500,
            configurationPendingCount: 2,
          ),
        ],
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('PKR 25.00'), findsOneWidget);
    expect(find.text('AED 5.00'), findsOneWidget);
    expect(find.text('Awaiting configuration'), findsOneWidget);
    expect(find.text('2 reward item(s) await configuration.'), findsOneWidget);
    expect(
      find.text('Amount and currency have not been configured.'),
      findsNothing,
    );
  });

  testWidgets('loads transaction history using the returned cursor', (
    tester,
  ) async {
    final cursor = SubscriptionCreditHistoryCursor(
      createdAt: DateTime.utc(2026, 12, 6, 10),
      id: 'credit-1',
    );
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(),
      pages: [
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-1', 1500)],
          hasMore: true,
          nextCursor: cursor,
        ),
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-2', -200)],
          hasMore: false,
        ),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-transaction-credit-1')),
    );
    expect(
      find.byKey(const Key('rewards-transaction-credit-1')),
      findsOneWidget,
    );

    await _scrollTo(tester, find.byKey(const Key('rewards-load-more')));
    await tester.tap(find.byKey(const Key('rewards-load-more')));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-transaction-credit-2')),
    );
    expect(
      find.byKey(const Key('rewards-transaction-credit-2')),
      findsOneWidget,
    );
    expect(repository.cursors, [null, cursor]);
    expect(find.text('−AED 2.00'), findsOneWidget);
    expect(find.byKey(const Key('rewards-load-more')), findsNothing);
  });

  testWidgets('snapshot error offers retry and recovers', (tester) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
      failSnapshotOnce: true,
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'PotIQ could not load subscription rewards. Try again when connected.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('rewards-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('rewards-balance-AED')), findsOneWidget);
    expect(repository.snapshotCalls, 2);
  });

  testWidgets('history error can be retried without hiding wallet', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(),
      pages: [
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-1', 1500)],
          hasMore: false,
        ),
      ],
      failHistoryCall: 1,
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('rewards-balance-AED')), findsOneWidget);
    await _scrollTo(tester, find.byKey(const Key('rewards-history-retry')));
    expect(
      find.text(
        'PotIQ could not load subscription rewards. Try again when connected.',
      ),
      findsOneWidget,
    );
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-inline-retry-button')),
    );
    await tester.tap(find.byKey(const Key('rewards-inline-retry-button')));
    await tester.pumpAndSettle();
    expect(repository.historyCalls, 2);
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-transaction-credit-1')),
    );
    expect(
      find.byKey(const Key('rewards-transaction-credit-1')),
      findsOneWidget,
    );
    expect(repository.snapshotCalls, 1);
  });

  testWidgets('a later history page retries with its original cursor', (
    tester,
  ) async {
    final cursor = SubscriptionCreditHistoryCursor(
      createdAt: DateTime.utc(2026, 12, 6, 10),
      id: 'credit-1',
    );
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(),
      pages: [
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-1', 1500)],
          hasMore: true,
          nextCursor: cursor,
        ),
        SubscriptionCreditHistoryPage(
          transactions: [_transaction('credit-2', 400)],
          hasMore: false,
        ),
      ],
      failHistoryCall: 2,
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.byKey(const Key('rewards-load-more')));
    await tester.tap(find.byKey(const Key('rewards-load-more')));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-inline-retry-button')),
    );
    await tester.tap(find.byKey(const Key('rewards-inline-retry-button')));
    await tester.pumpAndSettle();
    await _scrollTo(
      tester,
      find.byKey(const Key('rewards-transaction-credit-2')),
    );

    expect(repository.cursors, [null, cursor, cursor]);
    expect(
      find.byKey(const Key('rewards-transaction-credit-1')),
      findsOneWidget,
    );
    expect(
      find.byKey(const Key('rewards-transaction-credit-2')),
      findsOneWidget,
    );
  });

  testWidgets('unknown weekly loyalty policy stays explicitly unknown', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        loyaltyProgress: const SubscriptionLoyaltyProgress(
          status: 'weekly_period_policy_pending',
          completedPaidMonths: null,
          containsWeeklyPeriod: true,
          milestones: [
            SubscriptionLoyaltyMilestone(
              months: 3,
              monthsRemaining: null,
              status: 'policy_pending',
            ),
          ],
        ),
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Weekly Period Policy Pending'), findsOneWidget);
    expect(
      find.textContaining('includes a weekly subscription period'),
      findsOneWidget,
    );
    expect(find.text('Progress details are not available.'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('does not offer redemption even when service reports available', (
    tester,
  ) async {
    final repository = _FakeRewardsRepository(
      snapshot: _snapshot(
        redemptionAvailable: true,
        redemptionMessage: 'Available through a supported store flow.',
      ),
      pages: const [
        SubscriptionCreditHistoryPage(transactions: [], hasMore: false),
      ],
    );
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await _scrollTo(tester, find.byKey(const Key('rewards-redemption-status')));
    expect(
      find.text('Rewards service reports redemption availability'),
      findsOneWidget,
    );
    expect(
      find.text('Available through a supported store flow.'),
      findsOneWidget,
    );
    expect(find.textContaining('This screen is read-only'), findsOneWidget);
    expect(find.text('Redeem'), findsNothing);
  });
}

Widget _app(SubscriptionRewardsRepository repository) => MaterialApp(
  theme: ThemeData.dark(),
  home: SubscriptionRewardsScreen(repository: repository),
);

Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final screenHeight =
      tester.view.physicalSize.height / tester.view.devicePixelRatio;
  for (var attempt = 0; attempt < 20; attempt++) {
    if (finder.evaluate().isNotEmpty) {
      final bounds = tester.getRect(finder);
      if (bounds.top >= 0 && bounds.bottom <= screenHeight) return;
      final direction = bounds.top < 0 ? 300.0 : -300.0;
      await tester.drag(find.byType(ListView).first, Offset(0, direction));
    } else {
      await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    }
    await tester.pumpAndSettle();
  }
  expect(finder, findsOneWidget);
}

SubscriptionRewardsSnapshot _snapshot({
  List<SubscriptionCreditBalance> wallet = const [
    SubscriptionCreditBalance(
      currency: 'AED',
      availableMinor: 1550,
      redeemedMinor: 300,
    ),
  ],
  List<PendingSubscriptionRewardBalance> pendingBalances = const [
    PendingSubscriptionRewardBalance(
      currency: 'AED',
      pendingMinor: 1500,
      configurationPendingCount: 0,
    ),
  ],
  List<SubscriptionReferralSummary>? referrals,
  List<SubscriptionCreditTransaction> history = const [],
  SubscriptionLoyaltyProgress loyaltyProgress =
      const SubscriptionLoyaltyProgress(
        status: 'tracking',
        completedPaidMonths: 6,
        containsWeeklyPeriod: false,
        milestones: [
          SubscriptionLoyaltyMilestone(
            months: 6,
            monthsRemaining: 0,
            status: 'eligible_for_processing',
          ),
        ],
      ),
  bool redemptionAvailable = false,
  String redemptionMessage = 'Credits are not redeemable yet.',
  String? referralCode,
  Uri? shareUrl,
}) => SubscriptionRewardsSnapshot(
  wallet: wallet,
  pendingBalances: pendingBalances,
  referrals:
      referrals ??
      [
        SubscriptionReferralSummary(
          status: 'subscribed',
          attributedAt: DateTime.utc(2026, 12, 1),
          rewardStatus: 'available',
          rewardCurrency: 'AED',
          rewardMinor: 1500,
        ),
      ],
  history: history,
  historyHasMore: false,
  loyaltyProgress: loyaltyProgress,
  redemptionAvailable: redemptionAvailable,
  redemptionMessage: redemptionMessage,
  referralCode: referralCode,
  shareUrl: shareUrl,
  market: 'UAE',
);

SubscriptionCreditTransaction _transaction(String id, int amountMinor) =>
    SubscriptionCreditTransaction(
      id: id,
      currency: 'AED',
      amountMinor: amountMinor,
      type: amountMinor < 0 ? 'adjustment' : 'referral_credit',
      description: amountMinor < 0 ? 'Credit adjustment' : 'Referral reward',
      createdAt: DateTime.utc(2026, 12, 6, 10),
    );

class _FakeRewardsRepository implements SubscriptionRewardsRepository {
  _FakeRewardsRepository({
    required this.snapshot,
    required this.pages,
    this.failSnapshotOnce = false,
    this.failHistoryCall,
  });

  final SubscriptionRewardsSnapshot snapshot;
  final List<SubscriptionCreditHistoryPage> pages;
  bool failSnapshotOnce;
  final int? failHistoryCall;
  int snapshotCalls = 0;
  int historyCalls = 0;
  int _successfulHistoryCalls = 0;
  final List<SubscriptionCreditHistoryCursor?> cursors = [];

  @override
  Future<SubscriptionRewardsSnapshot> loadSnapshot() async {
    snapshotCalls++;
    if (failSnapshotOnce) {
      failSnapshotOnce = false;
      throw StateError('snapshot endpoint unavailable');
    }
    return snapshot;
  }

  @override
  Future<SubscriptionCreditHistoryPage> loadHistory({
    SubscriptionCreditHistoryCursor? before,
    int pageSize = 50,
  }) async {
    historyCalls++;
    cursors.add(before);
    if (historyCalls == failHistoryCall) {
      throw StateError('history endpoint unavailable');
    }
    if (pages.isEmpty) {
      return const SubscriptionCreditHistoryPage(
        transactions: [],
        hasMore: false,
      );
    }
    final index = _successfulHistoryCalls.clamp(0, pages.length - 1);
    _successfulHistoryCalls++;
    return pages[index];
  }
}

class _AttributableRewardsRepository extends _FakeRewardsRepository
    implements ReferralCodeAttributionRepository {
  _AttributableRewardsRepository({
    required super.snapshot,
    required super.pages,
  });

  String? submittedCode;

  @override
  Future<ReferralCodeResult> attributeReferralCode(String code) async {
    submittedCode = code;
    return ReferralCodeResult.attributed;
  }
}

class _DelayedRewardsRepository implements SubscriptionRewardsRepository {
  final snapshot = Completer<SubscriptionRewardsSnapshot>();
  final history = Completer<SubscriptionCreditHistoryPage>();

  @override
  Future<SubscriptionRewardsSnapshot> loadSnapshot() => snapshot.future;

  @override
  Future<SubscriptionCreditHistoryPage> loadHistory({
    SubscriptionCreditHistoryCursor? before,
    int pageSize = 50,
  }) => history.future;
}
