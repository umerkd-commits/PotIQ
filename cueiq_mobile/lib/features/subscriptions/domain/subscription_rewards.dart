/// Read-only account rewards state supplied by trusted Supabase RPCs.
///
/// All monetary values are integer minor units. This model deliberately does
/// not offer conversion, redemption, or reward-claim operations: market values
/// and store-compliant redemption are not available for every market.
class SubscriptionRewardsSnapshot {
  const SubscriptionRewardsSnapshot({
    required this.wallet,
    required this.pendingBalances,
    required this.referrals,
    required this.history,
    required this.historyHasMore,
    required this.loyaltyProgress,
    required this.redemptionAvailable,
    required this.redemptionMessage,
    this.referralCode,
    this.shareUrl,
    this.market,
  });

  final String? referralCode;
  final Uri? shareUrl;
  final String? market;
  final List<SubscriptionCreditBalance> wallet;
  final List<PendingSubscriptionRewardBalance> pendingBalances;
  final List<SubscriptionReferralSummary> referrals;
  final List<SubscriptionCreditTransaction> history;
  final bool historyHasMore;
  final SubscriptionLoyaltyProgress loyaltyProgress;
  final bool redemptionAvailable;
  final String redemptionMessage;

  factory SubscriptionRewardsSnapshot.fromJson(Map<String, dynamic> json) {
    final wallet = _map(json['wallet'], 'wallet');
    final walletBalances =
        _list(wallet['currency_balances'], 'currency_balances')
            .map(
              (row) => SubscriptionCreditBalance.fromJson(_map(row, 'balance')),
            )
            .toList(growable: false);
    final pending = _list(wallet['pending_balances'], 'pending_balances')
        .map(
          (row) => PendingSubscriptionRewardBalance.fromJson(
            _map(row, 'pending balance'),
          ),
        )
        .toList(growable: false);
    final referralCode = _optionalString(json['referral_code']);
    final rawShareUrl = _optionalString(json['share_url']);
    final shareUrl = rawShareUrl == null ? null : Uri.tryParse(rawShareUrl);
    if (rawShareUrl != null &&
        (shareUrl == null || !shareUrl.hasScheme || shareUrl.host.isEmpty)) {
      throw const FormatException('Invalid rewards share URL.');
    }
    return SubscriptionRewardsSnapshot(
      referralCode: referralCode,
      shareUrl: shareUrl,
      market: _optionalString(wallet['market']),
      wallet: walletBalances,
      pendingBalances: pending,
      referrals: _list(json['referrals'], 'referrals')
          .map(
            (row) =>
                SubscriptionReferralSummary.fromJson(_map(row, 'referral')),
          )
          .toList(growable: false),
      history: _list(json['history'], 'history')
          .map(
            (row) => SubscriptionCreditTransaction.fromJson(
              _map(row, 'transaction'),
            ),
          )
          .toList(growable: false),
      historyHasMore: _bool(json['history_has_more'], 'history_has_more'),
      loyaltyProgress: SubscriptionLoyaltyProgress.fromJson(
        _map(json['loyalty_progress'], 'loyalty_progress'),
      ),
      redemptionAvailable: _bool(
        json['redemption_available'],
        'redemption_available',
      ),
      redemptionMessage: _string(
        json['redemption_message'],
        'redemption_message',
      ),
    );
  }
}

class SubscriptionCreditBalance {
  const SubscriptionCreditBalance({
    required this.currency,
    required this.availableMinor,
    required this.redeemedMinor,
  });

  final String currency;
  final int availableMinor;
  final int redeemedMinor;

  factory SubscriptionCreditBalance.fromJson(Map<String, dynamic> json) =>
      SubscriptionCreditBalance(
        currency: _currency(json['currency']),
        availableMinor: _int(json['available_minor'], 'available_minor'),
        redeemedMinor: _int(json['redeemed_minor'], 'redeemed_minor'),
      );
}

