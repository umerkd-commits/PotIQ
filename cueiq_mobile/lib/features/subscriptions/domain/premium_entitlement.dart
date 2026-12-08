/// A product returned by the active App Store or Google Play catalog.
///
/// PotIQ must not display a price or trial until a store catalog supplies it.
class PremiumProduct {
  const PremiumProduct({
    required this.id,
    required this.localizedPrice,
    required this.currencyCode,
    required this.billingPeriod,
    required this.store,
    required this.renewalDisclosure,
    required this.cancellationInstructions,
    this.trialDurationDays,
    this.trialEligible = false,
  });

  final String id;
  final String localizedPrice;
  final String currencyCode;
  final PremiumBillingPeriod billingPeriod;
  final PremiumStore store;
  final String renewalDisclosure;
  final String cancellationInstructions;

  /// Retained only for decoding older product fixtures. Native introductory
  /// offers are disabled by PotIQ's approved commercial policy.
  final int? trialDurationDays;
  final bool trialEligible;

  bool get offersApprovedTrial => false;

  String get billingFrequency => switch (billingPeriod) {
    PremiumBillingPeriod.weekly => 'Weekly',
    PremiumBillingPeriod.monthly => 'Monthly',
    PremiumBillingPeriod.annual => 'Annually',
  };

  bool get hasCompleteDisclosure =>
      id.trim().isNotEmpty &&
      localizedPrice.trim().isNotEmpty &&
      currencyCode.trim().isNotEmpty &&
      renewalDisclosure.trim().isNotEmpty &&
      cancellationInstructions.trim().isNotEmpty;
}

enum PremiumBillingPeriod { weekly, monthly, annual }

enum PremiumStore { apple, google }

enum PremiumFeature {
  points,
  century,
  teamCentury,
  shootout,
  sharedMultiplayer,
  advancedHistory,
  statisticsAndRankings,
  friendsAndCommunity,
}

enum PremiumAccess {
  unavailable,
  unverified,
  none,
  activeTrial,
  activePaid,
  activeGracePeriod,
  billingRetry,
  expired,
  refunded,
  revoked,
}

/// An opaque entitlement result.
///
/// There is deliberately no public constructor for an active entitlement.
/// Only the trusted entitlement service can produce an active state; client
/// booleans, local preferences, and native purchase callbacks cannot do so.
class PremiumEntitlement {
  const PremiumEntitlement._(
    this.access, {
    this.expiresAt,
    this.trialStartedAt,
    this.planId,
    this.willRenew,
  });

  const PremiumEntitlement.unavailable() : this._(PremiumAccess.unavailable);

  const PremiumEntitlement.unverified() : this._(PremiumAccess.unverified);

  factory PremiumEntitlement.fromTrustedService(Map<String, dynamic> response) {
    final state = response['state'];
    final active = response['active'] == true;
    final rawExpiry = response['expires_at'];
    final expiry = rawExpiry is String ? DateTime.tryParse(rawExpiry) : null;
    final rawTrialStart = response['trial_started_at'];
    final trialStartedAt = rawTrialStart is String
        ? DateTime.tryParse(rawTrialStart)
        : null;
    final access = switch ((state, active)) {
      ('none', false) => PremiumAccess.none,
      ('trialing', true) => PremiumAccess.activeTrial,
      ('active', true) => PremiumAccess.activePaid,
      ('grace_period', true) => PremiumAccess.activeGracePeriod,
      ('billing_retry', false) => PremiumAccess.billingRetry,
      ('revoked', false) => PremiumAccess.revoked,
      ('refunded', false) => PremiumAccess.refunded,
      ('expired', false) => PremiumAccess.expired,
      ('trialing' || 'active', false) => PremiumAccess.expired,
      _ => PremiumAccess.unverified,
    };
    return PremiumEntitlement._(
      access,
      expiresAt: expiry,
      trialStartedAt: trialStartedAt,
      planId: response['plan'] is String ? response['plan'] as String : null,
      willRenew: response['will_renew'] is bool
          ? response['will_renew'] as bool
          : null,
    );
  }

  final PremiumAccess access;

  /// Optional expiry returned by a trusted entitlement service.
  final DateTime? expiresAt;
  final DateTime? trialStartedAt;
  final String? planId;
  final bool? willRenew;

  bool get hasPremiumAccess =>
      access == PremiumAccess.activeTrial ||
      access == PremiumAccess.activePaid ||
      access == PremiumAccess.activeGracePeriod;
}

abstract interface class PremiumSubscriptionRepository {
  Future<List<PremiumProduct>> loadProducts();
  Future<PremiumEntitlement> refreshEntitlement();

  /// Starts the platform purchase flow. Purchase completion is not proof of
  /// payment; a trusted server entitlement check must grant access separately.
  Future<void> purchase(String productId);

  /// Requests the platform's restore flow, then a trusted entitlement check.
  Future<void> restorePurchases();

  /// Opens the platform's subscription-management surface when supported.
  Future<void> manageSubscription();
}

/// Safe default when store products or trusted server verification are not
/// configured. It cannot report purchase or restore as successful.
class UnavailablePremiumSubscriptionRepository
    implements PremiumSubscriptionRepository {
  const UnavailablePremiumSubscriptionRepository();

  @override
  Future<List<PremiumProduct>> loadProducts() async => const [];

  @override
  Future<PremiumEntitlement> refreshEntitlement() async =>
      const PremiumEntitlement.unavailable();

  @override
  Future<void> purchase(String productId) =>
      Future<void>.error(const PremiumBillingUnavailableException());

  @override
  Future<void> restorePurchases() =>
      Future<void>.error(const PremiumBillingUnavailableException());

  @override
  Future<void> manageSubscription() =>
      Future<void>.error(const PremiumBillingUnavailableException());
}

class PremiumBillingUnavailableException implements Exception {
  const PremiumBillingUnavailableException([
    this.message = 'Premium purchases are unavailable until store products and secure server verification are configured.',
  ]);

  final String message;

  @override
  String toString() => message;
}
