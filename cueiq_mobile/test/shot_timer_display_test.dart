import 'package:cueiq_mobile/features/snooker/presentation/shot_timer_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'long elapsed time stays on one line and scales inside the clock',
    (tester) async {
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Center(
              child: ShotTimerDisplay(
                elapsed: Duration(hours: 99, minutes: 59, seconds: 58),
                size: 42,
              ),
            ),
          ),
        ),
      );

      final text = tester.widget<Text>(find.text('5999:58'));
      expect(text.maxLines, 1);
      expect(text.softWrap, isFalse);
      expect(find.byType(FittedBox), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('zero duration is displayed in a consistent tabular format', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: ShotTimerDisplay(elapsed: Duration.zero)),
      ),
    );

    expect(find.text('00:00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
