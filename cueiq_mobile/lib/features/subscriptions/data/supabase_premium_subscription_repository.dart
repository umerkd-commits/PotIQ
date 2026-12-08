import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/premium_entitlement.dart';
import 'revenuecat_native_billing_gateway.dart';

typedef TrustedBillingSync = Future<bool> Function();
typedef TrustedEntitlementReader = Future<PremiumEntitlement> Function();
typedef NativeBillingGatewayFactory = PremiumNativeBillingGateway Function();

/// Native store adapter whose only entitlement source is the Supabase service.
///
/// Purchase and restore events are sent to a server verifier; this repository
/// never stores RevenueCat customer info or manufactures Premium state.
class SupabasePremiumSubscriptionRepository
    implements PremiumSubscriptionRepository {
  SupabasePremiumSubscriptionRepository(
    this.client, {
    PremiumNativeBillingGateway? billingGateway,
    this._trustedSync,
    this._entitlementReader,
    String? iosPublicApiKey,
    String? androidPublicApiKey,
    this._userIdProvider,
    this._platformOverride,
  }) : _billingGateway = billingGateway ?? RevenueCatNativeBillingGateway(),
       _iosPublicApiKey =
           iosPublicApiKey ??
           const String.fromEnvironment('POTIQ_REVENUECAT_IOS_PUBLIC_KEY'),
       _androidPublicApiKey =
           androidPublicApiKey ??
           const String.fromEnvironment('POTIQ_REVENUECAT_ANDROID_PUBLIC_KEY');

  final SupabaseClient client;
  final PremiumNativeBillingGateway _billingGateway;
  final TrustedBillingSync? _trustedSync;
  final TrustedEntitlementReader? _entitlementReader;
  final String _iosPublicApiKey;
  final String _androidPublicApiKey;
  final String? Function()? _userIdProvider;
  final TargetPlatform? _platformOverride;

  @override
  Future<List<PremiumProduct>> loadProducts() async {
    final userId = _currentUserId;
    final key = _publicKey;
    if (userId == null || key.isEmpty || !_isNativeStore) return const [];
    await _billingGateway.identify(userId: userId, publicApiKey: key);
    return _billingGateway.loadProducts();
  }

  @override
  Future<PremiumEntitlement> refreshEntitlement() async {
    if (_entitlementReader != null) return _entitlementReader();
    try {
      final response = await client.rpc('my_premium_entitlement');
      if (response is Map) {
        return PremiumEntitlement.fromTrustedService(
          Map<String, dynamic>.from(response),
        );
      }
    } catch (_) {
      return const PremiumEntitlement.unverified();
    }
    return const PremiumEntitlement.unverified();
  }

  @override
  Future<void> purchase(String productId) async {
    await _prepareNativeStore();
    await _billingGateway.purchase(productId);
    await _syncTrustedStoreState();
  }

  @override
  Future<void> restorePurchases() async {
    await _prepareNativeStore();
    await _billingGateway.restorePurchases();
    await _syncTrustedStoreState();
  }

  @override
  Future<void> manageSubscription() async {
    await _prepareNativeStore();
    await _billingGateway.manageSubscription();
  }

  Future<void> _prepareNativeStore() async {
    if (!_isNativeStore) {
      throw const PremiumBillingUnavailableException(
        'Native subscriptions are available only on iOS and Android.',
      );
    }
    final userId = _currentUserId;
    if (userId == null) {
      throw const PremiumBillingUnavailableException(
        'Sign in before using subscription billing.',
      );
    }
    final key = _publicKey;
    if (key.isEmpty) {
      throw const PremiumBillingUnavailableException(
        'RevenueCat public SDK key is not configured for this platform.',
      );
    }
    await _billingGateway.identify(userId: userId, publicApiKey: key);
  }

  Future<void> _syncTrustedStoreState() async {
    final verified = _trustedSync == null
        ? await _invokeTrustedSync()
        : await _trustedSync();
    if (!verified) {
      throw const PremiumBillingUnavailableException(
        'The trusted billing service could not verify this store transaction.',
      );
    }

    // Read the server-owned entitlement after the server sync. The active flag
    // used by the app is only produced by my_premium_entitlement(), never by
    // RevenueCat's local SDK response.
    final entitlement = await refreshEntitlement();
    if (_entitlementReader != null &&
        !entitlement.hasPremiumAccess &&
        entitlement.access != PremiumAccess.none) {
      throw const PremiumBillingUnavailableException(
        'The verified entitlement could not be read from PotIQ.',
      );
    }
  }

  Future<bool> _invokeTrustedSync() async {
    try {
      final result = await client.functions.invoke(
        'premium_billing',
        body: const {'action': 'sync'},
      );
      final data = result.data;
      return result.status == 200 &&
          data is Map &&
          data['verified'] == true &&
          data['server_synced'] == true;
    } catch (_) {
      return false;
    }
  }

  String? get _currentUserId =>
      _userIdProvider?.call() ?? client.auth.currentUser?.id;

  TargetPlatform get _platform => _platformOverride ?? defaultTargetPlatform;

  String get _publicKey => switch (_platform) {
    TargetPlatform.iOS => _iosPublicApiKey.trim(),
    TargetPlatform.android => _androidPublicApiKey.trim(),
    _ => '',
  };

  bool get _isNativeStore =>
      _platform == TargetPlatform.iOS || _platform == TargetPlatform.android;
}
