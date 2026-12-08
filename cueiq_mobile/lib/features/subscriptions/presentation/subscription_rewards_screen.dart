import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/potiq_colors.dart';
import '../../../core/widgets/potiq_page_background.dart';
import '../domain/subscription_rewards.dart';

/// Read-only view of server supplied subscription rewards.
///
/// This screen deliberately exposes no claim or redemption action. Only the
/// trusted repository can report attribution, balances, loyalty state, and
/// whether a store-compliant redemption path is available.
class SubscriptionRewardsScreen extends StatefulWidget {
  const SubscriptionRewardsScreen({super.key, required this.repository});

  final SubscriptionRewardsRepository repository;

  @override
  State<SubscriptionRewardsScreen> createState() =>
      _SubscriptionRewardsScreenState();
}

class _SubscriptionRewardsScreenState extends State<SubscriptionRewardsScreen> {
  static const _pageSize = 25;

  SubscriptionRewardsSnapshot? _snapshot;
  Object? _snapshotError;
  var _loadingSnapshot = true;

  List<SubscriptionCreditTransaction> _transactions = const [];
  SubscriptionCreditHistoryCursor? _nextCursor;
  Object? _historyError;
  var _loadingFirstHistory = true;
  var _loadingMore = false;
  var _historyHasMore = false;
  bool _applyingReferralCode = false;

  @override
  void initState() {
    super.initState();
    _loadInitial();
  }

  Future<void> _loadInitial() async {
    await Future.wait([_loadSnapshot(), _loadFirstHistory()]);
  }

  Future<void> _retryAll() async {
    setState(() {
      _loadingSnapshot = true;
      _loadingFirstHistory = true;
      _snapshotError = null;
      _historyError = null;
    });
    await _loadInitial();
  }