class PendingSubscriptionRewardBalance {
  const PendingSubscriptionRewardBalance({
    required this.currency,
    required this.pendingMinor,
    required this.configurationPendingCount,
  });

  final String? currency;
  final int? pendingMinor;
  final int configurationPendingCount;

  factory PendingSubscriptionRewardBalance.fromJson(
    Map<String, dynamic> json,
  ) => PendingSubscriptionRewardBalance(
    currency: json['currency'] == null ? null : _currency(json['currency']),
    pendingMinor: json['pending_minor'] == null
        ? null
        : _int(json['pending_minor'], 'pending_minor'),
    configurationPendingCount: _int(
      json['configuration_pending_count'],
      'configuration_pending_count',
    ),
  );
}

class SubscriptionReferralSummary {
  const SubscriptionReferralSummary({
    required this.status,
    required this.attributedAt,
    this.rewardStatus,
    this.rewardCurrency,
    this.rewardMinor,
  });

  final String status;
  final DateTime attributedAt;
  final String? rewardStatus;
  final String? rewardCurrency;
  final int? rewardMinor;

  factory SubscriptionReferralSummary.fromJson(Map<String, dynamic> json) =>
      SubscriptionReferralSummary(
        status: _string(json['status'], 'status'),
        attributedAt: _date(json['attributed_at'], 'attributed_at'),
        rewardStatus: _optionalString(json['reward_status']),
        rewardCurrency: json['reward_currency'] == null
            ? null
            : _currency(json['reward_currency']),
        rewardMinor: json['reward_minor'] == null
            ? null
            : _int(json['reward_minor'], 'reward_minor'),
      );
}

class SubscriptionCreditTransaction {
  const SubscriptionCreditTransaction({
    required this.id,
    required this.currency,
    required this.amountMinor,
    required this.type,
    required this.description,
    required this.createdAt,
  });

  final String id;
  final String currency;
  final int amountMinor;
  final String type;
  final String description;
  final DateTime createdAt;

  factory SubscriptionCreditTransaction.fromJson(Map<String, dynamic> json) =>
      SubscriptionCreditTransaction(
        id: _string(json['id'], 'id'),
        currency: _currency(json['currency']),
        amountMinor: _int(json['amount_minor'], 'amount_minor'),
        type: _string(json['type'], 'type'),
        description: _string(json['description'], 'description'),
        createdAt: _date(json['created_at'], 'created_at'),
      );
}

class SubscriptionLoyaltyProgress {
  const SubscriptionLoyaltyProgress({
    required this.status,
    required this.completedPaidMonths,
    required this.containsWeeklyPeriod,
    required this.milestones,
  });

  final String status;
  final int? completedPaidMonths;
  final bool containsWeeklyPeriod;
  final List<SubscriptionLoyaltyMilestone> milestones;

  factory SubscriptionLoyaltyProgress.fromJson(Map<String, dynamic> json) =>
      SubscriptionLoyaltyProgress(
        status: _string(json['status'], 'status'),
        completedPaidMonths: json['completed_paid_months'] == null
            ? null
            : _int(json['completed_paid_months'], 'completed_paid_months'),
        containsWeeklyPeriod: _bool(
          json['contains_weekly_period'],
          'contains_weekly_period',
        ),
        milestones: _list(json['milestones'], 'milestones')
            .map(
              (row) =>
                  SubscriptionLoyaltyMilestone.fromJson(_map(row, 'milestone')),
            )
            .toList(growable: false),
      );
}

class SubscriptionLoyaltyMilestone {
  const SubscriptionLoyaltyMilestone({
    required this.months,
    required this.monthsRemaining,
    required this.status,
  });

  final int months;
  final int? monthsRemaining;
  final String status;

  factory SubscriptionLoyaltyMilestone.fromJson(Map<String, dynamic> json) =>
      SubscriptionLoyaltyMilestone(
        months: _int(json['months'], 'months'),
        monthsRemaining: json['months_remaining'] == null
            ? null
            : _int(json['months_remaining'], 'months_remaining'),
        status: _string(json['status'], 'status'),
      );
}

