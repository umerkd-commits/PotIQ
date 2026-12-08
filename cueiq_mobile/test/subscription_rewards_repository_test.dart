import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cueiq_mobile/features/subscriptions/data/supabase_subscription_rewards_repository.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/subscription_rewards.dart';

void main() {
  final client = SupabaseClient(
    'https://example.supabase.co',
    'public-test-key',
  );

  tearDownAll(() => client.dispose());

  test('parses integer minor-unit balances and does not enable redemption', () {
    final snapshot = SubscriptionRewardsSnapshot.fromJson(_snapshotJson());

    expect(snapshot.referralCode, 'ABCD1234EF56');
    expect(snapshot.shareUrl, Uri.parse('https://www.potiq.ae/r/ABCD1234EF56'));
    expect(snapshot.wallet.single.availableMinor, 1550);
    expect(snapshot.wallet.single.redeemedMinor, 0);
    expect(snapshot.history.single.amountMinor, 1500);
    expect(snapshot.history.single.id, 'credit-1');
    expect(snapshot.redemptionAvailable, isFalse);
    expect(snapshot.loyaltyProgress.completedPaidMonths, 6);
    expect(
      snapshot.loyaltyProgress.milestones[1].status,
      'eligible_for_processing',
    );
  });

  test('preserves unresolved weekly loyalty policy as unknown progress', () {
    final json = _snapshotJson();
    json['loyalty_progress'] = {
      'status': 'weekly_period_policy_pending',
      'completed_paid_months': null,
      'contains_weekly_period': true,
      'milestones': [
        {'months': 3, 'months_remaining': null, 'status': 'policy_pending'},
      ],
    };

    final progress = SubscriptionRewardsSnapshot.fromJson(json).loyaltyProgress;
    expect(progress.completedPaidMonths, isNull);
    expect(progress.milestones.single.monthsRemaining, isNull);
    expect(progress.milestones.single.status, 'policy_pending');
  });

  test('repository requests authenticated wallet snapshot', () async {
    final calls = <String>[];
    final repository = SupabaseSubscriptionRewardsRepository(
      client,
      userIdProvider: () => 'account-1',
      rpc: (name, params) async {
        calls.add(name);
        expect(params, isNull);
        return _snapshotJson();
      },
    );

    final snapshot = await repository.loadSnapshot();
    expect(calls, ['my_subscription_rewards']);
    expect(snapshot.wallet.single.currency, 'AED');
  });

  test('loads an idempotently generated referral code when absent', () async {
    final calls = <String>[];
    final payload = _snapshotJson()
      ..['referral_code'] = null
      ..['share_url'] = null;
    final repository = SupabaseSubscriptionRewardsRepository(
      client,
      userIdProvider: () => 'account-1',
      rpc: (name, params) async {
        calls.add(name);
        expect(params, isNull);
        return switch (name) {
          'my_subscription_rewards' => payload,
          'ensure_my_referral_code' => [
            {
              'referral_code': 'F00DBABE1234',
              'share_url': 'https://www.potiq.ae/r/F00DBABE1234',
            },
          ],
          _ => throw StateError('Unexpected RPC: $name'),
        };
      },
    );

    final snapshot = await repository.loadSnapshot();

    expect(calls, ['my_subscription_rewards', 'ensure_my_referral_code']);
    expect(snapshot.referralCode, 'F00DBABE1234');
    expect(snapshot.shareUrl, Uri.parse('https://www.potiq.ae/r/F00DBABE1234'));
    expect(snapshot.wallet.single.availableMinor, 1550);
  });

  test('keeps wallet visible if referral-code creation is unavailable', () async {
    final payload = _snapshotJson()
      ..['referral_code'] = null
      ..['share_url'] = null;
    final repository = SupabaseSubscriptionRewardsRepository(
      client,
      userIdProvider: () => 'account-1',
      rpc: (name, params) async {
        if (name == 'my_subscription_rewards') return payload;
        throw StateError('Referral service unavailable');
      },
    );

    final snapshot = await repository.loadSnapshot();
    expect(snapshot.referralCode, isNull);
    expect(snapshot.shareUrl, isNull);
    expect(snapshot.wallet.single.availableMinor, 1550);
  });

  test(
    'referral code entry is normalized and checked by the trusted RPC',
    () async {
      final calls = <(String, Map<String, dynamic>?)>[];
      final repository = SupabaseSubscriptionRewardsRepository(
        client,
        userIdProvider: () => 'account-1',
        rpc: (name, params) async {
          calls.add((name, params));
          return {'status': 'attributed'};
        },
      );

      expect(
        await repository.attributeReferralCode('  abcdef123456  '),
        ReferralCodeResult.attributed,
      );
      expect(calls, hasLength(1));
      expect(calls.single.$1, 'attribute_referral_code');
      expect(calls.single.$2, {'p_code': 'ABCDEF123456'});
      expect(
        await repository.attributeReferralCode('not-a-valid-code'),
        ReferralCodeResult.invalidCode,
      );
      expect(calls, hasLength(1));
    },
  );

  test(
    'history RPC uses a stable server cursor and validates page size',
    () async {
      Map<String, dynamic>? sentParams;
      final repository = SupabaseSubscriptionRewardsRepository(
        client,
        userIdProvider: () => 'account-1',
        rpc: (name, params) async {
          expect(name, 'my_subscription_credit_history');
          sentParams = params;
          return {
            'transactions': [
              {
                'id': 'credit-2',
                'currency': 'AED',
                'amount_minor': 50,
                'type': 'loyalty_credit',
                'description': 'Loyalty reward',
                'created_at': '2026-12-06T10:00:00Z',
              },
            ],
            'has_more': true,
            'next_cursor': {
              'created_at': '2026-12-06T10:00:00Z',
              'id': 'credit-2',
            },
          };
        },
      );
      final cursor = SubscriptionCreditHistoryCursor(
        createdAt: DateTime.utc(2026, 12, 7, 9),
        id: 'credit-3',
      );

      final page = await repository.loadHistory(before: cursor, pageSize: 25);
      expect(sentParams, {
        'p_before_created_at': '2026-12-07T09:00:00.000Z',
        'p_before_id': 'credit-3',
        'p_page_size': 25,
      });
      expect(page.transactions.single.id, 'credit-2');
      expect(page.hasMore, isTrue);
      expect(page.nextCursor?.id, 'credit-2');
      await expectLater(
        repository.loadHistory(pageSize: 101),
        throwsA(isA<SubscriptionRewardsException>()),
      );
    },
  );

  test(
    'repository refuses unauthenticated reads without making an RPC',
    () async {
      var called = false;
      final repository = SupabaseSubscriptionRewardsRepository(
        client,
        userIdProvider: () => null,
        rpc: (name, params) async {
          called = true;
          return <String, dynamic>{};
        },
      );

      await expectLater(
        repository.loadSnapshot(),
        throwsA(isA<SubscriptionRewardsException>()),
      );
      await expectLater(
        repository.loadHistory(),
        throwsA(isA<SubscriptionRewardsException>()),
      );
      expect(called, isFalse);
    },
  );

  test(
    'a stalled authenticated RPC fails with a retryable rewards error',
    () async {
      final repository = SupabaseSubscriptionRewardsRepository(
        client,
        userIdProvider: () => 'account-1',
        rpcTimeout: const Duration(milliseconds: 1),
        rpc: (name, params) => Completer<Object?>().future,
      );

      await expectLater(
        repository.loadSnapshot(),
        throwsA(
          isA<SubscriptionRewardsException>().having(
            (error) => error.message,
            'message',
            contains('could not load the rewards wallet'),
          ),
        ),
      );
    },
  );

  test('rejects floating point balances and inconsistent history cursors', () {
    final fractional = _snapshotJson();
    (fractional['wallet'] as Map)['currency_balances'][0]['available_minor'] =
        15.5;
    expect(
      () => SubscriptionRewardsSnapshot.fromJson(fractional),
      throwsFormatException,
    );

    expect(
      () => SubscriptionCreditHistoryPage.fromJson({
        'transactions': [],
        'has_more': true,
        'next_cursor': null,
      }),
      throwsFormatException,
    );
  });
}