  Future<void> _loadSnapshot() async {
    try {
      final snapshot = await widget.repository.loadSnapshot();
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _snapshotError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _snapshotError = error);
    } finally {
      if (mounted) setState(() => _loadingSnapshot = false);
    }
  }

  Future<void> _loadFirstHistory() async {
    try {
      final page = await widget.repository.loadHistory(pageSize: _pageSize);
      if (!mounted) return;
      setState(() {
        _transactions = page.transactions;
        _nextCursor = page.nextCursor;
        _historyHasMore = page.hasMore;
        _historyError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _historyError = error);
    } finally {
      if (mounted) setState(() => _loadingFirstHistory = false);
    }
  }

  Future<void> _loadMoreHistory() async {
    final cursor = _nextCursor;
    if (_loadingMore || !_historyHasMore || cursor == null) return;
    setState(() {
      _loadingMore = true;
      _historyError = null;
    });
    try {
      final page = await widget.repository.loadHistory(
        before: cursor,
        pageSize: _pageSize,
      );
      if (!mounted) return;
      final knownIds = _transactions.map((item) => item.id).toSet();
      setState(() {
        _transactions = [
          ..._transactions,
          ...page.transactions.where((item) => knownIds.add(item.id)),
        ];
        _nextCursor = page.nextCursor;
        _historyHasMore = page.hasMore;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _historyError = error);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _retryHistory() async {
    if (_transactions.isNotEmpty && _historyHasMore && _nextCursor != null) {
      await _loadMoreHistory();
      return;
    }
    setState(() {
      _loadingFirstHistory = true;
      _historyError = null;
    });
    await _loadFirstHistory();
  }

  Future<ReferralCodeResult> _attributeReferralCode(String code) async {
    final repository = widget.repository;
    if (repository is! ReferralCodeAttributionRepository) {
      throw StateError(
        'Referral-code entry is not configured for this account.',
      );
    }
    if (_applyingReferralCode) return ReferralCodeResult.alreadyAttributed;
    _applyingReferralCode = true;
    try {
      final result = await (repository as ReferralCodeAttributionRepository)
          .attributeReferralCode(code);
      if (!mounted) return result;
      if (result == ReferralCodeResult.attributed) {
        await _loadSnapshot();
      }
      return result;
    } finally {
      _applyingReferralCode = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = _snapshot;
    return Scaffold(
      appBar: AppBar(title: const Text('Subscription rewards')),
      body: PotiqPageBackground(
        child: SafeArea(
          child: _loadingSnapshot && snapshot == null
              ? Center(
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 320),
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: PotiqColors.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: PotiqColors.borderSubtle),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(
                          key: Key('rewards-loading'),
                          color: PotiqColors.emerald,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Loading subscription rewards…',
                          key: const Key('rewards-loading-message'),
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: PotiqColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                )
              : snapshot == null
              ? _SnapshotFailure(message: _errorMessage(), onRetry: _retryAll)
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                  children: [
                    _WalletSection(snapshot: snapshot),
                    const SizedBox(height: 12),
                    _PendingSection(balances: snapshot.pendingBalances),
                    const SizedBox(height: 12),
                    _ReferralSection(
                      snapshot: snapshot,
                      canEnterCode:
                          widget.repository
                              is ReferralCodeAttributionRepository,
                      onEnterCode: _attributeReferralCode,
                    ),
                    const SizedBox(height: 12),
                    _LoyaltySection(progress: snapshot.loyaltyProgress),
                    const SizedBox(height: 12),
                    _RedemptionSection(snapshot: snapshot),
                    const SizedBox(height: 12),
                    _HistorySection(
                      transactions: _transactions,
                      loading: _loadingFirstHistory,
                      loadingMore: _loadingMore,
                      hasMore: _historyHasMore,
                      error: _historyError,
                      onLoadMore: _loadMoreHistory,
                      onRetry: _retryHistory,
                    ),
                    if (_snapshotError != null) ...[
                      const SizedBox(height: 10),
                      _InlineError(
                        message: _errorMessage(),
                        onRetry: _retryAll,
                        key: const Key('rewards-snapshot-retry'),
                      ),
                    ],
                  ],
                ),
        ),
      ),
    );
  }
}

class _WalletSection extends StatelessWidget {
  const _WalletSection({required this.snapshot});
  final SubscriptionRewardsSnapshot snapshot;

  @override
  Widget build(BuildContext context) => _RewardsCard(
    title: 'Credit wallet',
    icon: Icons.account_balance_wallet_outlined,
    child: snapshot.wallet.isEmpty
        ? const _EmptyMessage(
            key: Key('rewards-wallet-empty'),
            message: 'No subscription credits yet.',
          )
        : Column(
            children: [
              for (var index = 0; index < snapshot.wallet.length; index++) ...[
                if (index > 0) const Divider(height: 18),
                _BalanceRow(balance: snapshot.wallet[index]),
              ],
            ],
          ),
  );
}

class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.balance});
  final SubscriptionCreditBalance balance;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              balance.currency,
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Available subscription credit',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
            Text(
              'Previously redeemed: ${_formatMinor(balance.redeemedMinor, balance.currency)}',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
          ],
        ),
      ),
      Text(
        _formatMinor(balance.availableMinor, balance.currency),
        key: Key('rewards-balance-${balance.currency}'),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          color: balance.availableMinor < 0
              ? PotiqColors.danger
              : PotiqColors.emerald,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _PendingSection extends StatelessWidget {
  const _PendingSection({required this.balances});
  final List<PendingSubscriptionRewardBalance> balances;

  @override
  Widget build(BuildContext context) => _RewardsCard(
    title: 'Pending rewards',
    icon: Icons.hourglass_bottom_rounded,
    child: balances.isEmpty
        ? const _EmptyMessage(
            key: Key('rewards-pending-empty'),
            message: 'No pending rewards.',
          )
        : Column(
            children: [
              for (var index = 0; index < balances.length; index++) ...[
                if (index > 0) const Divider(height: 18),
                _PendingBalanceRow(balance: balances[index]),
              ],
            ],
          ),
  );
}

class _PendingBalanceRow extends StatelessWidget {
  const _PendingBalanceRow({required this.balance});
  final PendingSubscriptionRewardBalance balance;

  @override
  Widget build(BuildContext context) {
    final isUnconfigured = balance.configurationPendingCount > 0;
    final amount = balance.pendingMinor;
    final currency = balance.currency;
    final description = isUnconfigured
        ? '${balance.configurationPendingCount} reward item(s) await configuration.'
        : amount == null || currency == null
        ? 'Amount and currency have not been configured.'
        : 'Pending reward total';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.schedule_outlined,
          color: PotiqColors.warning,
          size: 20,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isUnconfigured ? 'Awaiting configuration' : 'Pending',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 2),
              Text(
                description,
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: PotiqColors.textSecondary),
              ),
            ],
          ),
        ),
        if (amount != null && currency != null)
          Text(
            _formatMinor(amount, currency),
            style: Theme.of(context).textTheme.titleSmall
                ?.copyWith(color: PotiqColors.warning),
          ),
      ],
    );
  }
}

