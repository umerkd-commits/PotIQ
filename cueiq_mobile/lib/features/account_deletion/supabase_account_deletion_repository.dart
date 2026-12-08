import 'package:supabase_flutter/supabase_flutter.dart';

import 'account_deletion_repository.dart';

/// Authenticated Functions transport; Supabase attaches the user's session JWT.
/// This client never performs Auth-user deletion.
class SupabaseAccountDeletionTransport implements AccountDeletionTransport {
  const SupabaseAccountDeletionTransport(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    try {
      final response = await _client.functions.invoke(
        'account_deletion',
        body: body,
      );
      if (response.data is! Map) {
        throw const AccountDeletionServiceException(
          'The deletion request service returned an invalid response.',
        );
      }
      final result = _map(response.data);
      if (response.status >= 400 || result['error'] != null) {
        throw const AccountDeletionServiceException(
          'The deletion request could not be processed. Try again later.',
        );
      }
      return result;
    } on FunctionException {
      throw const AccountDeletionServiceException(
        'The deletion request could not be processed. Check the connection and try again.',
      );
    } on AccountDeletionServiceException {
      rethrow;
    } catch (_) {
      throw const AccountDeletionServiceException(
        'The deletion request service is unavailable. Check the connection and try again.',
      );
    }
  }

  Map<String, dynamic> _map(Object? value) =>
      (value as Map).map((key, value) => MapEntry('$key', value));
}

class SupabaseAccountDeletionRepository implements AccountDeletionRepository {
  const SupabaseAccountDeletionRepository(this._transport);

  final AccountDeletionTransport _transport;

  @override
  Future<AccountDeletionRequest> submitRequest({
    required String confirmation,
  }) async {
    if (confirmation.trim() != 'DELETE') {
      throw const AccountDeletionServiceException(
        'Explicit DELETE confirmation is required.',
      );
    }
    final response = await _transport.post(const {
      'action': 'submit',
      'confirmation': 'DELETE',
    });
    final request = _parseRequest(response['request']);
    if (request == null) {
      throw const AccountDeletionServiceException(
        'The deletion request service returned an invalid request.',
      );
    }
    return request;
  }

  @override
  Future<List<AccountDeletionRequest>> listRequests() async {
    final response = await _transport.post(const {'action': 'status'});
    final requests = response['requests'];
    if (requests is! List) {
      throw const AccountDeletionServiceException(
        'The deletion request service returned an invalid status response.',
      );
    }
    final parsed = <AccountDeletionRequest>[];
    for (final value in requests) {
      final request = _parseRequest(value);
      if (request == null) {
        throw const AccountDeletionServiceException(
          'The deletion request service returned an invalid status record.',
        );
      }
      parsed.add(request);
    }
    return List.unmodifiable(parsed);
  }

  AccountDeletionRequest? _parseRequest(Object? value) {
    if (value is! Map) return null;
    final row = value.map((key, value) => MapEntry('$key', value));
    final id = row['id'];
    final status = row['status'];
    final submittedAt = row['submitted_at'];
    final processedAt = row['processed_at'];
    const allowedStatuses = {
      'pending',
      'in_progress',
      'policy_hold',
      'completed',
      'rejected',
    };
    if (id is! String ||
        id.isEmpty ||
        status is! String ||
        !allowedStatuses.contains(status) ||
        submittedAt is! String) {
      return null;
    }
    final submitted = DateTime.tryParse(submittedAt);
    final processed = processedAt is String
        ? DateTime.tryParse(processedAt)
        : null;
    if (submitted == null || (processedAt is String && processed == null)) {
      return null;
    }
    return AccountDeletionRequest(
      id: id,
      submittedAt: submitted.toLocal(),
      status: status,
      processedAt: processed?.toLocal(),
    );
  }
}
