import 'package:supabase_flutter/supabase_flutter.dart';

enum FreeTrialClaimStatus {
  started,
  alreadyPremium,
  alreadyClaimed,
  notEligible,
}

class FreeTrialClaim {
  const FreeTrialClaim({
    required this.status,
    required this.active,
    this.trialDays,
    this.startedAt,
    this.expiresAt,
  });

  final FreeTrialClaimStatus status;
  final bool active;
  final int? trialDays;
  final DateTime? startedAt;
  final DateTime? expiresAt;

  factory FreeTrialClaim.fromJson(Map<String, dynamic> json) {
    final status = switch (json['status']) {
      'started' => FreeTrialClaimStatus.started,
      'already_premium' => FreeTrialClaimStatus.alreadyPremium,
      'already_claimed' => FreeTrialClaimStatus.alreadyClaimed,
      'not_eligible' => FreeTrialClaimStatus.notEligible,
      _ => throw const FormatException('Unknown account trial status.'),
    };
    final active = json['active'];
    if (active is! bool) {
      throw const FormatException('Invalid account trial access state.');
    }
    if ((status == FreeTrialClaimStatus.started ||
                status == FreeTrialClaimStatus.alreadyPremium) &&
            !active ||
        status == FreeTrialClaimStatus.notEligible && active) {
      throw const FormatException('Inconsistent account trial access state.');
    }
    final started = _parseUtc(json['trial_started_at']);
    final expires = _parseUtc(json['expires_at']);
    final days = json['trial_days'];
    final referralId = json['referral_attribution_id'];
    final hasReferralId =
        referralId is String &&
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
          caseSensitive: false,
        ).hasMatch(referralId);
    if (status == FreeTrialClaimStatus.started ||
        status == FreeTrialClaimStatus.alreadyClaimed) {
      if (started == null ||
          expires == null ||
          days is! int ||
          (days != 14 && days != 21) ||
          (days == 21 && !hasReferralId) ||
          (days == 14 && referralId != null) ||
          json['will_renew'] != false ||
          expires.difference(started) != Duration(days: days)) {
        throw const FormatException('Invalid account trial.');
      }
    }
    return FreeTrialClaim(
      status: status,
      active: active,
      trialDays: days is int ? days : null,
      startedAt: started,
      expiresAt: expires,
    );
  }
}

/// Requests a one-time, non-renewing account trial. The client sends no
/// duration, referral code, expiry, or store data.
class FreeTrialRepository {
  const FreeTrialRepository(this.client);

  final SupabaseClient client;

  Future<FreeTrialClaim> claim() async {
    if (client.auth.currentUser == null) {
      throw const FreeTrialRepositoryException(
        'Sign in before claiming a Premium trial.',
      );
    }
    final response = await client.functions.invoke(
      'free_trial',
      body: const <String, Object?>{},
    );
    if (response.status != 200 || response.data is! Map) {
      throw const FreeTrialRepositoryException(
        'The account trial could not be verified.',
      );
    }
    try {
      return FreeTrialClaim.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on FormatException {
      throw const FreeTrialRepositoryException(
        'The account trial service returned an invalid response.',
      );
    }
  }
}

DateTime? _parseUtc(Object? value) {
  if (value == null) return null;
  if (value is! String) {
    throw const FormatException('Invalid account trial timestamp.');
  }
  final parsed = DateTime.tryParse(value);
  if (parsed == null) {
    throw const FormatException('Invalid account trial timestamp.');
  }
  return parsed.toUtc();
}

class FreeTrialRepositoryException implements Exception {
  const FreeTrialRepositoryException(this.message);
  final String message;
  @override
  String toString() => message;
}
