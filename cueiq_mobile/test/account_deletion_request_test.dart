import 'package:cueiq_mobile/features/account_deletion/account_deletion_repository.dart';
import 'package:cueiq_mobile/features/account_deletion/account_deletion_request_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('policy hold explains that existing records are retained', (
    tester,
  ) async {
    final repository = _FakeDeletionRepository()
      ..requests.add(
        AccountDeletionRequest(
          id: 'request-hold',
          submittedAt: DateTime.utc(2026),
          status: 'policy_hold',
        ),
      );
    await tester.pumpWidget(
      MaterialApp(home: AccountDeletionRequestScreen(repository: repository)),
    );

    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'Deletion is on hold while PotIQ reviews how existing match and subscription records are handled.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('request requires explicit confirmation and remains pending', (
    tester,
  ) async {
    final repository = _FakeDeletionRepository();
    await tester.pumpWidget(
      MaterialApp(home: AccountDeletionRequestScreen(repository: repository)),
    );

    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pumpAndSettle();
    expect(repository.calls, 0);
    expect(find.text('Type DELETE to confirm your request.'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('account-deletion-confirmation')),
      'DELETE',
    );
    await tester.tap(find.byKey(const Key('account-deletion-submit')));
    await tester.pumpAndSettle();

    expect(repository.calls, 1);
    expect(
      find.text('Deletion request recorded and awaiting processing.'),
      findsOneWidget,
    );
    expect(find.text('Status: pending'), findsOneWidget);
    expect(find.textContaining('does not immediately delete'), findsOneWidget);
    expect(repository.statusCalls, greaterThanOrEqualTo(2));
  });
}

class _FakeDeletionRepository implements AccountDeletionRepository {
  var calls = 0;
  var statusCalls = 0;
  final requests = <AccountDeletionRequest>[];

  @override
  Future<AccountDeletionRequest> submitRequest({
    required String confirmation,
  }) async {
    calls++;
    expect(confirmation, 'DELETE');
    final request = AccountDeletionRequest(
      id: 'request-1',
      submittedAt: DateTime.utc(2026),
      status: 'pending',
    );
    requests.add(request);
    return request;
  }

  @override
  Future<List<AccountDeletionRequest>> listRequests() async {
    statusCalls++;
    return requests;
  }
}
