import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/achievements/data/profile_badge_selection_store.dart';
import 'package:cueiq_mobile/features/achievements/domain/achievement_engine.dart';
import 'package:cueiq_mobile/features/player_profile/profile_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('Profile opens the recorded achievements collection', (
    tester,
  ) async {
    var opened = false;
    await tester.pumpWidget(
      MaterialApp(
        home: ProfileScreen(
          account: const PlayerAccount(
            id: 'player-1',
            email: 'player@example.test',
            displayName: 'Player One',
            username: 'playerone',
          ),
          onSignOut: () async {},
          onOpenAchievements: () async {
            opened = true;
          },
        ),
      ),
    );

    await tester.scrollUntilVisible(
      find.byKey(const Key('profile-achievements')),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byKey(const Key('profile-achievements')));
    await tester.pump();

    expect(opened, isTrue);
  });

  testWidgets(
    'Profile revalidates its featured badge against earned evidence',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final store = ProfileBadgeSelectionStore();
      await store.select('player-1', 'match_first');
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            account: const PlayerAccount(
              id: 'player-1',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            onSignOut: () async {},
            onOpenAchievements: () async {
              opened = true;
            },
            loadEarnedAchievements: () async => AchievementEngine.evaluate([
              const AchievementMatchEvidence(
                matchId: 'match-1',
                mode: AchievementMode.standardSnooker,
                completed: true,
                framesWon: 1,
              ),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('First Match'), findsOneWidget);
      await tester.tap(find.byKey(const Key('profile-featured-badge-edit')));
      await tester.pumpAndSettle();
      expect(opened, isTrue);

      // A stale selection is never rendered if its latest match evidence no
      // longer satisfies the achievement.
      await store.select('player-1', 'century_first');
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(
        MaterialApp(
          home: ProfileScreen(
            account: const PlayerAccount(
              id: 'player-1',
              email: 'player@example.test',
              displayName: 'Player One',
              username: 'playerone',
            ),
            onSignOut: () async {},
            onOpenAchievements: () async {},
            loadEarnedAchievements: () async => AchievementEngine.evaluate([
              const AchievementMatchEvidence(
                matchId: 'match-1',
                mode: AchievementMode.standardSnooker,
                completed: true,
                framesWon: 1,
              ),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Century Debut'), findsNothing);
      expect(find.text('Choose a badge'), findsOneWidget);
    },
  );
}
