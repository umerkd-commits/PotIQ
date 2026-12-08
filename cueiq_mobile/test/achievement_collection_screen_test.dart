import 'package:cueiq_mobile/features/achievements/domain/achievement_engine.dart';
import 'package:cueiq_mobile/features/achievements/domain/achievement_evidence_mapper.dart';
import 'package:cueiq_mobile/features/achievements/data/profile_badge_selection_store.dart';
import 'package:cueiq_mobile/features/achievements/presentation/achievement_collection_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'collection renders real mapped badges, progress and evidence confidence',
    (tester) async {
      final evaluation = _actualPlayerEvaluation();
      expect(
        evaluation.unlocked.map((item) => item.definition.id),
        contains('match_first'),
      );
      expect(
        evaluation.unlocked.map((item) => item.definition.id),
        contains('fluke_first'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: AchievementCollectionScreen(
            evaluation: evaluation,
            isPremium: true,
          ),
        ),
      );

      expect(find.text('Achievements'), findsOneWidget);
      expect(
        find.text('4 of 100 badges unlocked · 4% complete'),
        findsOneWidget,
      );
      expect(find.text('First Match'), findsOneWidget);
      expect(
        find.textContaining('PotIQ does not independently observe'),
        findsOneWidget,
      );
      await tester.scrollUntilVisible(
        find.text('Lucky Charm'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Lucky Charm'), findsOneWidget);
      expect(find.textContaining('Self-recorded'), findsWidgets);

      await tester.ensureVisible(
        find.byKey(const Key('achievement-filter-tactics')),
      );
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 120));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('achievement-filter-tactics')));
      await tester.pumpAndSettle();
      expect(find.text('Lucky Charm'), findsOneWidget);
      expect(find.text('First Match'), findsNothing);

      await tester.ensureVisible(
        find.byKey(const Key('achievement-filter-doubles')),
      );
      await tester.tap(find.byKey(const Key('achievement-filter-doubles')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Doubles Debut'),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Doubles Debut'), findsOneWidget);
      expect(find.text('First Match'), findsNothing);
    },
  );

  testWidgets('Premium can see locked badge definitions and progress', (
    tester,
  ) async {
    final evaluation = _actualPlayerEvaluation();
    await tester.pumpWidget(
      MaterialApp(
        home: AchievementCollectionScreen(
          evaluation: evaluation,
          isPremium: true,
        ),
      ),
    );

    expect(find.text('4 of 100 badges unlocked · 4% complete'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Century Break'),
      240,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Century Break'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsWidgets);
  });

  testWidgets('Free sees earned badges only without progression analytics', (
    tester,
  ) async {
    final evaluation = _actualPlayerEvaluation();
    await tester.pumpWidget(
      MaterialApp(home: AchievementCollectionScreen(evaluation: evaluation)),
    );

    expect(find.text('4 earned badges'), findsOneWidget);
    expect(find.text('Earned badges'), findsOneWidget);
    expect(find.text('First Match'), findsOneWidget);
    expect(find.text('Century Break'), findsNothing);
    expect(find.text('Regular Player'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.byKey(const Key('achievement-filter-all')), findsNothing);
  });

  testWidgets('Free can feature only an actually earned badge on Profile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final store = ProfileBadgeSelectionStore();
    final evaluation = _actualPlayerEvaluation();
    await tester.pumpWidget(
      MaterialApp(
        home: AchievementCollectionScreen(
          evaluation: evaluation,
          accountId: 'account-a',
          profileBadgeStore: store,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final earnedBadgeButton = find.byKey(
      const Key('achievement-profile-badge-match_first'),
    );
    expect(earnedBadgeButton, findsOneWidget);
    await tester.tap(earnedBadgeButton);
    await tester.pumpAndSettle();

    expect(await store.load('account-a'), 'match_first');
    expect(find.text('Featured on Profile'), findsOneWidget);
    expect(
      find.byKey(const Key('achievement-profile-badge-break_century')),
      findsNothing,
    );
  });
}

AchievementEvaluation _actualPlayerEvaluation() {
  var match = MatchBook.start(
    id: 'achievement-ui-match',
    createdBy: 'player-a',
    bestOf: 1,
    players: const [
      MatchParticipant(
        slot: 0,
        displayName: 'Player A',
        isGuest: false,
        userId: 'player-a',
      ),
      MatchParticipant(
        slot: 1,
        displayName: 'Player B',
        isGuest: true,
        guestId: 'guest-b',
      ),
    ],
    frameId: 'achievement-ui-frame',
    startedAt: DateTime.utc(2026, 12, 7),
  );
  match = MatchBook.commit(
    match,
    const PotBall(SnookerBall.red, isFluke: true),
    now: DateTime.utc(2026, 12, 7, 12),
  ).match!;
  match = MatchBook.commit(
    match,
    const ConcedeFrame(slot: 0),
    now: DateTime.utc(2026, 12, 7, 12, 1),
  ).match!;
  return AchievementEngine.evaluate(
    AchievementEvidenceMapper.standardSnooker([match], 'player-a'),
  );
}