class _ReferralSection extends StatefulWidget {
  const _ReferralSection({
    required this.snapshot,
    required this.canEnterCode,
    required this.onEnterCode,
  });
  final SubscriptionRewardsSnapshot snapshot;
  final bool canEnterCode;
  final Future<ReferralCodeResult> Function(String code) onEnterCode;

  @override
  State<_ReferralSection> createState() => _ReferralSectionState();
}

class _ReferralSectionState extends State<_ReferralSection> {
  final _referralController = TextEditingController();
  bool _submittingCode = false;
  String? _codeMessage;
  bool _codeError = false;

  @override
  void dispose() {
    _referralController.dispose();
    super.dispose();
  }

  Future<void> _submitReferralCode() async {
    if (_submittingCode) return;
    final code = _referralController.text.trim().toUpperCase();
    setState(() {
      _submittingCode = true;
      _codeMessage = null;
      _codeError = false;
    });
    try {
      final result = await widget.onEnterCode(code);
      if (!mounted) return;
      setState(() {
        _codeMessage = switch (result) {
          ReferralCodeResult.attributed => 'Referral recorded. PotIQ will verify any trial or reward eligibility.',
          ReferralCodeResult.alreadyAttributed =>
            'A referral is already attached to this account.',
          ReferralCodeResult.notEligible => 'Referral codes are available only to eligible new customers before a qualifying subscription.',
          ReferralCodeResult.invalidCode => 'That code was not recognized. Check the 12-character code and try again.',
        };
        _codeError = result != ReferralCodeResult.attributed;
        if (result == ReferralCodeResult.attributed) {
          _referralController.clear();
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _codeMessage = '$error';
        _codeError = true;
      });
    } finally {
      if (mounted) setState(() => _submittingCode = false);
    }
  }

  Future<void> _copy(String value, String label) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$label copied')));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not copy. Try again.')),
      );
    }
  }

  bool _isSafeReferralUrl(Uri? uri) =>
      uri != null &&
      uri.scheme.toLowerCase() == 'https' &&
      const {'www.potiq.ae', 'potiq.ae'}.contains(uri.host.toLowerCase()) &&
      uri.userInfo.isEmpty;

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    final code = snapshot.referralCode?.trim();
    final hasCode = code != null && code.isNotEmpty;
    final safeUrl = _isSafeReferralUrl(snapshot.shareUrl)
        ? snapshot.shareUrl
        : null;
    return _RewardsCard(
      title: 'Referral activity',
      icon: Icons.group_add_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (widget.canEnterCode) ...[
            const Text(
              'Have a referral code?',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              'Eligible new accounts can enter a code before subscribing. PotIQ checks eligibility securely; no discount or reward is promised here.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('rewards-enter-referral-code'),
                    controller: _referralController,
                    enabled: !_submittingCode,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    enableSuggestions: false,
                    maxLength: 12,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[A-Fa-f0-9]')),
                      LengthLimitingTextInputFormatter(12),
                    ],
                    decoration: const InputDecoration(
                      labelText: '12-character code',
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const Key('rewards-submit-referral-code'),
                  onPressed: _submittingCode ? null : _submitReferralCode,
                  child: _submittingCode
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Apply'),
                ),
              ],
            ),
            if (_codeMessage case final message?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  message,
                  key: const Key('rewards-referral-code-result'),
                  style: TextStyle(
                    color: _codeError
                        ? PotiqColors.textSecondary
                        : PotiqColors.emerald,
                  ),
                ),
              ),
            const Divider(height: 24),
          ],
          if (hasCode || snapshot.shareUrl != null) ...[
            Text(
              'Invite friends',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            Text(
              'Share your code or link. Referral rewards are confirmed only after the qualifying subscription is verified.',
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
            if (hasCode) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: PotiqColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PotiqColors.emerald.withAlpha(90)),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.confirmation_number_outlined,
                      color: PotiqColors.emerald,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SelectableText(
                        code,
                        key: const Key('rewards-own-referral-code'),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          letterSpacing: 1.3,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (hasCode)
                  OutlinedButton.icon(
                    key: const Key('rewards-copy-referral-code'),
                    onPressed: () => _copy(code, 'Referral code'),
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Copy code'),
                  ),
                if (safeUrl != null)
                  OutlinedButton.icon(
                    key: const Key('rewards-copy-referral-link'),
                    onPressed: () => _copy(safeUrl.toString(), 'Referral link'),
                    icon: const Icon(Icons.link_rounded, size: 18),
                    label: const Text('Copy invite link'),
                  ),
              ],
            ),
            if (snapshot.shareUrl != null && safeUrl == null)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'The referral link is unavailable because its address could not be verified.',
                  key: Key('rewards-referral-link-unavailable'),
                  style: TextStyle(color: PotiqColors.textSecondary),
                ),
              ),
            const Divider(height: 24),
          ],
          if (snapshot.referrals.isEmpty)
            const _EmptyMessage(
              key: Key('rewards-referrals-empty'),
              message: 'No referral attributions are recorded yet.',
            )
          else
            Column(
              children: [
                for (var index = 0; index < snapshot.referrals.length; index++)
                  _ReferralRow(referral: snapshot.referrals[index]),
              ],
            ),
        ],
      ),
    );
  }
}

