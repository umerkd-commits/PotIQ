import 'package:cueiq_mobile/features/subscriptions/data/free_trial_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('parses the server-owned ordinary 14-day claim', () {
    final claim = FreeTrialClaim.fromJson({
      'status': 'started',
      'active': true,
      'trial_started_at': '2026-12-07T10:00:00Z',
      'expires_at': '2026-12-21T10:00:00Z',
      'trial_days': 14,
      'will_renew': false,
      'referral_attribution_id': null,
    });
    expect(claim.status, FreeTrialClaimStatus.started);
    expect(claim.trialDays, 14);
    expect(claim.active, isTrue);
  });

  test('parses the 21-day offer only with a referral attribution id', () {
    final claim = FreeTrialClaim.fromJson({
      'status': 'started',
      'active': true,
      'trial_started_at': '2026-12-07T10:00:00Z',
      'expires_at': '2026-12-28T10:00:00Z',
      'trial_days': 21,
      'will_renew': false,
      'referral_attribution_id': '71000000-0000-4000-8000-000000000002',
    });
    expect(claim.trialDays, 21);
    expect(
      claim.expiresAt!.difference(claim.startedAt!),
      const Duration(days: 21),
    );
  });

  test(
    'rejects client-inflated duration, renewal, and invalid referral claims',
    () {
      for (final response in [
        {
          'status': 'started',
          'active': true,
          'trial_started_at': '2026-12-07T10:00:00Z',
          'expires_at': '2026-12-28T10:00:00Z',
          'trial_days': 21,
          'will_renew': false,
          'referral_attribution_id': null,
        },
        {
          'status': 'started',
          'active': true,
          'trial_started_at': '2026-12-07T10:00:00Z',
          'expires_at': '2026-12-21T10:00:00Z',
          'trial_days': 14,
          'will_renew': true,
          'referral_attribution_id': null,
        },
        {
          'status': 'started',
          'active': true,
          'trial_started_at': '2026-12-07T10:00:00Z',
          'expires_at': '2026-12-21T10:00:00Z',
          'trial_days': 14,
          'will_renew': false,
          'referral_attribution_id': 'not-a-uuid',
        },
      ]) {
        expect(
          () => FreeTrialClaim.fromJson(response),
          throwsA(isA<FormatException>()),
        );
      }
    },
  );

  test(
    'claim requires an authenticated session before making a request',
    () async {
      final client = SupabaseClient('https://example.test', 'public-test-key');
      try {
        await expectLater(
          FreeTrialRepository(client).claim(),
          throwsA(isA<FreeTrialRepositoryException>()),
        );
      } finally {
        await client.dispose();
      }
    },
  );
}
