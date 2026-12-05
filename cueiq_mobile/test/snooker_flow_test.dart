import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/home/home_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/new_match_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets(
    'a player can start a snooker match against a guest and pot a red',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
      await tester.enterText(
        find.byKey(SignInScreen.emailKey),
        'alex@potiq.app',
      );
      await tester.enterText(
        find.byKey(SignInScreen.passwordKey),
        'longenough',
      );
      await tester.tap(find.byKey(SignInScreen.submitKey));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(HomeScreen.newMatchKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('guest-name-Player 2')),
        'Walk In',
      );
      await tester.tap(find.text('Add guest'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(NewMatchScreen.startKey));
      await tester.pumpAndSettle();

      expect(find.text('Walk In'), findsWidgets);
      expect(find.text('At the table'), findsOneWidget);
      await tester.tap(find.byKey(const Key('ball-red')));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsWidgets);
      expect(find.text('Current break · 1'), findsOneWidget);

      await tester.tap(find.text('Miss'));
      await tester.pumpAndSettle();
      expect(find.textContaining('On Red'), findsOneWidget);
      expect(
        tester.widget<BallButton>(find.byKey(const Key('ball-red'))).enabled,
        isTrue,
      );
      expect(
        tester.widget<BallButton>(find.byKey(const Key('ball-yellow'))).enabled,
        isFalse,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(HomeScreen.historyKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex Player v Walk In'));
      await tester.pumpAndSettle();
      expect(find.text('Potted Red'), findsOneWidget);
      expect(find.textContaining('1–0'), findsWidgets);
    },
  );
}
