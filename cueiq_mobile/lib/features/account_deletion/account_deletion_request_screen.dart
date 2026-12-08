import 'package:material_ui/material_ui.dart';

import '../../core/theme/potiq_colors.dart';
import '../../core/widgets/potiq_page_background.dart';
import 'account_deletion_repository.dart';
import 'local_account_data_purger.dart';

class AccountDeletionRequestScreen extends StatefulWidget {
  const AccountDeletionRequestScreen({
    super.key,
    this.repository,
    this.localDataPurger,
    this.accountId,
  });

  final AccountDeletionRepository? repository;
  final LocalAccountDataPurger? localDataPurger;
  final String? accountId;

  @override
  State<AccountDeletionRequestScreen> createState() =>
      _AccountDeletionRequestScreenState();
}

class _AccountDeletionRequestScreenState
    extends State<AccountDeletionRequestScreen> {
  final _confirmation = TextEditingController();
  var _submitting = false;
  var _purgingLocal = false;
  var _loadingRequests = false;
  AccountDeletionRequest? _request;
  List<AccountDeletionRequest> _requests = const [];
  String? _statusError;
  String? _error;
  String? _localPurgeStatus;

  @override
  void initState() {
    super.initState();
    _refreshRequests();
  }

  @override
  void dispose() {
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final repository = widget.repository;
    if (repository == null) {
      setState(() => _error = 'Account deletion requests are not configured.');
      return;
    }
    if (_confirmation.text.trim() != 'DELETE') {
      setState(() => _error = 'Type DELETE to confirm your request.');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final request = await repository.submitRequest(
        confirmation: _confirmation.text.trim(),
      );
      if (mounted) {
        setState(() {
          _request = request;
          _requests = [
            request,
            ..._requests.where((item) => item.id != request.id),
          ];
        });
        await _refreshRequests();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _error = 'Your request could not be submitted. Try again later.',
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _refreshRequests() async {
    final repository = widget.repository;
    if (repository == null) return;
    setState(() {
      _loadingRequests = true;
      _statusError = null;
    });
    try {
      final requests = await repository.listRequests();
      if (mounted) {
        setState(() {
          _requests = requests;
          final submittedId = _request?.id;
          if (submittedId != null) {
            final latest = requests.where((item) => item.id == submittedId);
            if (latest.isNotEmpty) _request = latest.first;
          }
          _loadingRequests = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _loadingRequests = false;
          _statusError = 'Could not load deletion request status.';
        });
      }
    }
  }

  Future<void> _purgeLocalData() async {
    final purger = widget.localDataPurger;
    final accountId = widget.accountId;
    if (purger == null || accountId == null || accountId.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this account’s local data?'),
        content: const Text(
          'This permanently removes this account’s locally saved match history, offline snapshots and account-scoped preferences from this device. It does not delete cloud records or submit an account deletion request. Other accounts’ local data and shared device settings are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Remove local data'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _purgingLocal = true;
      _localPurgeStatus = null;
    });
    try {
      final report = await purger.purge(accountId);
      if (mounted) {
        setState(() {
          _localPurgeStatus =
              'Removed ${report.matchFilesDeleted} local match records and ${report.preferenceKeysDeleted} account preferences from this device.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _localPurgeStatus = 'Local data could not be removed.');
      }
    } finally {
      if (mounted) setState(() => _purgingLocal = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Delete account')),
    body: PotiqPageBackground(
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Request account deletion',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          const Text(
            'Submitting this request does not immediately delete your account. '
            'PotIQ must verify the request and process associated data under its retention policy.',
          ),
          const SizedBox(height: 16),
          if (_loadingRequests) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 10),
          ],
          if (_statusError != null) ...[
            Text(
              _statusError!,
              style: const TextStyle(color: PotiqColors.textSecondary),
            ),
            TextButton(
              key: const Key('account-deletion-refresh-status'),
              onPressed: _loadingRequests ? null : _refreshRequests,
              child: const Text('Retry status'),
            ),
          ],
          if (_request case final request?) ...[
            const Icon(
              Icons.hourglass_top,
              color: PotiqColors.emerald,
              size: 34,
            ),
            const SizedBox(height: 8),
            Text(_requestStatusLabel(request.status)),
            const SizedBox(height: 4),
            Text('Request ID: ${request.id}'),
            Text('Status: ${request.status}'),
            Text('Submitted: ${request.submittedAt.toLocal()}'),
            if (request.processedAt case final processedAt?)
              Text('Processed: ${processedAt.toLocal()}'),
            TextButton(
              key: const Key('account-deletion-refresh-status'),
              onPressed: _loadingRequests ? null : _refreshRequests,
              child: const Text('Refresh status'),
            ),
          ] else ...[
            if (_requests.isNotEmpty) ...[
              Text(
                'Previous requests',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              for (final request in _requests)
                Card(
                  child: ListTile(
                    title: Text('Status: ${request.status}'),
                    subtitle: Text(
                      [
                        _requestStatusLabel(request.status),
                        'Submitted: ${request.submittedAt.toLocal()}',
                      ].join('\n'),
                    ),
                  ),
                ),
            ],
            TextField(
              key: const Key('account-deletion-confirmation'),
              controller: _confirmation,
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Type DELETE to confirm',
              ),
            ),
            const SizedBox(height: 12),
            if (widget.repository == null)
              const Text(
                'The secure deletion request service is not configured yet.',
                style: TextStyle(color: PotiqColors.textSecondary),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: PotiqColors.danger)),
            ],
            const SizedBox(height: 14),
            FilledButton(
              key: const Key('account-deletion-submit'),
              onPressed: _submitting ? null : _submit,
              child: _submitting
                  ? const CircularProgressIndicator()
                  : const Text('Submit deletion request'),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              key: const Key('account-deletion-purge-local-data'),
              onPressed: _purgingLocal ? null : _purgeLocalData,
              icon: _purgingLocal
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_sweep_outlined),
              label: Text(
                _purgingLocal
                    ? 'Removing local data…'
                    : 'Remove this account’s local data from this device',
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'This local-only action is separate from the server deletion request.',
              style: TextStyle(color: PotiqColors.textSecondary),
            ),
            if (_localPurgeStatus != null) ...[
              const SizedBox(height: 8),
              Text(
                _localPurgeStatus!,
                key: const Key('account-deletion-local-purge-status'),
              ),
            ],
          ],
        ],
      ),
    ),
  );

  String _requestStatusLabel(String status) => switch (status) {
    'pending' ||
    'in_progress' => 'Deletion request recorded and awaiting processing.',
    'policy_hold' => 'Deletion is on hold while PotIQ reviews how existing match and subscription records are handled.',
    'completed' => 'This deletion request has been marked completed.',
    'rejected' => 'This deletion request was rejected.',
    _ => 'Deletion request status is $status.',
  };
}
