import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import 'domain/premium_entitlement.dart';
import 'data/free_trial_repository.dart'
    show FreeTrialClaim, FreeTrialClaimStatus;

/// Store-catalog-driven Premium offer and entitlement status.
///
/// This screen never supplies prices, trial eligibility or entitlement state
/// itself. Those must come from a configured store and trusted repository.
class PremiumScreen extends StatefulWidget {
  const PremiumScreen({
    super.key,
    required this.repository,
    this.requiredFeature,
    this.trialActivitySummary,
    this.showContinueFree = true,
    this.claimAccountTrial,
    this.accountTrialOnboarding = false,
    this.expiredAccountTrialConversion = false,
  });

  final PremiumSubscriptionRepository repository;
  final PremiumFeature? requiredFeature;
  final String? trialActivitySummary;
  final bool showContinueFree;
  final Future<FreeTrialClaim> Function()? claimAccountTrial;

  /// Shows the post-registration choice. This path never loads or starts store
  /// billing; the user can continue free or explicitly claim the server trial.
  final bool accountTrialOnboarding;

  /// Shows the normal store plans after the complimentary account trial ends.
  final bool expiredAccountTrialConversion;

  @override
  State<PremiumScreen> createState() => _PremiumScreenState();
}

class _PremiumScreenState extends State<PremiumScreen> {
  late Future<_PremiumViewState> _state;
  String? _selectedProductId;
  bool _acceptedTerms = false;
  bool _busy = false;
  bool _accountTrialClaimCompleted = false;

  @override
  void initState() {
    super.initState();
    _state = _load();
  }

  Future<_PremiumViewState> _load() async {
    final entitlementFuture = widget.repository.refreshEntitlement();
    final productsFuture = widget.accountTrialOnboarding
        ? Future<List<PremiumProduct>>.value(const [])
        : widget.repository.loadProducts();
    final results = await Future.wait<Object>([
      productsFuture,
      entitlementFuture,
    ]);
    final products = results[0] as List<PremiumProduct>;
    if (!widget.accountTrialOnboarding && _selectedProductId == null) {
      final available = products
          .where((product) => product.hasCompleteDisclosure)
          .toList(growable: false);
      final annual = available
          .where(
            (product) => product.billingPeriod == PremiumBillingPeriod.annual,
          )
          .toList(growable: false);
      final monthly = available
          .where(
            (product) => product.billingPeriod == PremiumBillingPeriod.monthly,
          )
          .toList(growable: false);
      final preferred = annual.isNotEmpty
          ? annual.first
          : monthly.isNotEmpty
          ? monthly.first
          : available.isNotEmpty
          ? available.first
          : null;
      _selectedProductId = preferred?.id;
    }
    return _PremiumViewState(
      products: products,
      entitlement: results[1] as PremiumEntitlement,
    );
  }

  Future<void> _reload() async {
    setState(() {
      _busy = false;
      _acceptedTerms = false;
      _selectedProductId = null;
      _state = _load();
    });
  }

