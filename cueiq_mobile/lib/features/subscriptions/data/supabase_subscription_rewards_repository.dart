import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/subscription_rewards.dart';

typedef SubscriptionRewardsRpc = Future<Object?> Function(
  String functionName,
  Map<String, dynamic>? params,
);

/// Reads the authenticated account's trusted rewards wallet and append-only
/// subscription credit history. No reward amounts or redemptions are written
/// from the client.
class SupabaseSubscriptionRewardsRepository
    implements
        SubscriptionRewardsRepository,
        ReferralCodeAttributionRepository {
  SupabaseSubscriptionRewardsRepository(
    SupabaseClient client, {
    SubscriptionRewardsRpc? rpc,
    String? Function()? userIdProvider,
    this.rpcTimeout = const Duration(seconds: 20),
  }) : _rpc = rpc ?? _clientRpc(client),
       _userIdProvider = userIdProvider ?? (() => client.auth.currentUser?.id);

  final SubscriptionRewardsRpc _rpc;
  final String? Function() _userIdProvider;
  final Duration rpcTimeout;

  @override
  Future<SubscriptionRewardsSnapshot> loadSnapshot() async {
    _requireAuthenticated();
    try {
      final response = await _rpc(
        'my_subscription_rewards',
        null,
      ).timeout(rpcTimeout);
      final snapshot = _responseMap(response);
      if (snapshot['referral_code'] == null || snapshot['share_url'] == null) {
        try {
          final referral = _responseRow(
            await _rpc('ensure_my_referral_code', null).timeout(rpcTimeout),
          );
          snapshot['referral_code'] ??= referral['referral_code'];
          snapshot['share_url'] ??= referral['share_url'];
        } catch (_) {
          // Referral creation is optional to rendering the trusted wallet.
        }
      }
      return SubscriptionRewardsSnapshot.fromJson(snapshot);
    } catch (_) {
      throw const SubscriptionRewardsException(
        'PotIQ could not load the rewards wallet. Try again when connected.',
      );
    }
  }

  @override
  Future<SubscriptionCreditHistoryPage> loadHistory({
    SubscriptionCreditHistoryCursor? before,
    int pageSize = 50,
  }) async {
    _requireAuthenticated();
    if (pageSize < 1 || pageSize > 100) {
      throw const SubscriptionRewardsException(
        'Rewards history page size must be between 1 and 100.',
      );
    }
    try {
      final response = await _rpc('my_subscription_credit_history', {
        'p_before_created_at': before?.createdAt.toUtc().toIso8601String(),
        'p_before_id': before?.id,
        'p_page_size': pageSize,
      }).timeout(rpcTimeout);
      return SubscriptionCreditHistoryPage.fromJson(_responseMap(response));
    } catch (error) {
      if (error is SubscriptionRewardsException) rethrow;
      throw const SubscriptionRewardsException(
        'PotIQ could not load rewards history. Try again when connected.',
      );
    }
  }

  @override
  Future<ReferralCodeResult> attributeReferralCode(String code) async {
    _requireAuthenticated();
    final normalized = code.trim().toUpperCase();
    if (!RegExp(r'^[A-F0-9]{12}$').hasMatch(normalized)) {
      return ReferralCodeResult.invalidCode;
    }
    try {
      final response = await _rpc('attribute_referral_code', {
        'p_code': normalized,
      }).timeout(rpcTimeout);
      final result = _responseMap(response)['status'];
      return switch (result) {
        'attributed' => ReferralCodeResult.attributed,
        'already_attributed' => ReferralCodeResult.alreadyAttributed,
        'not_new_customer' => ReferralCodeResult.notEligible,
        'invalid_code' => ReferralCodeResult.invalidCode,
        _ => throw const FormatException('Invalid referral response.'),
      };
    } catch (error) {
      if (error is SubscriptionRewardsException) rethrow;
      throw const SubscriptionRewardsException(
        'PotIQ could not check that referral code. Try again when connected.',
      );
    }
  }

  void _requireAuthenticated() {
    final userId = _userIdProvider()?.trim();
    if (userId == null || userId.isEmpty) {
      throw const SubscriptionRewardsException(
        'Sign in to view subscription rewards.',
      );
    }
  }

  Map<String, dynamic> _responseMap(Object? response) {
    if (response is Map) {
      return response.map((key, value) => MapEntry('$key', value));
    }
    throw const FormatException('Invalid rewards service response.');
  }

  Map<String, dynamic> _responseRow(Object? response) {
    if (response is Map) return _responseMap(response);
    if (response is List && response.length == 1 && response.single is Map) {
      return _responseMap(response.single);
    }
    throw const FormatException('Invalid referral-code service response.');
  }

  static SubscriptionRewardsRpc _clientRpc(SupabaseClient client) =>
      (functionName, params) async => client.rpc(functionName, params: params);
}

class SubscriptionRewardsException implements Exception {
  const SubscriptionRewardsException(this.message);
  final String message;

  @override
  String toString() => message;
}