class _ReferralRow extends StatelessWidget {
  const _ReferralRow({required this.referral});
  final SubscriptionReferralSummary referral;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.person_outline, color: PotiqColors.emerald, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Attributed ${_formatDate(referral.attributedAt)}',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 2),
              Text(
                'Status: ${_statusLabel(referral.status)}',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: PotiqColors.textSecondary),
              ),
              if (referral.rewardStatus != null)
                Text(
                  'Reward: ${_statusLabel(referral.rewardStatus!)}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: PotiqColors.textSecondary),
                ),
            ],
          ),
        ),
        if (referral.rewardMinor != null && referral.rewardCurrency != null)
          Text(
            _formatMinor(referral.rewardMinor!, referral.rewardCurrency!),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: PotiqColors.emerald,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
    ),
  );
}

class _LoyaltySection extends StatelessWidget {
  const _LoyaltySection({required this.progress});
  final SubscriptionLoyaltyProgress progress;

  @override
  Widget build(BuildContext context) => _RewardsCard(
    title: 'Loyalty progress',
    icon: Icons.loyalty_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _statusLabel(progress.status),
          key: const Key('rewards-loyalty-status'),
          style: Theme.of(context).textTheme.titleSmall
              ?.copyWith(color: PotiqColors.emerald),
        ),
        if (progress.completedPaidMonths != null) ...[
          const SizedBox(height: 4),
          Text(
            '${progress.completedPaidMonths} completed paid month(s)',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: PotiqColors.textSecondary),
          ),
        ],
        if (progress.containsWeeklyPeriod) ...[
          const SizedBox(height: 4),
          const Text(
            'This history includes a weekly subscription period; monthly progress follows the rewards service policy.',
            style: TextStyle(color: PotiqColors.textSecondary),
          ),
        ],
        if (progress.completedPaidMonths == null && progress.milestones.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Paid-month progress is not available yet.',
              style: TextStyle(color: PotiqColors.textSecondary),
            ),
          ),
        if (progress.milestones.isNotEmpty) ...[
          const SizedBox(height: 10),
          for (var index = 0; index < progress.milestones.length; index++)
            _LoyaltyMilestone(
              milestone: progress.milestones[index],
              completedPaidMonths: progress.completedPaidMonths,
            ),
        ],
      ],
    ),
  );
}