  Future<void> _purchase(PremiumProduct product) async {
    if (_busy || !_acceptedTerms || !product.hasCompleteDisclosure) return;
    setState(() => _busy = true);
    try {
      await widget.repository.purchase(product.id);
      final entitlement = await widget.repository.refreshEntitlement();
      if (!mounted) return;
      setState(() {
        _state = _state.then(
          (current) => _PremiumViewState(
            products: current.products,
            entitlement: entitlement,
          ),
        );
        _busy = false;
      });
      if (!entitlement.hasPremiumAccess) {
        _showMessage(
          'The store transaction is awaiting trusted verification. Premium access has not been granted yet.',
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(
        'Purchase could not be completed. No Premium access was granted.',
      );
    }
  }

  Future<void> _claimTrial() async {
    final claim = widget.claimAccountTrial;
    if (_busy || claim == null) return;
    setState(() => _busy = true);
    try {
      // The claim response is informational only. Access is always decided by
      // a fresh server-owned entitlement read.
      final result = await claim();
      final entitlement = await widget.repository.refreshEntitlement();
      if (!mounted) return;
      setState(() {
        _state = _state.then(
          (current) => _PremiumViewState(
            products: current.products,
            entitlement: entitlement,
          ),
        );
        _busy = false;
        _accountTrialClaimCompleted =
            entitlement.hasPremiumAccess ||
            result.status == FreeTrialClaimStatus.alreadyClaimed ||
            result.status == FreeTrialClaimStatus.notEligible ||
            result.status == FreeTrialClaimStatus.started ||
            result.status == FreeTrialClaimStatus.alreadyPremium;
      });
      if (widget.accountTrialOnboarding && entitlement.hasPremiumAccess) {
        Navigator.of(context).pop(true);
        return;
      }
      if (!entitlement.hasPremiumAccess) {
        final message = switch (result.status) {
          FreeTrialClaimStatus.alreadyClaimed => 'This account has already used its complimentary trial. No Premium access was granted.',
          FreeTrialClaimStatus.notEligible => 'This account is not eligible for the complimentary trial. No Premium access was granted.',
          FreeTrialClaimStatus.started || FreeTrialClaimStatus.alreadyPremium => 'The claim was received, but Premium is awaiting trusted verification. No access has been granted yet.',
        };
        _showMessage(message);
      } else {
        _showMessage('The server verified your Premium access.');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(
        'The complimentary trial could not be verified. No Premium access was granted.',
      );
    }
  }

  Future<void> _restore() => _runStoreAction(
    widget.repository.restorePurchases,
    successMessage:
        'Restore request submitted. Checking verified Premium status…',
  );

  Future<void> _manage() => _runStoreAction(
    widget.repository.manageSubscription,
    successMessage: 'Opened subscription management.',
  );

  Future<void> _runStoreAction(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      await _reload();
      if (!mounted) return;
      _showMessage(successMessage);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _showMessage(
        'Store billing is not available. No entitlement was changed.',
      );
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('PotIQ Premium')),
      body: PotiqPageBackground(
        child: FutureBuilder<_PremiumViewState>(
          future: _state,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done || _busy) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _FreePremiumComparison(),
                    if (widget.claimAccountTrial != null) ...[
                      const SizedBox(height: 12),
                      _AccountTrialOffer(onClaim: _claimTrial),
                    ],
                    if (widget.showContinueFree)
                      OutlinedButton(
                        key: const Key('premium-continue-free'),
                        onPressed: () => Navigator.of(context).maybePop(),
                        child: const Text('Continue Free'),
                      ),
                    _UnavailableMessage(
                      title: 'Premium status unavailable',
                      message: 'Premium status could not be verified. No Premium access has been granted.',
                      contextMessage: _featureContext(widget.requiredFeature),
                      onRetry: _reload,
                      onRestore: _restore,
                      onManage: _manage,
                    ),
                  ],
                ),
              );
            }

