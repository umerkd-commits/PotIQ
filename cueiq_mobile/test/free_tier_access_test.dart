import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('Free player can start Standard and Doubles only', (
    tester,
  ) async {
    final requestedFeatures = <PremiumFeature>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          account: const PlayerAccount(
            id: 'player-a',
            email: 'a@example.test',
            displayName: 'Player A',
            username: 'player_a',
          ),
          matches: MemoryMatchRepository(),
          playedModes: const [],
          doubles: MemoryDoublesRepository(),
          hasPremiumAccess: false,
          onPremiumRequired: requestedFeatures.add,
        ),
      ),
    );

    final premiumRoutes = <(Key, PremiumFeature)>[
      (PlayScreen.startPointsKey, PremiumFeature.points),
      (PlayScreen.startCenturyKey, PremiumFeature.century),
      (PlayScreen.startTeamCenturyKey, PremiumFeature.teamCentury),
      (PlayScreen.startShootoutKey, PremiumFeature.shootout),
    ];
    for (final (key, feature) in premiumRoutes) {
      await tester.scrollUntilVisible(
        find.byKey(key),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byKey(key));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(key));
      await tester.pumpAndSettle();
      expect(requestedFeatures.last, feature);
      expect(find.text('Play'), findsOneWidget);
    }
    expect(find.text('Shared Multiplayer'), findsNothing);
    final premiumPromptsBeforeBasicModes = requestedFeatures.length;

    await tester.scrollUntilVisible(
      find.byKey(PlayScreen.startSnookerKey),
      -240,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.byKey(PlayScreen.startSnookerKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PlayScreen.startSnookerKey));
    await tester.pumpAndSettle();
    expect(find.text('New snooker match'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(PlayScreen.startDoublesKey));
    await tester.pumpAndSettle();
    expect(find.text('Alternate Visit'), findsOneWidget);
    expect(find.text('Alternate Shot'), findsOneWidget);
    expect(requestedFeatures, hasLength(premiumPromptsBeforeBasicModes));
  });

  testWidgets('Free players can open every mode rulebook from Play', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: PlayScreen(
          account: const PlayerAccount(
            id: 'free-reader',
            email: 'reader@example.test',
            displayName: 'Reader',
            username: 'reader',
          ),
          matches: MemoryMatchRepository(),
          playedModes: const [],
          doubles: MemoryDoublesRepository(),
          hasPremiumAccess: false,
        ),
      ),
    );

    for (final mode in const [
      ('Standard Snooker', 'standard-snooker'),
      ('Doubles Snooker', 'doubles-snooker'),
      ('Century', 'century'),
      ('Team Century', 'team-century'),
      ('Shootout', 'shootout'),
      ('Points Mode', 'points-mode'),
    ]) {
      final action = find.byKey(ValueKey('how-to-play-${mode.$2}'));
      await tester.scrollUntilVisible(
        action,
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(action);
      await tester.tap(action);
      await tester.pumpAndSettle();
      expect(find.text('How to Play'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('PRACTICE EXAMPLE · NOT SAVED'),
        180,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('PRACTICE EXAMPLE · NOT SAVED'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'Free player can open QR lobbies for Standard and both Doubles formats',
    (tester) async {
      final requestedFeatures = <PremiumFeature>[];
      final matches = LiveMatchRepository(_FreeLobbyTransport());
      final realtime = _FreeLobbyRealtime(matches);
      await tester.pumpWidget(
        MaterialApp(
          home: PlayScreen(
            account: const PlayerAccount(
              id: 'free-player',
              email: 'free@example.test',
              displayName: 'Free Player',
              username: 'free_player',
            ),
            matches: MemoryMatchRepository(),
            playedModes: const [],
            doubles: MemoryDoublesRepository(),
            liveMatches: matches,
            liveMatchRealtime: realtime,
            hasPremiumAccess: false,
            onPremiumRequired: requestedFeatures.add,
          ),
        ),
      );

      await tester.tap(find.byKey(PlayScreen.startSharedMultiplayerKey));
      await tester.pumpAndSettle();
      expect(find.text('Shared match'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(PlayScreen.liveDoublesKey));
      await tester.pumpAndSettle();
      expect(find.text('Alternate Visit'), findsOneWidget);
      await tester.tap(find.text('Alternate Visit'));
      await tester.pumpAndSettle();
      expect(find.text('Shared match'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(PlayScreen.liveDoublesKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alternate Shot'));
      await tester.pumpAndSettle();
      expect(find.text('Shared match'), findsOneWidget);
      expect(requestedFeatures, isEmpty);
    },
  );
}

class _FreeLobbyTransport implements LiveMatchTransport {
  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async {
    if (body['action'] == 'list_mine') return {'matches': []};
    throw StateError('Unexpected lobby operation: ${body['action']}');
  }
}

class _FreeLobbyRealtime implements LiveMatchRealtime {
  const _FreeLobbyRealtime(this.matches);
  @override
  final LiveMatchRepository matches;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