class _LoyaltyMilestone extends StatelessWidget {
  const _LoyaltyMilestone({
    required this.milestone,
    required this.completedPaidMonths,
  });

  final SubscriptionLoyaltyMilestone milestone;
  final int? completedPaidMonths;

  @override
  Widget build(BuildContext context) {
    final remaining = milestone.monthsRemaining;
    final hasProgress = remaining != null && completedPaidMonths != null;
    final completed = hasProgress
        ? (milestone.months - remaining).clamp(0, milestone.months)
        : null;
    final fraction = hasProgress && milestone.months > 0
        ? completed! / milestone.months
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${milestone.months}-month milestone',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              Flexible(
                child: Text(
                  _statusLabel(milestone.status),
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.labelSmall
                      ?.copyWith(color: PotiqColors.textSecondary),
                ),
              ),
            ],
          ),
          if (fraction != null) ...[
            const SizedBox(height: 5),
            LinearProgressIndicator(
              key: Key('rewards-milestone-${milestone.months}'),
              value: fraction,
              minHeight: 5,
              color: PotiqColors.emerald,
              backgroundColor: PotiqColors.emeraldSoft,
              borderRadius: BorderRadius.circular(8),
            ),
            const SizedBox(height: 3),
            Text(
              '$completed/${milestone.months} months · ${remaining == 0 ? 'No months remaining' : '$remaining remaining'}',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
          ] else
            Text(
              'Progress details are not available.',
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: PotiqColors.textSecondary),
            ),
        ],
      ),
    );
  }
}

class _RedemptionSection extends StatelessWidget {
  const _RedemptionSection({required this.snapshot});
  final SubscriptionRewardsSnapshot snapshot;

  @override
  Widget build(BuildContext context) => _RewardsCard(
    title: 'Redemption',
    icon: Icons.storefront_outlined,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              snapshot.redemptionAvailable
                  ? Icons.check_circle_outline
                  : Icons.info_outline,
              color: snapshot.redemptionAvailable
                  ? PotiqColors.emerald
                  : PotiqColors.textSecondary,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                snapshot.redemptionAvailable
                    ? 'Rewards service reports redemption availability'
                    : 'Redemption is not currently available',
                key: const Key('rewards-redemption-status'),
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          snapshot.redemptionMessage,
          key: const Key('rewards-redemption-message'),
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: PotiqColors.textSecondary),
        ),
        if (snapshot.redemptionAvailable) ...[
          const SizedBox(height: 6),
          const Text(
            'This screen is read-only; use only a verified platform-approved redemption flow when one is provided.',
            style: TextStyle(color: PotiqColors.textSecondary),
          ),
        ],
      ],
    ),
  );
}

class _HistorySection extends StatelessWidget {
  const _HistorySection({
    required this.transactions,
    required this.loading,
    required this.loadingMore,
    required this.hasMore,
    required this.error,
    required this.onLoadMore,
    required this.onRetry,
  });