            final value = snapshot.data!;
            if (widget.accountTrialOnboarding) {
              return _buildAccountTrialOnboarding(value);
            }
            final products = value.products
                .where((product) => product.hasCompleteDisclosure)
                .toList(growable: false);
            final selectedProducts = products.where(
              (product) => product.id == _selectedProductId,
            );
            final selected = selectedProducts.isEmpty
                ? null
                : selectedProducts.first;
            final catalogUnavailable =
                value.entitlement.access == PremiumAccess.unavailable &&
                products.isEmpty;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
              children: [
                Text(
                  widget.expiredAccountTrialConversion
                      ? 'Your Premium trial has ended'
                      : value.entitlement.hasPremiumAccess
                      ? 'Premium is active'
                      : 'PotIQ Premium',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                Text(_statusMessage(value.entitlement)),
                const SizedBox(height: 14),
                _FreePremiumComparison(
                  trialActivitySummary:
                      value.entitlement.access == PremiumAccess.activeTrial
                      ? widget.trialActivitySummary
                      : null,
                ),
                if (_shouldOfferAccountTrial(value.entitlement) &&
                    !_accountTrialClaimCompleted) ...[
                  const SizedBox(height: 12),
                  _AccountTrialOffer(onClaim: _claimTrial),
                ],
                if (widget.requiredFeature != null && !catalogUnavailable) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Unlock ${_featureName(widget.requiredFeature!)} with PotIQ Premium.',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ],
                if (value.entitlement.expiresAt != null) ...[
                  const SizedBox(height: 5),
                  Text(
                    'Access through ${MaterialLocalizations.of(context).formatMediumDate(value.entitlement.expiresAt!)}',
                  ),
                ],
                if (value.entitlement.planId != null) ...[
                  const SizedBox(height: 4),
                  Text('Plan: ${value.entitlement.planId}'),
                ],
                if (value.entitlement.willRenew != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    value.entitlement.willRenew!
                        ? 'Store auto-renewal is active.'
                        : 'Store reports that this subscription will not renew.',
                  ),
                ],
                const SizedBox(height: 18),
                if (widget.showContinueFree) ...[
                  const SizedBox(height: 12),
                  OutlinedButton(
                    key: const Key('premium-continue-free'),
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).maybePop(),
                    child: const Text('Continue Free'),
                  ),
                ],
                if (catalogUnavailable)
                  _UnavailableMessage(
                    message: 'Store products and secure purchase verification are not configured. No price or trial can be shown yet.',
                    contextMessage: _featureContext(widget.requiredFeature),
                    onRetry: _reload,
                    onRestore: _restore,
                    onManage: _manage,
                  )
                else ...[
                  const SizedBox(height: 16),
                  Text(
                    'Choose a plan',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 8),
                  if (products.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text(
                          'No complete store offers are currently available. Pricing and trial eligibility are not assumed.',
                        ),
                      ),
                    )
                  else
                    for (final product in products)
                      _PlanCard(
                        product: product,
                        selected: product.id == _selectedProductId,
                        onTap: () => setState(() {
                          _selectedProductId = product.id;
                          _acceptedTerms = false;
                        }),
                      ),
                  if (selected != null) ...[
                    const SizedBox(height: 8),
                    _PurchaseDisclosure(product: selected),
                    CheckboxListTile(
                      key: const Key('premium-accept-terms'),
                      value: _acceptedTerms,
                      onChanged: _busy
                          ? null
                          : (accepted) => setState(
                              () => _acceptedTerms = accepted ?? false,
                            ),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'I agree to the selected subscription terms and will confirm in the official store.',
                      ),
                    ),
                    FilledButton(
                      key: const Key('premium-purchase'),
                      onPressed: _acceptedTerms && !_busy
                          ? () => _purchase(selected)
                          : null,
                      child: Text(
                        'Continue with ${selected.billingFrequency} plan',
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    key: const Key('premium-restore'),
                    onPressed: _busy ? null : _restore,
                    icon: const Icon(Icons.restore),
                    label: const Text('Restore purchases'),
                  ),
                  TextButton.icon(
                    key: const Key('premium-manage'),
                    onPressed: _busy ? null : _manage,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Manage subscription'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'A store purchase alone does not grant Premium. Access begins only after trusted verification.',
                    style: TextStyle(color: PotiqColors.textSecondary),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildAccountTrialOnboarding(_PremiumViewState value) {
    final trialAlreadyUsed =
        value.entitlement.planId == 'complimentary_account_trial' ||
        value.entitlement.hasPremiumAccess;
    final canClaim = !trialAlreadyUsed && widget.claimAccountTrial != null;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            children: [
              Text(
                'Welcome to PotIQ',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Choose how you would like to play. No payment details are needed to continue.',
              ),
              const SizedBox(height: 14),
              const _FreePremiumComparison(),
              if (canClaim) ...[
                const SizedBox(height: 12),
                _AccountTrialOffer(
                  onClaim: _claimTrial,
                  claimCompleted: _accountTrialClaimCompleted,
                  onboarding: true,
                  showButton: false,
                ),
              ] else if (value.entitlement.planId ==
                  'complimentary_account_trial') ...[
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(_statusMessage(value.entitlement)),
                  ),
                ),
              ],
              if (value.entitlement.access == PremiumAccess.unavailable ||
                  value.entitlement.access == PremiumAccess.unverified)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Trial eligibility is checked securely when you choose the offer. If verification is unavailable, you can continue with Free access.',
                    style: TextStyle(color: PotiqColors.textSecondary),
                  ),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (canClaim)
                  FilledButton.icon(
                    key: const Key('premium-claim-account-trial'),
                    onPressed: _busy || _accountTrialClaimCompleted
                        ? null
                        : _claimTrial,
                    icon: const Icon(Icons.workspace_premium_outlined),
                    label: const Text('Start complimentary Premium trial'),
                  ),
                if (widget.showContinueFree)
                  OutlinedButton(
                    key: const Key('premium-continue-free'),
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).maybePop(false),
                    child: const Text('Continue Free'),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  String _statusMessage(PremiumEntitlement entitlement) =>
      switch (entitlement.access) {
        PremiumAccess.unavailable =>
          'Purchases are not configured for this app version.',
        PremiumAccess.unverified => 'The store transaction has not been verified. Premium access is not granted.',
        PremiumAccess.none => 'No Premium subscription is active.',
        PremiumAccess.activeTrial =>
          entitlement.planId == 'complimentary_account_trial'
              ? _complimentaryTrialStatus(entitlement)
              : 'Your verified Premium trial is active.',
        PremiumAccess.activePaid =>
          'Your verified Premium subscription is active.',
        PremiumAccess.activeGracePeriod => 'Your store has confirmed a Premium billing grace period. Access remains active through the displayed expiry date.',
        PremiumAccess.billingRetry => 'The store reports a billing retry. Premium access is not active unless the store confirms a grace period.',
        PremiumAccess.expired =>
          entitlement.planId == 'complimentary_account_trial'
              ? 'Your complimentary PotIQ account trial has ended. Your saved Premium history remains available.'
              : 'Your verified Premium subscription has expired. Your saved match history remains available.',
        PremiumAccess.refunded => 'The store reports that this subscription was refunded. Premium access is no longer active; saved history is preserved.',
        PremiumAccess.revoked => 'The verified Premium subscription is no longer active. Your saved match history is preserved.',
      };

  bool _shouldOfferAccountTrial(PremiumEntitlement entitlement) =>
      !entitlement.hasPremiumAccess &&
      entitlement.planId != 'complimentary_account_trial' &&
      !widget.expiredAccountTrialConversion &&
      widget.claimAccountTrial != null;

  String _complimentaryTrialStatus(PremiumEntitlement entitlement) {
    final start = entitlement.trialStartedAt;
    final expiry = entitlement.expiresAt;
    final days = start == null || expiry == null
        ? null
        : expiry.difference(start).inDays;
    return days == null
        ? 'Your complimentary PotIQ account Premium trial is active.'
        : 'Your complimentary PotIQ account Premium trial is active for $days days. It does not renew.';
  }
}

class _AccountTrialOffer extends StatelessWidget {
  const _AccountTrialOffer({
    required this.onClaim,
    this.claimCompleted = false,
    this.onboarding = false,
    this.showButton = true,
  });

