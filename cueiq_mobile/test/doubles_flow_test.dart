import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/doubles/presentation/live_doubles_screen.dart';
import 'package:cueiq_mobile/features/doubles/presentation/new_doubles_screen.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets('a doubles V1 match can be started, scored, and undone', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await tester.enterText(find.byKey(SignInScreen.emailKey), 'alex@potiq.app');
    await tester.enterText(find.byKey(SignInScreen.passwordKey), 'longenough');
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await tester.pumpAndSettle();

    await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('Play')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PlayScreen.startDoublesV1Key));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('doubles-name-1')), 'A2');
    await tester.enterText(find.byKey(const Key('doubles-name-2')), 'B1');
    await tester.enterText(find.byKey(const Key('doubles-name-3')), 'B2');
    await tester.tap(find.byKey(NewDoublesScreen.startKey));
    await tester.pumpAndSettle();

    expect(find.text('At the table: A1 Alex Player'), findsOneWidget);
    await tester.tap(find.byKey(const Key('doubles-ball-red')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Break 1'), findsOneWidget);

    await tester.tap(find.text('Extra details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A1 Alex Player: 1 points'), findsOneWidget);

    await tester.tap(find.byKey(LiveDoublesScreen.undoKey));
    await tester.pumpAndSettle();
    expect(find.textContaining('A1 Alex Player: 0 points'), findsOneWidget);
    expect(find.textContaining('Break 0'), findsOneWidget);
  });
}
