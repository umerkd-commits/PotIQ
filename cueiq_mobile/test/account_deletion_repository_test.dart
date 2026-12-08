import 'package:cueiq_mobile/features/account_deletion/account_deletion_repository.dart';
import 'package:cueiq_mobile/features/account_deletion/supabase_account_deletion_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'submit requires exact explicit confirmation before transport',
    () async {
      final transport = _FakeTransport();
      final repository = SupabaseAccountDeletionRepository(transport);

      await expectLater(
        repository.submitRequest(confirmation: 'delete'),
        throwsA(isA<AccountDeletionServiceException>()),
      );
      expect(transport.calls, isEmpty);
    },
  );

  test(
    'submit uses authenticated function action and maps pending request',
    () async {
      final transport = _FakeTransport()
        ..responses.add({
          'request': {
            'id': 'request-1',
            'status': 'pending',
            'submitted_at': '2026-12-06T10:00:00.000Z',
          },
        });
      final repository = SupabaseAccountDeletionRepository(transport);

      final request = await repository.submitRequest(confirmation: ' DELETE ');

      expect(transport.calls.single, {
        'action': 'submit',
        'confirmation': 'DELETE',
      });
      expect(request.id, 'request-1');
      expect(request.status, 'pending');
      expect(request.submittedAt.toUtc(), DateTime.utc(2026, 12, 6, 10));
      expect(request.processedAt, isNull);
    },
  );

  test(
    'status action maps request history and processing timestamps',
    () async {
      final transport = _FakeTransport()
        ..responses.add({
          'requests': [
            {
              'id': 'request-2',
              'status': 'in_progress',
              'submitted_at': '2026-12-05T10:00:00.000Z',
              'processed_at': '2026-12-06T11:00:00.000Z',
            },
          ],
        });
      final repository = SupabaseAccountDeletionRepository(transport);

      final requests = await repository.listRequests();

      expect(transport.calls.single, {'action': 'status'});
      expect(requests, hasLength(1));
      expect(requests.single.status, 'in_progress');
      expect(
        requests.single.processedAt?.toUtc(),
        DateTime.utc(2026, 12, 6, 11),
      );
    },
  );

  test('status action preserves policy hold state', () async {
    final transport = _FakeTransport()
      ..responses.add({
        'requests': [
          {
            'id': 'request-hold',
            'status': 'policy_hold',
            'submitted_at': '2026-12-06T10:00:00.000Z',
          },
        ],
      });
    final repository = SupabaseAccountDeletionRepository(transport);

    final requests = await repository.listRequests();

    expect(requests.single.status, 'policy_hold');
  });

  test(
    'malformed status rows fail closed instead of inventing pending state',
    () async {
      final transport = _FakeTransport()
        ..responses.add({
          'requests': [
            {
              'id': 'request-3',
              'status': 'unknown',
              'submitted_at': '2026-12-06T10:00:00.000Z',
            },
          ],
        });
      final repository = SupabaseAccountDeletionRepository(transport);

      await expectLater(
        repository.listRequests(),
        throwsA(isA<AccountDeletionServiceException>()),
      );
    },
  );
}

class _FakeTransport implements AccountDeletionTransport {
  final calls = <Map<String, Object?>>[];
  final responses = <Map<String, dynamic>>[];

  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    calls.add(body);
    return responses.removeAt(0);
  }
}
