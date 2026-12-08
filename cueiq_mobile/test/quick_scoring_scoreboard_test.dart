import 'dart:async';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/presentation/live_doubles_screen.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/presentation/live_match_screen.dart';
import 'package:cueiq_mobile/features/subscriptions/domain/premium_entitlement.dart';
import 'package:cueiq_mobile/core/theme/potiq_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets(
    'Standard Quick Scoring is selectable for Free, trial, Premium and expired accounts',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final cases = [
        {'state': 'none', 'active': false},
        {'state': 'trialing', 'active': true},
        {'state': 'active', 'active': true},
        {'state': 'expired', 'active': false},
      ];
      for (final response in cases) {
        final entitlement = PremiumEntitlement.fromTrustedService(response);
        final repository = MemoryMatchRepository();
        final match = await repository.startMatch(
          createdBy: 'a',
          bestOf: 1,
          players: const [
            MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
            MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
          ],
        );
        await tester.pumpWidget(
          MaterialApp(
            home: LiveMatchScreen(
              match: match,
              repository: repository,
              hasPremiumAccess: entitlement.hasPremiumAccess,
            ),
          ),
        );
        await tester.tap(find.text('Quick scoring'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('quick-add-points')), findsOneWidget);
      }
    },
  );

  testWidgets('Quick Scoring controls fit an iPhone-sized viewport', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryMatchRepository();
    final match = await repository.startMatch(
      createdBy: 'a',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: PotiqTheme.dark(),
        home: LiveMatchScreen(match: match, repository: repository),
      ),
    );
    await tester.tap(find.text('Quick scoring'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('quick-add-points')), findsOneWidget);
    for (final digit in ['2', '5']) {
      await tester.tap(find.byKey(Key('quick-key-$digit')));
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('quick-add-points')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('A leading by 25 points'), findsOneWidget);
  });

  testWidgets('Quick Scoring switch remains laid out while save is pending', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(402, 874);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = _DelayedMatchRepository();
    final match = await repository.startMatch(
      createdBy: 'a',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
      ],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(match: match, repository: repository),
      ),
    );
    await tester.tap(find.text('Quick scoring'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('quick-add-points')), findsOneWidget);
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('quick-add-points')))
          .onPressed,
      isNull,
    );
    repository.releaseSave();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('quick-add-points')), findsOneWidget);
  });

  test(
    'Standard numerical points are repeatable, unrestricted, and replayable',
    () async {
      final repository = MemoryMatchRepository();
      var match = await repository.startMatch(
        createdBy: 'a',
        bestOf: 1,
        players: const [
          MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
          MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
        ],
      );
      match = (await repository.commit(
        match,
        const SetQuickScoring(true),
      )).match!;
      match = (await repository.commit(
        match,
        const QuickAddPoints(side: 1, points: 1000),
      )).match!;
      match = (await repository.commit(
        match,
        const QuickAddPoints(side: 1, points: 25),
      )).match!;
      expect(match.state.frame.scores, [0, 1025]);
      expect(match.state.frame.striker, 0);
      expect(match.state.frame.reds, 15);
      expect(match.state.frame.currentBreak, 0);

      match = (await repository.commit(
        match,
        const QuickFoul(offenderSide: 0, points: 5),
      )).match!;
      expect(match.state.frame.scores, [0, 1030]);
      expect(match.events.last.pointsAwarded, 5);
      expect(match.events.last.awardedToSlot, 1);
      expect(
        actionFromJson(
          actionToJson(const QuickFoul(offenderSide: 0, points: 5)),
        ),
        isA<QuickFoul>(),
      );

      final undone = (await repository.undo(match)).match!;
      expect(undone.state.frame.scores, [0, 1025]);
      expect(MatchBook.replay(1, undone.events).frame.scores, [0, 1025]);
    },
  );

  test(
    'Quick frame winner is manually selected and can be lower scoring side',
    () async {
      final repository = MemoryMatchRepository();
      var match = await repository.startMatch(
        createdBy: 'a',
        bestOf: 1,
        players: const [
          MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
          MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
        ],
      );
      match = (await repository.commit(
        match,
        const SetQuickScoring(true),
      )).match!;
      match = (await repository.commit(
        match,
        const QuickAddPoints(side: 0, points: 30),
      )).match!;
      match = (await repository.commit(
        match,
        const QuickAddPoints(side: 1, points: 10),
      )).match!;
      match = (await repository.commit(match, const EndQuickFrame(1))).match!;
      expect(match.state.matchOver, isTrue);
      expect(match.state.matchWinner, 1);
      expect(match.state.completedFrames.single.scores, [30, 10]);
      expect(
        match.state.completedFrames.single.endReason,
        'Quick Scoring result',
      );
      expect(match.events.last.pointsAwarded, 0);

      final undo = (await repository.undo(match)).match!;
      expect(undo.state.matchOver, isFalse);
      expect(undo.state.frame.scores, [30, 10]);
      expect(MatchBook.replay(1, undo.events).frame.scores, [30, 10]);
    },
  );

  testWidgets(
    'Standard Quick Scoring UI adds totals and confirms a selected winner',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryMatchRepository();
      final match = await repository.startMatch(
        createdBy: 'a',
        bestOf: 1,
        players: const [
          MatchParticipant(slot: 0, displayName: 'A', isGuest: true),
          MatchParticipant(slot: 1, displayName: 'B', isGuest: true),
        ],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: LiveMatchScreen(
            match: match,
            repository: repository,
            hasPremiumAccess: false,
          ),
        ),
      );
      await tester.tap(find.text('Quick scoring'));
      await tester.pumpAndSettle();
      for (final digit in ['3', '0']) {
        await tester.tap(find.byKey(Key('quick-key-$digit')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('quick-add-points')));
      await tester.pumpAndSettle();
      expect(find.text('A leads by 30'), findsOneWidget);
      expect(find.text('Safety'), findsNothing);
      expect(find.text('Miss'), findsNothing);

      await tester.tap(find.byKey(const Key('quick-select-side-1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('quick-key-1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('quick-add-points')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick-end-frame')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('quick-winner-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm result'));
      await tester.pumpAndSettle();
      expect(repository.matches.single.state.matchWinner, 1);
      expect(repository.matches.single.state.completedFrames.single.scores, [
        30,
        1,
      ]);
    },
  );

  testWidgets(
    'Quick Doubles shows numerical controls, lead and manual winner',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = MemoryDoublesRepository();
      final match = await repository.startMatch(
        createdBy: 'a',
        mode: DoublesMode.v2,
        scoringMethod: DoublesScoringMethod.quick,
        bestOf: 1,
        players: const [
          DoublesPlayer(slot: 0, displayName: 'A1', isGuest: true),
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

      expect(find.byKey(const Key('quick-add-points')), findsOneWidget);
      expect(find.byKey(const Key('quick-score-lead')), findsOneWidget);
      expect(find.text('Safety'), findsNothing);
      expect(find.text('Miss'), findsNothing);
      expect(find.textContaining('reds remaining'), findsNothing);
      for (final digit in ['1', '5']) {
        await tester.tap(find.byKey(Key('quick-key-$digit')));
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('quick-add-points')));
      await tester.pumpAndSettle();
      expect(repository, isA<MemoryDoublesRepository>());
      expect(find.text('Team A leading by 15 points'), findsOneWidget);

      await tester.tap(find.byKey(const Key('quick-select-side-1')));
      await tester.pump();
      expect(find.text('Add points to Team B'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quick-key-2')));
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('quick-score-entry'))).data,
        '2',
      );
      await tester.tap(find.byKey(const Key('quick-add-points')));
      await tester.pumpAndSettle();
      expect(repository.matches.single.state.frame.scores, [15, 2]);
      expect(find.text('Team A leading by 13 points'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quick-foul-4')));
      await tester.pumpAndSettle();
      expect(repository, isNotNull);
      await tester.tap(find.byKey(const Key('quick-end-frame')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('doubles-quick-winner-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm result'));
      await tester.pumpAndSettle();
      final saved = (await repository.getMatch(match.id))!;
      expect(saved.state.matchOver, isTrue);
      expect(saved.state.matchWinner, 1);
      expect(
        saved.state.completedFrames.single.endReason,
        'Quick Scoring result',
      );
    },
  );
}

class _DelayedMatchRepository implements MatchRepository {
  final MemoryMatchRepository _delegate = MemoryMatchRepository();
  final Completer<void> _saveGate = Completer<void>();

  void releaseSave() => _saveGate.complete();

  @override
  Future<void> ensureProfile(PlayerAccount account) =>
      _delegate.ensureProfile(account);

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) =>
      _delegate.searchPlayers(query);

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) => _delegate.startMatch(
    createdBy: createdBy,
    bestOf: bestOf,
    players: players,
  );

  @override
  Future<CommitResult> commit(
    SnookerMatch match,
    SnookerAction action, {
    int? shotDurationMs,
  }) async {
    await _saveGate.future;
    return _delegate.commit(match, action, shotDurationMs: shotDurationMs);
  }

  @override
  Future<CommitResult> undo(SnookerMatch match) => _delegate.undo(match);

  @override
  Future<List<SnookerMatch>> listMatches(String userId) =>
      _delegate.listMatches(userId);

  @override
  Future<SnookerMatch?> getMatch(String id) => _delegate.getMatch(id);
}
