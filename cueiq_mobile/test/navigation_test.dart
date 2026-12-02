import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('the five player tabs open their own screens', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await tester.enterText(find.byKey(SignInScreen.emailKey), 'alex@potiq.app');
    await tester.enterText(find.byKey(SignInScreen.passwordKey), 'longenough');
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await tester.pumpAndSettle();

    expect(find.text('Start match'), findsOneWidget);

    await _openTab(tester, 'Play');
    expect(find.text('Standard Snooker, Doubles V1, and Doubles V2 can be scored. The other modes are listed so you can see what is coming.'), findsOneWidget);
    expect(find.text('Doubles Snooker V1'), findsOneWidget);
    expect(find.text('Doubles Snooker V2'), findsOneWidget);
    expect(find.text('American Pool'), findsOneWidget);

    await _openTab(tester, 'Rankings');
    expect(find.text('Rankings are not available yet.'), findsOneWidget);
    expect(find.text('Worldwide'), findsOneWidget);

    await _openTab(tester, 'Friends');
    expect(find.text('Friends are not available yet.'), findsOneWidget);
    expect(find.text('Challenges'), findsOneWidget);

    await _openTab(tester, 'Profile');
    expect(find.text('Alex Player'), findsOneWidget);
    expect(find.text('alex@potiq.app'), findsOneWidget);

    await _openTab(tester, 'Home');
    expect(find.text('Start match'), findsOneWidget);

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Start match'), findsOneWidget);
    await _openTab(tester, 'Play');
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(label)));
  await tester.pumpAndSettle();
}