Map<String, dynamic> _snapshotJson() => {
  'referral_code': 'ABCD1234EF56',
  'share_url': 'https://www.potiq.ae/r/ABCD1234EF56',
  'wallet': {
    'currency_balances': [
      {'currency': 'AED', 'available_minor': 1550, 'redeemed_minor': 0},
    ],
    'pending_balances': [
      {
        'currency': 'AED',
        'pending_minor': 1500,
        'configuration_pending_count': 0,
      },
    ],
    'market': 'UAE',
  },
  'referrals': [
    {
      'status': 'subscribed',
      'attributed_at': '2026-12-01T10:00:00Z',
      'reward_status': 'available',
      'reward_currency': 'AED',
      'reward_minor': 1500,
    },
  ],
  'history': [
    {
      'id': 'credit-1',
      'currency': 'AED',
      'amount_minor': 1500,
      'type': 'referral_credit',
      'description': 'Referral reward',
      'created_at': '2026-12-06T10:00:00Z',
    },
  ],
  'history_has_more': false,
  'loyalty_progress': {
    'status': 'tracking',
    'completed_paid_months': 6,
    'contains_weekly_period': false,
    'milestones': [
      {'months': 3, 'months_remaining': 0, 'status': 'available'},
      {'months': 6, 'months_remaining': 0, 'status': 'eligible_for_processing'},
    ],
  },
  'redemption_available': false,
  'redemption_message': 'Credits are not redeemable yet.',
};
