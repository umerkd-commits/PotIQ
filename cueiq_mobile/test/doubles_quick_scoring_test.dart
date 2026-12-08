import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/presentation/live_doubles_screen.dart';
import 'package:cueiq_mobile/features/doubles/presentation/new_doubles_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Quick scoring is available for Free, trial, Premium and expired accounts',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cases = [
        ('Free', {'state': 'none', 'active': false}, false),
        ('Trial', {'state': 'trialing', 'active': true}, true),
        ('Premium', {'state': 'active', 'active': true}, true),
        ('Expired', {'state': 'expired', 'active': false}, false),
      ];
      for (final (name, response, expectedPremium) in cases) {
        final entitlement = PremiumEntitlement.fromTrustedService(response);
        expect(entitlement.hasPremiumAccess, expectedPremium, reason: name);
        await tester.pumpWidget(
          _setup(hasPremiumAccess: entitlement.hasPremiumAccess),
        );
        final choice = tester.widget<ChoiceChip>(
          find.byKey(const Key('doubles-scoring-quick')),
        );
        expect(choice.onSelected, isNotNull, reason: name);
        expect(find.text('Quick scoring requires Premium.'), findsNothing);
        await tester.tap(find.byKey(const Key('doubles-scoring-quick')));
        await tester.pump();
        expect(
          tester
              .widget<ChoiceChip>(find.byKey(const Key('doubles-scoring-quick')))
              .selected,
          isTrue,
          reason: name,
        );
        expect(
          find.textContaining('Add numerical points directly'),
          findsOneWidget,
        );
      }
    },
  );

  testWidgets('Alternate Shot setup describes team-based numerical scoring', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _setup(hasPremiumAccess: true, mode: DoublesMode.v2),
    );
    expect(find.byKey(const Key('doubles-scoring-quick')), findsOneWidget);
    await tester.tap(find.byKey(const Key('doubles-scoring-quick')));
    await tester.pump();
    expect(
      tester
          .widget<ChoiceChip>(find.byKey(const Key('doubles-scoring-quick')))
          .selected,
      isTrue,
    );
    expect(
      find.textContaining('Scores do not change player rotation'),
      findsOneWidget,
    );
  });

  testWidgets(
    'Alternate Shot Quick scoring adds team totals without rotating players',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryDoublesRepository();
      final match = await repository.startMatch(
        createdBy: 'user-1',
        mode: DoublesMode.v2,
        scoringMethod: DoublesScoringMethod.quick,
        bestOf: 3,
        players: const [
          DoublesPlayer(
            slot: 0,
            displayName: 'A1',
            isGuest: false,
            userId: 'user-1',
          ),
          DoublesPlayer(slot: 1, displayName: 'B1', isGuest: true),
          DoublesPlayer(slot: 2, displayName: 'A2', isGuest: true),
          DoublesPlayer(slot: 3, displayName: 'B2', isGuest: true),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LiveDoublesScreen(match: match, repository: repository),
        ),
      );
      for (final digit in ['2', '5']) {
        await tester.tap(find.byKey(Key('quick-key-$digit')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('quick-add-points')));
      await tester.pumpAndSettle();
      var saved = (await repository.getMatch(match.id))!;
      expect(saved.state.frame.scores, [25, 0]);
      expect(saved.state.frame.striker, 0);

      await tester.tap(find.byKey(LiveDoublesScreen.undoKey));
      await tester.pumpAndSettle();
      saved = (await repository.getMatch(match.id))!;
      expect(saved.state.frame.scores, [0, 0]);
      expect(saved.state.frame.striker, 0);
      expect(find.text('Safety'), findsNothing);
      expect(find.text('Miss'), findsNothing);
    },
  );
}

Widget _setup({
  required bool hasPremiumAccess,
  DoublesMode mode = DoublesMode.v1,
}) => MaterialApp(
  home: NewDoublesScreen(
    account: const PlayerAccount(
      id: 'user-1',
      email: 'user@example.test',
      displayName: 'Test User',
      username: 'testuser',
    ),
    mode: mode,
    doubles: MemoryDoublesRepository(),
    profiles: _Profiles(),
    hasPremiumAccess: hasPremiumAccess,
  ),
);

class _Profiles implements MatchRepository {
  @override
  Future<void> ensureProfile(PlayerAccount account) async {}

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) async => const [];

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) => throw UnimplementedError();

  @override
  Future<CommitResult> commit(
    SnookerMatch match,
    SnookerAction action, {
    int? shotDurationMs,
  }) => throw UnimplementedError();

  @override
  Future<CommitResult> undo(SnookerMatch match) => throw UnimplementedError();

  @override
  Future<List<SnookerMatch>> listMatches(String userId) async => const [];

  @override
  Future<SnookerMatch?> getMatch(String id) async => null;
}