  final VoidCallback onClaim;
  final bool claimCompleted;
  final bool onboarding;
  final bool showButton;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: PotiqColors.borderSubtle),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Complimentary Premium trial',
              style: TextStyle(
                color: PotiqColors.emerald,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'No card, payment details, or store authorization required. Eligible accounts receive 14 days; accounts with server-verified referral attribution receive 21 days. This complimentary PotIQ entitlement does not renew or start a paid subscription. It is separate from any Apple or Google introductory offer, which is governed by that store.',
            ),
            const SizedBox(height: 12),
            if (showButton)
              FilledButton.icon(
                key: const Key('premium-claim-account-trial'),
                onPressed: claimCompleted ? null : onClaim,
                icon: const Icon(Icons.workspace_premium_outlined),
                label: Text(
                  onboarding
                      ? 'Start complimentary Premium trial'
                      : 'Claim complimentary trial',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.product,
    required this.selected,
    required this.onTap,
  });

  final PremiumProduct product;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: selected ? PotiqColors.emerald : PotiqColors.borderSubtle,
          width: selected ? 1.5 : 1,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: ListTile(
        key: Key('premium-plan-${product.billingPeriod.name}'),
        onTap: onTap,
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? PotiqColors.emerald : null,
        ),
        title: Text(product.billingFrequency),
        subtitle: Text(
          product.offersApprovedTrial
              ? '${product.trialDurationDays}-day trial, then ${product.localizedPrice} ${product.billingFrequency.toLowerCase()}'
              : '${product.localizedPrice} · ${product.billingFrequency}',
        ),
        trailing: product.offersApprovedTrial
            ? const Icon(Icons.workspace_premium, color: PotiqColors.emerald)
            : null,
      ),
    );
  }
}

