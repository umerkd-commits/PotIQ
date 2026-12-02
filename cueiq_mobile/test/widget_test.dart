import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('PotIQ starts on sign in when Supabase is configured', (
    tester,
  ) async {
    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));

    expect(find.text('PotIQ'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