  final List<SubscriptionCreditTransaction> transactions;
  final bool loading;
  final bool loadingMore;
  final bool hasMore;
  final Object? error;
  final Future<void> Function() onLoadMore;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => _RewardsCard(
    title: 'Credit history',
    icon: Icons.receipt_long_outlined,
    child: loading && transactions.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: CircularProgressIndicator(color: PotiqColors.emerald),
            ),
          )
        : Column(
            children: [
              if (transactions.isEmpty && error == null)
                const _EmptyMessage(
                  key: Key('rewards-history-empty'),
                  message: 'No reward transactions recorded yet.',
                ),
              for (var index = 0; index < transactions.length; index++)
                _TransactionRow(transaction: transactions[index]),
              if (error != null)
                _InlineError(
                  message: _errorMessage(),
                  onRetry: onRetry,
                  key: const Key('rewards-history-retry'),
                ),
              if (hasMore && error == null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: OutlinedButton.icon(
                    key: const Key('rewards-load-more'),
                    onPressed: loadingMore ? null : onLoadMore,
                    icon: loadingMore
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: PotiqColors.emerald,
                            ),
                          )
                        : const Icon(Icons.expand_more),
                    label: Text(loadingMore ? 'Loading…' : 'Load more'),
                  ),
                ),
            ],
          ),
  );
}

class _TransactionRow extends StatelessWidget {
  const _TransactionRow({required this.transaction});
  final SubscriptionCreditTransaction transaction;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          transaction.amountMinor < 0
              ? Icons.remove_circle_outline
              : Icons.add_circle_outline,
          color: transaction.amountMinor < 0
              ? PotiqColors.danger
              : PotiqColors.emerald,
          size: 19,
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                transaction.description,
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 2),
              Text(
                '${_statusLabel(transaction.type)} · ${_formatDate(transaction.createdAt)}',
                style: Theme.of(context).textTheme.labelSmall
                    ?.copyWith(color: PotiqColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          _formatMinor(transaction.amountMinor, transaction.currency),
          key: Key('rewards-transaction-${transaction.id}'),
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: transaction.amountMinor < 0
                ? PotiqColors.danger
                : PotiqColors.emerald,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

class _RewardsCard extends StatelessWidget {
  const _RewardsCard({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    color: PotiqColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: PotiqColors.borderSubtle),
    ),
    child: Padding(
      padding: const EdgeInsets.all(15),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: PotiqColors.emerald, size: 20),
              const SizedBox(width: 9),
              Text(title, style: Theme.of(context).textTheme.titleMedium),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    ),
  );
}

class _EmptyMessage extends StatelessWidget {
  const _EmptyMessage({super.key, required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.centerLeft,
    child: Text(
      message,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: PotiqColors.textSecondary),
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({super.key, required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(11),
    decoration: BoxDecoration(
      color: PotiqColors.canvas,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: PotiqColors.borderSubtle),
    ),
    child: Row(
      children: [
        const Icon(Icons.cloud_off_outlined, color: PotiqColors.warning),
        const SizedBox(width: 8),
        Expanded(
          child: Text(message, style: Theme.of(context).textTheme.bodySmall),
        ),
        TextButton(
          key: const Key('rewards-inline-retry-button'),
          onPressed: onRetry,
          child: const Text('Retry'),
        ),
      ],
    ),
  );
}

class _SnapshotFailure extends StatelessWidget {
  const _SnapshotFailure({required this.message, required this.onRetry});
  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, color: PotiqColors.warning),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          FilledButton.icon(
            key: const Key('rewards-retry'),
            onPressed: onRetry,
            icon: const Icon(Icons.refresh),
            label: const Text('Retry'),
          ),
        ],
      ),
    ),
  );
}

String _errorMessage() =>
    'PotIQ could not load subscription rewards. Try again when connected.';

String _formatMinor(int value, String currency) {
  final absolute = value.abs();
  final whole = absolute ~/ 100;
  final grouped = whole.toString().replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  final decimals = (absolute % 100).toString().padLeft(2, '0');
  final sign = value < 0 ? '−' : '';
  return '$sign$currency $grouped.$decimals';
}

String _formatDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${date.day} ${months[date.month - 1]} ${date.year}';
}

String _statusLabel(String status) => status
    .split(RegExp(r'[_\s]+'))
    .where((part) => part.isNotEmpty)
    .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
    .join(' ');