class _PurchaseDisclosure extends StatelessWidget {
  const _PurchaseDisclosure({required this.product});

  final PremiumProduct product;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final firstBillDate = product.offersApprovedTrial
        ? now.add(Duration(days: product.trialDurationDays!))
        : now;
    final formattedDate = MaterialLocalizations.of(context)
        .formatMediumDate(firstBillDate);
    final period = product.billingFrequency.toLowerCase();
    final billingDisclosure = product.offersApprovedTrial
        ? 'No charge today. Expected first charge on $formattedDate: ${product.localizedPrice} per $period. The plan auto-renews at ${product.localizedPrice} per $period unless cancelled before renewal.'
        : 'First charge expected today: ${product.localizedPrice} per $period. The plan auto-renews at ${product.localizedPrice} per $period unless cancelled.';

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              billingDisclosure,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text(product.renewalDisclosure),
            const SizedBox(height: 6),
            Text(product.cancellationInstructions),
            if (product.offersApprovedTrial) ...[
              const SizedBox(height: 6),
              Text(
                'The store reports that you are eligible for a ${product.trialDurationDays}-day free trial. The official store confirmation sheet determines the final offer and first charge.',
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FreePremiumComparison extends StatelessWidget {
  const _FreePremiumComparison({this.trialActivitySummary});

  final String? trialActivitySummary;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose how to play',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            SizedBox(height: 8),
            Text('FREE'),
            Text('• Standard Snooker and Doubles scoring'),
            Text('• Basic history for those modes'),
            Text('• Essential account and privacy controls'),
            SizedBox(height: 12),
            Text(
              'PREMIUM',
              style: TextStyle(
                color: PotiqColors.emerald,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text('• All available game modes'),
            Text('• Live multiplayer, QR joining and shared scoring'),
            Text('• Advanced statistics and performance insights'),
            Text('• Rankings, Friends and community features as available'),
            if (trialActivitySummary?.trim().isNotEmpty == true) ...[
              SizedBox(height: 12),
              Text(trialActivitySummary!),
            ],
          ],
        ),
      ),
    );
  }
}

String _featureName(PremiumFeature feature) => switch (feature) {
  PremiumFeature.points => 'Points Mode',
  PremiumFeature.century => 'Century',
  PremiumFeature.teamCentury => 'Team Century',
  PremiumFeature.shootout => 'Shootout',
  PremiumFeature.sharedMultiplayer => 'Shared Multiplayer and QR joining',
  PremiumFeature.advancedHistory => 'Advanced match history and head-to-head',
  PremiumFeature.statisticsAndRankings => 'Statistics and Rankings',
  PremiumFeature.friendsAndCommunity => 'Friends and Community',
};

String? _featureContext(PremiumFeature? feature) => feature == null
    ? null
    : 'Unlock ${_featureName(feature)} with PotIQ Premium.';

class _UnavailableMessage extends StatelessWidget {
  const _UnavailableMessage({
    required this.message,
    this.title = 'Premium is not configured',
    this.contextMessage,
    required this.onRetry,
    required this.onRestore,
    required this.onManage,
  });

  final String message;
  final String title;
  final String? contextMessage;
  final VoidCallback onRetry;
  final VoidCallback onRestore;
  final VoidCallback onManage;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.workspace_premium_outlined,
              color: PotiqColors.emerald,
              size: 30,
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(message),
            if (contextMessage case final contextMessage?) ...[
              const SizedBox(height: 8),
              Text(
                contextMessage,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 12),
            const Text(
              'No price, trial, or purchase has been assumed. Nothing has been charged.',
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: const Key('premium-restore'),
              onPressed: onRestore,
              icon: const Icon(Icons.restore),
              label: const Text('Restore purchases'),
            ),
            TextButton.icon(
              key: const Key('premium-manage'),
              onPressed: onManage,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Manage subscription'),
            ),
            TextButton(
              key: const Key('premium-retry'),
              onPressed: onRetry,
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

class _PremiumViewState {
  const _PremiumViewState({required this.products, required this.entitlement});

  final List<PremiumProduct> products;
  final PremiumEntitlement entitlement;
}
