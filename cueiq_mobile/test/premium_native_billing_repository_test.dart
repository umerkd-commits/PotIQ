import 'package:cueiq_mobile/features/subscriptions/data/revenuecat_native_billing_gateway.dart';
import 'package:cueiq_mobile/features/subscriptions/data/supabase_premium_subscription_repository.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Gateway implements PremiumNativeBillingGateway {
  final calls = <String>[];

  @override
  Future<void> identify({
    required String userId,
    required String publicApiKey,
  }) async {
    calls.add('identify:$userId:$publicApiKey');
  }

  @override
  Future<List<PremiumProduct>> loadProducts() async {
    calls.add('catalog');
    return const [];
  }

  @override
  Future<void> purchase(String packageId) async {
    calls.add('purchase:$packageId');
  }

  @override
  Future<void> restorePurchases() async {
    calls.add('restore');
  }

  @override
  Future<void> manageSubscription() async {
    calls.add('manage');
  }
}

void main() {
  late SupabaseClient client;

  setUp(() {
    client = SupabaseClient('https://example.test', 'public-test-key');
  });

  tearDown(() async => client.dispose());

  test(
    'missing product keys or signed-in identity exposes no catalog',
    () async {
      final gateway = _Gateway();
      final repository = SupabasePremiumSubscriptionRepository(
        client,
        billingGateway: gateway,
        platformOverride: TargetPlatform.iOS,
        iosPublicApiKey: '',
        userIdProvider: () => 'player-id',
      );
      expect(await repository.loadProducts(), isEmpty);
      expect(gateway.calls, isEmpty);

      final noUser = SupabasePremiumSubscriptionRepository(
        client,
        billingGateway: gateway,
        platformOverride: TargetPlatform.iOS,
        iosPublicApiKey: 'public-ios-key',
        userIdProvider: () => null,
      );
      expect(await noUser.loadProducts(), isEmpty);
      expect(gateway.calls, isEmpty);
    },
  );

  test(
    'purchase requires trusted server confirmation after native flow',
    () async {
      final gateway = _Gateway();
      var syncCalls = 0;
      var entitlementReads = 0;
      final repository = SupabasePremiumSubscriptionRepository(
        client,
        billingGateway: gateway,
        platformOverride: TargetPlatform.iOS,
        iosPublicApiKey: 'public-ios-key',
        userIdProvider: () => 'player-id',
        trustedSync: () async {
          syncCalls++;
          return false;
        },
        entitlementReader: () async {
          entitlementReads++;
          return const PremiumEntitlement.unverified();
        },
      );

      await expectLater(
        repository.purchase('monthly-package'),
        throwsA(isA<PremiumBillingUnavailableException>()),
      );
      expect(gateway.calls, [
        'identify:player-id:public-ios-key',
        'purchase:monthly-package',
      ]);
      expect(syncCalls, 1);
      expect(entitlementReads, 0);
    },
  );

  test(
    'verified store sync still reads access only from Supabase status',
    () async {
      final gateway = _Gateway();
      var syncCalls = 0;
      final repository = SupabasePremiumSubscriptionRepository(
        client,
        billingGateway: gateway,
        platformOverride: TargetPlatform.android,
        androidPublicApiKey: 'public-android-key',
        userIdProvider: () => 'player-id',
        trustedSync: () async {
          syncCalls++;
          return true;
        },
        entitlementReader: () async => PremiumEntitlement.fromTrustedService({
          'state': 'active',
          'active': true,
          'plan': 'monthly',
        }),
      );

      await repository.purchase('monthly-package');
      expect(syncCalls, 1);
      expect(gateway.calls, [
        'identify:player-id:public-android-key',
        'purchase:monthly-package',
      ]);
      expect((await repository.refreshEntitlement()).hasPremiumAccess, isTrue);
    },
  );

  test(
    'restore syncs after store restore and does not create local access',
    () async {
      final gateway = _Gateway();
      var syncCalls = 0;
      final repository = SupabasePremiumSubscriptionRepository(
        client,
        billingGateway: gateway,
        platformOverride: TargetPlatform.iOS,
        iosPublicApiKey: 'public-ios-key',
        userIdProvider: () => 'player-id',
        trustedSync: () async {
          syncCalls++;
          return true;
        },
        entitlementReader: () async => const PremiumEntitlement.unverified(),
      );

      await expectLater(
        repository.restorePurchases(),
        throwsA(isA<PremiumBillingUnavailableException>()),
      );
      expect(gateway.calls, ['identify:player-id:public-ios-key', 'restore']);
      expect(syncCalls, 1);
      expect((await repository.refreshEntitlement()).hasPremiumAccess, isFalse);
    },
  );
}
