import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_state.dart';
import 'package:cueiq_mobile/features/snooker/presentation/snooker_foul_decision_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('foul confirmation stays above the keyboard and submits once', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);

    DeclareFoul? submitted;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: FilledButton(
                onPressed: () => showModalBottomSheet<DeclareFoul>(
                  context: context,
                  isScrollControlled: true,
                  builder: (context) => SnookerFoulDecisionSheet(
                    frame: MatchState.start(1).frame,
                  ),
                ).then((value) => submitted = value),
                child: const Text('Open foul'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open foul'));
    await tester.pumpAndSettle();

    final input = find.byType(TextField);
    await tester.ensureVisible(input);
    await tester.tap(input);
    await tester.enterText(input, '6');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();

    final confirm = find.text('Confirm foul decision');
    expect(confirm, findsOneWidget);
    final confirmRect = tester.getRect(confirm);
    final keyboardTop =
        tester.view.physicalSize.height - tester.view.viewInsets.bottom;
    expect(confirmRect.bottom, lessThanOrEqualTo(keyboardTop));

    final outsideInput = find.textContaining(
      'Automatically calculated foul value',
    );
    await tester.ensureVisible(outsideInput);
    await tester.tap(outsideInput);
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );
    await tester.ensureVisible(input);
    await tester.tap(input);

    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).focusNode.hasFocus,
      isFalse,
    );

    // A rapid second pointer-up must not pop or submit a second foul action.
    await tester.tap(confirm, warnIfMissed: false);
    await tester.tap(confirm, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(submitted, isA<DeclareFoul>());
    expect(submitted!.confirmedPenalty, 6);
  });
}
