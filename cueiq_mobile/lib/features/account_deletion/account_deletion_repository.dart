/// Server boundary for an auditable account deletion request.
///
/// Implementations must enqueue a request for verified server-side handling;
/// they must not delete an Auth user directly from the mobile client.
abstract interface class AccountDeletionRepository {
  Future<AccountDeletionRequest> submitRequest({required String confirmation});

  /// Returns only requests visible to the authenticated account.
  Future<List<AccountDeletionRequest>> listRequests();
}

class AccountDeletionRequest {
  const AccountDeletionRequest({
    required this.id,
    required this.submittedAt,
    required this.status,
    this.processedAt,
  });

  final String id;
  final DateTime submittedAt;
  final String status;
  final DateTime? processedAt;
}

abstract interface class AccountDeletionTransport {
  Future<Map<String, dynamic>> post(Map<String, Object?> body);
}

class AccountDeletionServiceException implements Exception {
  const AccountDeletionServiceException(this.message);

  final String message;

  @override
  String toString() => message;
}
