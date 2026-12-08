import 'package:flutter/foundation.dart';
import 'package:purchases_flutter/purchases_flutter.dart' as rc;
import 'package:url_launcher/url_launcher.dart';

import '../domain/premium_entitlement.dart';

/// Boundary around native StoreKit and Google Play Billing operations.
///
/// A successful store callback is deliberately not returned as an entitlement.
/// The repository must ask PotIQ's server to verify the RevenueCat customer.
abstract interface class PremiumNativeBillingGateway {
  Future<void> identify({required String userId, required String publicApiKey});
  Future<List<PremiumProduct>> loadProducts();
  Future<void> purchase(String packageId);
  Future<void> restorePurchases();
  Future<void> manageSubscription();
}

class RevenueCatNativeBillingGateway implements PremiumNativeBillingGateway {
  RevenueCatNativeBillingGateway();

  final Map<String, _NativePackage> _packages = {};

  @override
  Future<void> identify({
    required String userId,
    required String publicApiKey,
  }) async {
    if (publicApiKey.trim().isEmpty) {
      throw const PremiumBillingUnavailableException(
        'RevenueCat public SDK key is not configured for this platform.',
      );
    }
    if (userId.trim().isEmpty) {
      throw const PremiumBillingUnavailableException(
        'Sign in before loading store subscriptions.',
      );
    }

    if (!await rc.Purchases.isConfigured) {
      final configuration = rc.PurchasesConfiguration(publicApiKey)
        ..appUserID = userId;
      await rc.Purchases.configure(configuration);
      return;
    }

    final currentUserId = await rc.Purchases.appUserID;
    if (currentUserId == userId) return;

    // Bind purchases to the authenticated PotIQ identity so server checks use
    // the same stable customer id. Avoid silently retaining another account.
    if (!await rc.Purchases.isAnonymous) await rc.Purchases.logOut();
    await rc.Purchases.logIn(userId);
  }

  @override
  Future<List<PremiumProduct>> loadProducts() async {
    _packages.clear();
    if (!_isNativeStore) return const [];

    final offerings = await rc.Purchases.getOfferings();
    final packages =
        offerings.current?.availablePackages ?? const <rc.Package>[];

    final result = <PremiumProduct>[];
    for (final package in packages) {
      final period = _billingPeriodFor(package.storeProduct);
      if (period == null) continue;
      final price = package.storeProduct.priceString.trim();
      final currency = package.storeProduct.currencyCode.trim();
      if (price.isEmpty || currency.isEmpty) continue;

      final frequency = switch (period) {
        PremiumBillingPeriod.weekly => 'week',
        PremiumBillingPeriod.monthly => 'month',
        PremiumBillingPeriod.annual => 'year',
      };
      final product = PremiumProduct(
        id: package.identifier,
        localizedPrice: price,
        currencyCode: currency,
        billingPeriod: period,
        store: defaultTargetPlatform == TargetPlatform.iOS
            ? PremiumStore.apple
            : PremiumStore.google,
        renewalDisclosure:
            'Renews at $price per $frequency unless cancelled. The official store confirmation displays the final billing terms.',
        cancellationInstructions: 'Manage or cancel in your Apple App Store or Google Play subscriptions.',
        // PotIQ uses a server-issued, non-renewing complimentary trial. The
        // approved commercial flow has no native introductory trial.
        trialDurationDays: null,
        trialEligible: false,
      );

      // Always select the paid base plan. A native store introductory offer
      // must never stack with or follow PotIQ's one-time complimentary trial.
      final playOption = defaultTargetPlatform == TargetPlatform.android
          ? _playBasePlanFor(package)
          : null;
      if (defaultTargetPlatform == TargetPlatform.android &&
          playOption == null) {
        continue;
      }
      _packages[product.id] = _NativePackage(package, playOption);
      result.add(product);
    }
    return result;
  }

  @override
  Future<void> purchase(String packageId) async {
    final selected = _packages[packageId];
    if (selected == null) {
      throw const PremiumBillingUnavailableException(
        'The selected store offer is no longer available. Refresh the catalog.',
      );
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      final option = selected.androidOption;
      if (option == null) {
        throw const PremiumBillingUnavailableException(
          'Google Play did not return an eligible subscription option.',
        );
      }
      await rc.Purchases.purchase(rc.PurchaseParams.subscriptionOption(option));
    } else {
      // StoreKit itself enforces account-level intro eligibility at checkout.
      await rc.Purchases.purchase(rc.PurchaseParams.package(selected.package));
    }
    // The CustomerInfo returned by the native SDK is intentionally not saved
    // or used to grant Premium. Only the trusted server can do that.
  }

  @override
  Future<void> restorePurchases() async {
    if (!_isNativeStore) {
      throw const PremiumBillingUnavailableException(
        'Store restore is available only on iOS and Android.',
      );
    }
    await rc.Purchases.restorePurchases();
  }

  @override
  Future<void> manageSubscription() async {
    if (!_isNativeStore) {
      throw const PremiumBillingUnavailableException(
        'Subscription management is available only on iOS and Android.',
      );
    }
    final info = await rc.Purchases.getCustomerInfo();
    final text = info.managementURL;
    final uri = text == null ? null : Uri.tryParse(text);
    if (uri == null ||
        !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      throw const PremiumBillingUnavailableException(
        'The store did not provide a subscription-management link.',
      );
    }
  }

  bool get _isNativeStore =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  PremiumBillingPeriod? _billingPeriodFor(rc.StoreProduct product) {
    return switch (product.subscriptionPeriod?.toUpperCase()) {
      'P1W' => PremiumBillingPeriod.weekly,
      'P1M' => PremiumBillingPeriod.monthly,
      'P1Y' => PremiumBillingPeriod.annual,
      _ => null,
    };
  }

  rc.SubscriptionOption? _playBasePlanFor(rc.Package package) {
    final options = package.storeProduct.subscriptionOptions ?? const [];
    for (final option in options) {
      if (option.isBasePlan) return option;
    }
    final fallback = package.storeProduct.defaultOption;
    return fallback?.isBasePlan == true ? fallback : null;
  }
}

class _NativePackage {
  const _NativePackage(this.package, this.androidOption);

  final rc.Package package;
  final rc.SubscriptionOption? androidOption;
}
