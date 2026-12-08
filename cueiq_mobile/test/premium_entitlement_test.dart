import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/player_profile/profile_screen.dart';
import 'package:cueiq_mobile/features/home/home_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/shell/player_shell.dart';

import 'support/fake_auth_repository.dart';

import 'package:cueiq_mobile/features/subscriptions/premium_screen.dart';
import 'package:cueiq_mobile/features/subscriptions/data/free_trial_repository.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CatalogRepository implements PremiumSubscriptionRepository {
  _CatalogRepository({
    this.entitlement = const PremiumEntitlement.unverified(),
    this.loadThrows = false,
    this.purchaseThrows = false,
    this.restoreThrows = false,
    this.manageThrows = false,
  });

  int purchases = 0;
  int productLoads = 0;
  int restores = 0;
  int managementRequests = 0;
  String? purchasedId;
  PremiumEntitlement entitlement;
  bool loadThrows;
  bool purchaseThrows;
  bool restoreThrows;
  bool manageThrows;

  @override
  Future<List<PremiumProduct>> loadProducts() async {
    productLoads++;
    if (loadThrows) throw StateError('catalog unavailable');
    return const [
      PremiumProduct(
        id: 'week',
        localizedPrice: 'TEST_WEEKLY_LOCALIZED_PRICE',
        currencyCode: 'TEST',
        billingPeriod: PremiumBillingPeriod.weekly,
        store: PremiumStore.apple,
        renewalDisclosure: 'Renews weekly at the displayed store price.',
        cancellationInstructions: 'Cancel in your store account settings.',
      ),
      PremiumProduct(
        id: 'month',
        localizedPrice: 'TEST_MONTHLY_LOCALIZED_PRICE',
        currencyCode: 'TEST',
        billingPeriod: PremiumBillingPeriod.monthly,
        store: PremiumStore.apple,
        renewalDisclosure: 'Renews monthly at the displayed store price.',
        cancellationInstructions: 'Cancel in your store account settings.',
        trialDurationDays: 14,
        trialEligible: true,
      ),
      PremiumProduct(
        id: 'year',
        localizedPrice: 'TEST_ANNUAL_LOCALIZED_PRICE',
        currencyCode: 'TEST',
        billingPeriod: PremiumBillingPeriod.annual,
        store: PremiumStore.apple,
        renewalDisclosure: 'Renews annually at the displayed store price.',
        cancellationInstructions: 'Cancel in your store account settings.',
        trialDurationDays: 14,
        trialEligible: false,
      ),
      PremiumProduct(
        id: 'incomplete',
        localizedPrice: 'TEST_INCOMPLETE_LOCALIZED_PRICE',
        currencyCode: 'TEST',
        billingPeriod: PremiumBillingPeriod.monthly,
        store: PremiumStore.apple,
        renewalDisclosure: '',
        cancellationInstructions: 'Cancel in your store account settings.',
      ),
    ];
  }

  @override
  Future<PremiumEntitlement> refreshEntitlement() async {
    return entitlement;
  }

  @override
  Future<void> purchase(String productId) async {
    purchases++;
    purchasedId = productId;
    if (purchaseThrows) throw StateError('store unavailable');
  }

  @override
  Future<void> restorePurchases() async {
    restores++;
    if (restoreThrows) throw StateError('restore unavailable');
  }

  @override
  Future<void> manageSubscription() async {
    managementRequests++;
    if (manageThrows) throw StateError('management unavailable');
  }
}