class SubscriptionCreditHistoryPage {
  const SubscriptionCreditHistoryPage({
    required this.transactions,
    required this.hasMore,
    this.nextCursor,
  });

  final List<SubscriptionCreditTransaction> transactions;
  final bool hasMore;
  final SubscriptionCreditHistoryCursor? nextCursor;

  factory SubscriptionCreditHistoryPage.fromJson(Map<String, dynamic> json) {
    final rawCursor = json['next_cursor'];
    final cursor = rawCursor == null
        ? null
        : SubscriptionCreditHistoryCursor.fromJson(_map(rawCursor, 'cursor'));
    final page = SubscriptionCreditHistoryPage(
      transactions: _list(json['transactions'], 'transactions')
          .map(
            (row) => SubscriptionCreditTransaction.fromJson(
              _map(row, 'transaction'),
            ),
          )
          .toList(growable: false),
      hasMore: _bool(json['has_more'], 'has_more'),
      nextCursor: cursor,
    );
    if (page.hasMore != (page.nextCursor != null)) {
      throw const FormatException('Invalid rewards history cursor state.');
    }
    return page;
  }
}

class SubscriptionCreditHistoryCursor {
  const SubscriptionCreditHistoryCursor({
    required this.createdAt,
    required this.id,
  });

  final DateTime createdAt;
  final String id;

  factory SubscriptionCreditHistoryCursor.fromJson(Map<String, dynamic> json) =>
      SubscriptionCreditHistoryCursor(
        createdAt: _date(json['created_at'], 'created_at'),
        id: _string(json['id'], 'id'),
      );
}

abstract interface class SubscriptionRewardsRepository {
  Future<SubscriptionRewardsSnapshot> loadSnapshot();

  Future<SubscriptionCreditHistoryPage> loadHistory({
    SubscriptionCreditHistoryCursor? before,
    int pageSize = 50,
  });
}

enum ReferralCodeResult {
  attributed,
  alreadyAttributed,
  notEligible,
  invalidCode,
}

/// Optional trusted capability: the server decides whether an account may
/// attach a referral code. No client-side eligibility claim is authoritative.
abstract interface class ReferralCodeAttributionRepository {
  Future<ReferralCodeResult> attributeReferralCode(String code);
}

Map<String, dynamic> _map(Object? raw, String field) {
  if (raw is Map) return raw.map((key, value) => MapEntry('$key', value));
  throw FormatException('Invalid rewards field: $field.');
}

List<Object?> _list(Object? raw, String field) {
  if (raw is List) return raw.cast<Object?>();
  throw FormatException('Invalid rewards field: $field.');
}

String _string(Object? raw, String field) {
  if (raw is String && raw.trim().isNotEmpty) return raw;
  throw FormatException('Invalid rewards field: $field.');
}

String? _optionalString(Object? raw) {
  if (raw == null) return null;
  if (raw is String && raw.trim().isNotEmpty) return raw;
  throw const FormatException('Invalid optional rewards text.');
}

String _currency(Object? raw) {
  if (raw == 'AED' || raw == 'PKR') return raw as String;
  throw const FormatException('Unsupported rewards currency.');
}

int _int(Object? raw, String field) {
  if (raw is int) return raw;
  if (raw is num && raw.isFinite && raw == raw.roundToDouble()) {
    return raw.toInt();
  }
  throw FormatException('Invalid integer rewards field: $field.');
}

bool _bool(Object? raw, String field) {
  if (raw is bool) return raw;
  throw FormatException('Invalid boolean rewards field: $field.');
}

DateTime _date(Object? raw, String field) {
  if (raw is String) {
    final value = DateTime.tryParse(raw);
    if (value != null) return value.toLocal();
  }
  throw FormatException('Invalid rewards date: $field.');
}
