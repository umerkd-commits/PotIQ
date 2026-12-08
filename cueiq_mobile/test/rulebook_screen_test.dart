import 'package:cueiq_mobile/features/rulebook/domain/rulebook_content.dart';
import 'package:cueiq_mobile/features/rulebook/presentation/rulebook_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('rulebooks document current annotation, rotation and clock rules', () {
    final standard = RulebookLibrary.forMode(RulebookMode.standard);
    final fluke = standard.completeRules.singleWhere(
      (section) => section.title == 'Flukes, multiple reds and break-off',
    );
    expect(fluke.summary, contains('next successful pot'));
    expect(
      fluke.details.join(' '),
      contains('intentional or fluked annotation'),
    );
    expect(fluke.details.join(' '), contains('normal opening shot first'));
    final snookered = standard.completeRules.singleWhere(
      (section) => section.title == 'Snookered and Escape',
    );
    expect(snookered.summary, contains('successful or unsuccessful'));
    expect(snookered.details.join(' '), contains('count-up shot timing'));

    final alternateShot = RulebookLibrary.forMode(RulebookMode.doublesV2);
    expect(
      alternateShot.completeRules
          .singleWhere(
            (section) =>
                section.title == 'Quick Scoring and shot acknowledgement',
          )
          .summary,
      contains('acknowledge the individual shot'),
    );
    final shootout = RulebookLibrary.forMode(RulebookMode.shootoutUnlimited);
    expect(
      shootout.quickStart
          .singleWhere((section) => section.title == 'Shot clock')
          .summary,
      contains('resets the shot clock'),
    );
    final timedShootout = RulebookLibrary.forMode(RulebookMode.shootoutTimed);
    expect(timedShootout.intro, contains('per-physical-shot'));
    expect(
      timedShootout.quickStart
          .singleWhere((section) => section.title == 'Clocks')
          .summary,
      contains('Every successful legal red or colour pot'),
    );

    final points = RulebookLibrary.forMode(RulebookMode.points);
    expect(
      points.quickStart
          .singleWhere((section) => section.title == 'T and money rates')
          .summary,
      contains('once per match'),
    );
    final bill = points.completeRules.singleWhere(
      (section) => section.title == 'Final settlement',
    );
    expect(bill.summary, contains('negative historical monetary balances'));
    expect(bill.summary, contains('show the shortfall'));
    expect(bill.summary, contains('supersedes any earlier equal-shortfall'));
    expect(bill.summary, contains('invariant error'));
  });

  testWidgets('every offline rulebook renders its own mode and learning demo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    for (final mode in RulebookMode.values) {
      await tester.pumpWidget(
        MaterialApp(
          home: RulebookScreen(key: ValueKey(mode), mode: mode),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(mode.title), findsOneWidget, reason: mode.name);
      expect(find.text('Quick Start'), findsOneWidget, reason: mode.name);
      expect(find.text('Complete Rules'), findsOneWidget, reason: mode.name);
      await tester.scrollUntilVisible(
        find.text('PRACTICE EXAMPLE · NOT SAVED'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.text('PRACTICE EXAMPLE · NOT SAVED'),
        findsOneWidget,
        reason: mode.name,
      );
      expect(tester.takeException(), isNull, reason: mode.name);
    }
  });

  testWidgets('complete rules expand without changing the Quick Start mode', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: RulebookScreen(mode: RulebookMode.standard)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Flukes, multiple reds and break-off'), findsNothing);
    await tester.tap(find.text('Complete Rules'));
    await tester.pumpAndSettle();
    expect(find.text('Flukes, multiple reds and break-off'), findsOneWidget);
    expect(find.text('Current rule scope'), findsOneWidget);
  });

  testWidgets('Doubles and Shootout show their implemented variants', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: RulebookScreen(mode: RulebookMode.doublesV1)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Alternate Visit'), findsOneWidget);
    expect(find.text('Alternate Shot'), findsOneWidget);
    await tester.tap(find.text('Alternate Shot'));
    await tester.pumpAndSettle();
    expect(find.text('PotIQ Doubles format · Alternate Shot'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(home: RulebookScreen(mode: RulebookMode.shootoutTimed)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Timed'), findsOneWidget);
    expect(find.text('Unlimited'), findsOneWidget);
    await tester.tap(find.text('Unlimited'));
    await tester.pumpAndSettle();
    expect(
      find.text('PotIQ snooker variant · Unlimited overall duration'),
      findsOneWidget,
    );
  });

  testWidgets('Points example recalculates circular settlement in isolation', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: RulebookScreen(mode: RulebookMode.points)),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byType(Slider),
      220,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Player 4 · score 20'), findsOneWidget);
    expect(find.text('Player 5 · score 10'), findsNothing);
    final sliderRect = tester.getRect(find.byType(Slider));
    await tester.tapAt(Offset(sliderRect.right - 5, sliderRect.center.dy));
    await tester.pumpAndSettle();
    expect(find.textContaining('Player 6 · score 0'), findsOneWidget);
    expect(find.textContaining('T receives 30'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