void main() {
  const repository = UnavailablePremiumSubscriptionRepository();

  test('unconfigured store catalog exposes no products or trial', () async {
    expect(await repository.loadProducts(), isEmpty);
    expect(
      (await repository.refreshEntitlement()).access,
      PremiumAccess.unavailable,
    );
    expect((await repository.refreshEntitlement()).hasPremiumAccess, isFalse);
  });

  test(
    'purchase completion cannot be simulated while billing is unconfigured',
    () async {
      await expectLater(
        repository.purchase('a-client-chosen-product-id'),
        throwsA(isA<PremiumBillingUnavailableException>()),
      );
      expect((await repository.refreshEntitlement()).hasPremiumAccess, isFalse);
    },
  );

  test('restore cannot grant access without trusted verification', () async {
    await expectLater(
      repository.restorePurchases(),
      throwsA(isA<PremiumBillingUnavailableException>()),
    );
    expect((await repository.refreshEntitlement()).hasPremiumAccess, isFalse);
  });

  test('unverified entitlement state never grants access', () {
    const entitlement = PremiumEntitlement.unverified();
    expect(entitlement.access, PremiumAccess.unverified);
    expect(entitlement.hasPremiumAccess, isFalse);
  });

  test('native introductory offer metadata is never offered', () {
    PremiumProduct offer(PremiumStore store, int days) => PremiumProduct(
      id: 'plan',
      localizedPrice: 'TEST_PRICE',
      currencyCode: 'TEST',
      billingPeriod: PremiumBillingPeriod.monthly,
      store: store,
      renewalDisclosure: 'Store renewal disclosure.',
      cancellationInstructions: 'Cancel in store settings.',
      trialDurationDays: days,
      trialEligible: true,
    );

    expect(offer(PremiumStore.apple, 14).offersApprovedTrial, isFalse);
    expect(offer(PremiumStore.apple, 10).offersApprovedTrial, isFalse);
    expect(offer(PremiumStore.google, 10).offersApprovedTrial, isFalse);
    expect(offer(PremiumStore.google, 14).offersApprovedTrial, isFalse);
  });

  test(
    'trusted trial start timestamp is retained for countdown and context',
    () {
      final start = PremiumEntitlement.fromTrustedService({
        'state': 'trialing',
        'active': true,
        'trial_started_at': '2026-12-01T00:00:00Z',
        'expires_at': '2026-12-15T00:00:00Z',
      });
      expect(start.trialStartedAt, DateTime.utc(2026, 12, 1));
    },
  );

  test(
    'server entitlement status maps fail-closed and retains renewal data',
    () {
      final active = PremiumEntitlement.fromTrustedService({
        'state': 'trialing',
        'active': true,
        'plan': 'monthly-product',
        'expires_at': '2026-12-20T12:00:00Z',
        'will_renew': true,
      });
      expect(active.access, PremiumAccess.activeTrial);
      expect(active.hasPremiumAccess, isTrue);
      expect(active.willRenew, isTrue);
      expect(active.planId, 'monthly-product');

      final grace = PremiumEntitlement.fromTrustedService({
        'state': 'grace_period',
        'active': true,
        'expires_at': '2026-12-10T12:00:00Z',
      });
      expect(grace.access, PremiumAccess.activeGracePeriod);
      expect(grace.hasPremiumAccess, isTrue);

      final retry = PremiumEntitlement.fromTrustedService({
        'state': 'billing_retry',
        'active': false,
      });
      expect(retry.access, PremiumAccess.billingRetry);
      expect(retry.hasPremiumAccess, isFalse);

      final refunded = PremiumEntitlement.fromTrustedService({
        'state': 'refunded',
        'active': false,
      });
      expect(refunded.access, PremiumAccess.refunded);
      expect(refunded.hasPremiumAccess, isFalse);

      final noEntitlement = PremiumEntitlement.fromTrustedService({
        'state': 'none',
        'active': false,
      });
      expect(noEntitlement.access, PremiumAccess.none);
      expect(noEntitlement.hasPremiumAccess, isFalse);

      final inconsistent = PremiumEntitlement.fromTrustedService({
        'state': 'active',
        'active': false,
      });
      expect(inconsistent.access, PremiumAccess.expired);
      expect(inconsistent.hasPremiumAccess, isFalse);
    },
  );

  testWidgets('profile shows the truthful Premium unavailable state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          onSignOut: () async {},
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('profile-premium')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -700));
    await tester.pumpAndSettle();

    expect(find.text('PotIQ Premium'), findsWidgets);
    expect(find.text('Premium is not configured'), findsOneWidget);
    expect(find.textContaining('Store products'), findsOneWidget);
    expect(find.textContaining('No price, trial, or purchase'), findsOneWidget);
    expect(find.textContaining('per month'), findsNothing);
    expect(find.text('Start free trial'), findsNothing);
  });

  testWidgets('verified trial countdown appears on Home and Profile', (
    tester,
  ) async {
    final expiry = DateTime.now().add(const Duration(hours: 30));
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          matches: MemoryMatchRepository(),
          premiumTrialExpiresAt: expiry,
        ),
      ),
    );
    expect(find.text('Premium trial · 2 days left'), findsOneWidget);

    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          onSignOut: () async {},
          premiumTrialExpiresAt: expiry,
        ),
      ),
    );
    expect(
      find.textContaining('Premium trial · 2 days remaining'),
      findsOneWidget,
    );
  });

  testWidgets('registration lands in the app without a Premium paywall', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final account = const PlayerAccount(
      id: 'new-player',
      email: 'player@example.test',
      displayName: 'Player One',
      username: 'playerone',
    );
    final auth = FakeAuthRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerShell(
          account: account,
          repository: auth,
          matches: MemoryMatchRepository(),
          doubles: MemoryDoublesRepository(),
          premiumRepository: _CatalogRepository(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Start a Match'), findsOneWidget);
    expect(find.text('Choose how to play'), findsNothing);
    expect(find.byKey(const Key('premium-continue-free')), findsNothing);
  });

  testWidgets(
    'new account gets a one-time Free or complimentary trial choice',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final repository = _CatalogRepository(
        entitlement: PremiumEntitlement.fromTrustedService({
          'state': 'none',
          'active': false,
        }),
      );
      var claims = 0;
      final now = DateTime.now().toUtc();
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerShell(
            account: const PlayerAccount(
              id: 'trial-choice-player',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            repository: FakeAuthRepository(),
            matches: MemoryMatchRepository(),
            doubles: MemoryDoublesRepository(),
            premiumRepository: repository,
            claimAccountTrial: () async {
              claims++;
              repository.entitlement = PremiumEntitlement.fromTrustedService({
                'state': 'trialing',
                'active': true,
                'plan': 'complimentary_account_trial',
                'trial_started_at': now.toIso8601String(),
                'expires_at': now
                    .add(const Duration(days: 21))
                    .toIso8601String(),
                'will_renew': false,
              });
              return FreeTrialClaim(
                status: FreeTrialClaimStatus.started,
                active: true,
                trialDays: 21,
                startedAt: now,
                expiresAt: now.add(const Duration(days: 21)),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(PremiumScreen), findsOneWidget);
      expect(find.byKey(const Key('premium-continue-free')), findsOneWidget);
      expect(
        find.byKey(const Key('premium-claim-account-trial')),
        findsOneWidget,
      );
      expect(
        claims,
        0,
        reason: 'the offer screen must not claim automatically',
      );
      expect(
        repository.productLoads,
        0,
        reason: 'onboarding must not open billing',
      );
      expect(repository.purchases, 0);

      await tester.tap(find.byKey(const Key('premium-continue-free')));
      await tester.pumpAndSettle();
      expect(find.text('Start a Match'), findsOneWidget);
      expect(claims, 0);
    },
  );

  testWidgets('trial reminder is dismissible and account scoped', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final started = DateTime.now().toUtc().subtract(
      const Duration(days: 7, hours: 1),
    );
    final expiry = started.add(const Duration(days: 14));
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerShell(
          account: const PlayerAccount(
            id: 'trial-reminder-player',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          repository: FakeAuthRepository(),
          matches: MemoryMatchRepository(),
          doubles: MemoryDoublesRepository(),
          premiumRepository: _CatalogRepository(
            entitlement: PremiumEntitlement.fromTrustedService({
              'state': 'trialing',
              'active': true,
              'plan': 'complimentary_account_trial',
              'trial_started_at': started.toIso8601String(),
              'expires_at': expiry.toIso8601String(),
              'will_renew': false,
            }),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.textContaining('7 days into your 14-day'), findsOneWidget);
    await tester.tap(find.byKey(const Key('trial-reminder-dismiss')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('7 days into your 14-day'), findsNothing);
    final preferences = await SharedPreferences.getInstance();
    expect(
      preferences.getKeys(),
      contains(
        startsWith('potiq.account.trial-reminder-player.trial-reminder.'),
      ),
    );
  });

  testWidgets(
    'expired complimentary trial opens a dismissible conversion screen',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final started = DateTime.now().toUtc().subtract(const Duration(days: 15));
      final expiry = started.add(const Duration(days: 14));
      final repository = _CatalogRepository(
        entitlement: PremiumEntitlement.fromTrustedService({
          'state': 'expired',
          'active': false,
          'plan': 'complimentary_account_trial',
          'trial_started_at': started.toIso8601String(),
          'expires_at': expiry.toIso8601String(),
          'will_renew': false,
        }),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: PlayerShell(
            account: const PlayerAccount(
              id: 'expired-trial-player',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            repository: FakeAuthRepository(),
            matches: MemoryMatchRepository(),
            doubles: MemoryDoublesRepository(),
            premiumRepository: repository,
            claimAccountTrial: () async =>
                throw StateError('must not re-claim'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your Premium trial has ended'), findsOneWidget);
      expect(find.text('Continue Free'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.byKey(const Key('premium-plan-annual')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('premium-plan-annual')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const Key('premium-plan-annual')),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
      expect(repository.productLoads, 1);
      expect(
        find.byKey(const Key('premium-claim-account-trial')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'catalog displays plans and only the store-approved trial duration',
    (tester) async {
      final repository = _CatalogRepository();
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('premium-plan-weekly')));
      await tester.pumpAndSettle();

      expect(find.text('Weekly'), findsOneWidget);
      expect(
        find.textContaining('TEST_WEEKLY_LOCALIZED_PRICE'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.byKey(const Key('premium-plan-monthly')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(find.text('Monthly'), findsOneWidget);
      expect(
        find.textContaining('TEST_MONTHLY_LOCALIZED_PRICE'),
        findsOneWidget,
      );
      expect(find.textContaining('trial, then'), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('premium-plan-annual')));
      await tester.pumpAndSettle();
      expect(find.text('Annually'), findsOneWidget);
      expect(
        find.text('TEST_ANNUAL_LOCALIZED_PRICE · Annually'),
        findsOneWidget,
      );
      expect(find.textContaining('today no charge'), findsNothing);
      expect(
        find.descendant(
          of: find.byKey(const Key('premium-plan-annual')),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('premium-plan-annual')),
          matching: find.byIcon(Icons.radio_button_checked),
        ),
        findsOneWidget,
      );
      expect(repository.purchases, 0);
    },
  );

  testWidgets('feature entry opens a contextual Premium screen', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PremiumScreen(
          repository: repository,
          requiredFeature: PremiumFeature.points,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Points Mode with PotIQ Premium.'), findsOneWidget);
  });

  testWidgets(
    'paid plan has immediate billing disclosure and awaits server access',
    (tester) async {
      final repository = _CatalogRepository();
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('premium-plan-monthly')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-plan-monthly')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();

      expect(find.textContaining('First charge expected today'), findsOneWidget);
      expect(find.textContaining('No charge today.'), findsNothing);
      expect(
        find.textContaining('TEST_MONTHLY_LOCALIZED_PRICE per monthly'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'auto-renews at TEST_MONTHLY_LOCALIZED_PRICE per monthly',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('unless cancelled'), findsOneWidget);
      expect(find.textContaining('Renews monthly'), findsOneWidget);
      expect(find.textContaining('Cancel in your store'), findsOneWidget);
      expect(find.textContaining('free trial'), findsNothing);
      final continueButton = tester.widget<FilledButton>(
        find.byKey(const Key('premium-purchase')),
      );
      expect(continueButton.onPressed, isNull);
      expect(repository.purchases, 0);

      await tester.tap(find.byKey(const Key('premium-accept-terms')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-purchase')));
      await tester.pumpAndSettle();

      expect(repository.purchasedId, 'month');
      expect(repository.purchases, 1);
      expect(
        find.textContaining('awaiting trusted verification'),
        findsOneWidget,
      );
      expect(find.text('Premium is active'), findsNothing);
    },
  );

  testWidgets(
    'paid store plans remain available during a complimentary trial',
    (tester) async {
      final started = DateTime.now().toUtc();
      final repository = _CatalogRepository(
        entitlement: PremiumEntitlement.fromTrustedService({
          'state': 'trialing',
          'active': true,
          'plan': 'complimentary_account_trial',
          'trial_started_at': started.toIso8601String(),
          'expires_at': started.add(const Duration(days: 14)).toIso8601String(),
          'will_renew': false,
        }),
      );
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Store introductory trials'), findsNothing);
      await tester.scrollUntilVisible(
        find.byKey(const Key('premium-plan-monthly')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('premium-plan-monthly')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('premium-accept-terms')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('premium-accept-terms')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('premium-purchase')),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      final purchase = tester.widget<FilledButton>(
        find.byKey(const Key('premium-purchase')),
      );
      expect(purchase.onPressed, isNotNull);
      expect(find.text('Continue with Monthly plan'), findsOneWidget);
      expect(find.textContaining('trial, then'), findsNothing);
      await tester.tap(find.byKey(const Key('premium-purchase')));
      await tester.pumpAndSettle();
      expect(repository.purchases, 1);
    },
  );

  testWidgets(
    'native purchase errors report no access and do not change status',
    (tester) async {
      final repository = _CatalogRepository(purchaseThrows: true);
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('premium-plan-monthly')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-plan-monthly')));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-accept-terms')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('premium-purchase')));
      await tester.tap(find.byKey(const Key('premium-purchase')));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Purchase could not be completed. No Premium access was granted.',
        ),
        findsOneWidget,
      );
      expect(find.text('Premium is active'), findsNothing);
      expect(repository.purchases, 1);
    },
  );

  testWidgets(
    'restore and manage actions use repository without auto-purchase',
    (tester) async {
      final repository = _CatalogRepository();
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('premium-restore')));
      await tester.pumpAndSettle();
      expect(repository.restores, 1);
      expect(repository.purchases, 0);

      await tester.drag(find.byType(ListView), const Offset(0, -900));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-manage')));
      await tester.pumpAndSettle();
      expect(repository.managementRequests, 1);
      expect(repository.purchases, 0);
    },
  );

  testWidgets(
    'paid plan states first charge, recurring price, frequency and cancellation',
    (tester) async {
      final repository = _CatalogRepository();
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, -700));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('premium-plan-annual')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('premium-plan-annual')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.textContaining('First charge expected today:'),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          'First charge expected today: TEST_ANNUAL_LOCALIZED_PRICE per annually',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'auto-renews at TEST_ANNUAL_LOCALIZED_PRICE per annually',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Renews annually'), findsOneWidget);
      expect(find.textContaining('Cancel in your store'), findsOneWidget);
      expect(find.text('Continue with Annually plan'), findsOneWidget);
      expect(find.textContaining('14-day free trial'), findsNothing);
    },
  );

  testWidgets(
    'verified entitlement status shows access expiry and renewal state',
    (tester) async {
      final repository = _CatalogRepository(
        entitlement: PremiumEntitlement.fromTrustedService({
          'state': 'active',
          'active': true,
          'plan': 'monthly',
          'expires_at': '2026-12-20T12:00:00Z',
          'will_renew': false,
        }),
      );
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Premium is active'), findsOneWidget);
      expect(
        find.text('Your verified Premium subscription is active.'),
        findsOneWidget,
      );
      expect(find.textContaining('Plan: monthly'), findsOneWidget);
      expect(find.textContaining('Access through'), findsOneWidget);
      expect(
        find.text('Store reports that this subscription will not renew.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'status load error explains no access and keeps restore and retry available',
    (tester) async {
      final repository = _CatalogRepository(loadThrows: true);
      await tester.pumpWidget(
        MaterialApp(home: PremiumScreen(repository: repository)),
      );
      await tester.pumpAndSettle();

      expect(find.text('Premium status unavailable'), findsOneWidget);
      expect(
        find.textContaining('No Premium access has been granted'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('premium-restore')), findsOneWidget);
      expect(find.byKey(const Key('premium-manage')), findsOneWidget);
      expect(find.byKey(const Key('premium-retry')), findsOneWidget);
      expect(find.byKey(const Key('premium-purchase')), findsNothing);
    },
  );

  testWidgets('restore and manage errors do not grant access or purchase', (
    tester,
  ) async {
    final repository = _CatalogRepository(
      restoreThrows: true,
      manageThrows: true,
    );
    await tester.pumpWidget(
      MaterialApp(home: PremiumScreen(repository: repository)),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('premium-restore')));
    await tester.pumpAndSettle();
    expect(
      find.text('Store billing is not available. No entitlement was changed.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -900));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('premium-manage')));
    await tester.pumpAndSettle();

    expect(repository.purchases, 0);
    expect(repository.restores, 1);
    expect(repository.managementRequests, 1);
    expect(find.text('Premium is active'), findsNothing);
    expect(
      find.text('Store billing is not available. No entitlement was changed.'),
      findsOneWidget,
    );
  });

  testWidgets('complimentary account trial is explicit and server verified', (
    tester,
  ) async {
    final repository = _CatalogRepository(
      entitlement: PremiumEntitlement.fromTrustedService({
        'state': 'none',
        'active': false,
      }),
    );
    var claims = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: PremiumScreen(
          repository: repository,
          claimAccountTrial: () async {
            claims++;
            final started = DateTime.now().toUtc();
            final expires = started.add(const Duration(days: 14));
            repository.entitlement = PremiumEntitlement.fromTrustedService({
              'state': 'trialing',
              'active': true,
              'plan': 'complimentary_account_trial',
              'trial_started_at': started.toIso8601String(),
              'expires_at': expires.toIso8601String(),
              'will_renew': false,
            });
            return FreeTrialClaim(
              status: FreeTrialClaimStatus.started,
              active: true,
              trialDays: 14,
              startedAt: started,
              expiresAt: expires,
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(claims, 0, reason: 'opening the screen must never claim a trial');
    expect(
      find.byKey(const Key('premium-claim-account-trial')),
      findsOneWidget,
    );
    expect(find.textContaining('No card, payment details'), findsOneWidget);
    expect(find.text('Premium is active'), findsNothing);

    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('premium-claim-account-trial')),
    );
    await tester.tap(find.byKey(const Key('premium-claim-account-trial')));
    await tester.pumpAndSettle();

    expect(claims, 1);
    expect(find.text('Premium is active'), findsOneWidget);
    expect(
      find.textContaining(
        'complimentary PotIQ account Premium trial is active for 14 days',
      ),
      findsOneWidget,
    );
  });

  testWidgets('failed or unverified account claim grants no access', (
    tester,
  ) async {
    final repository = _CatalogRepository(
      entitlement: PremiumEntitlement.fromTrustedService({
        'state': 'none',
        'active': false,
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PremiumScreen(
          repository: repository,
          claimAccountTrial: () async => FreeTrialClaim(
            status: FreeTrialClaimStatus.started,
            active: true,
            trialDays: 21,
            startedAt: DateTime.utc(2026, 12, 7),
            expiresAt: DateTime.utc(2026, 12, 28),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('premium-claim-account-trial')),
    );
    await tester.tap(find.byKey(const Key('premium-claim-account-trial')));
    await tester.pumpAndSettle();

    expect(find.text('Premium is active'), findsNothing);
    expect(find.text('No Premium subscription is active.'), findsOneWidget);
    expect(
      find.textContaining('awaiting trusted verification'),
      findsOneWidget,
    );
  });

  testWidgets('unavailable claim endpoint leaves account in Free state', (
    tester,
  ) async {
    final repository = _CatalogRepository(
      entitlement: PremiumEntitlement.fromTrustedService({
        'state': 'none',
        'active': false,
      }),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: PremiumScreen(
          repository: repository,
          claimAccountTrial: () => Future<FreeTrialClaim>.error(
            const FreeTrialRepositoryException('offline'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -500));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const Key('premium-claim-account-trial')),
    );
    await tester.tap(find.byKey(const Key('premium-claim-account-trial')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'The complimentary trial could not be verified. No Premium access was granted.',
      ),
      findsOneWidget,
    );
    expect(find.text('Premium is active'), findsNothing);
  });
}
