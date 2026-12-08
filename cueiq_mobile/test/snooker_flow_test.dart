import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/home/home_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/new_match_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/presentation/live_match_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/match_history_screen.dart';
import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets(
    'Standard history exposes the existing shared match archive when local history is empty',
    (tester) async {
      const account = PlayerAccount(
        id: 'history-player',
        email: 'history@example.test',
        displayName: 'History Player',
        username: 'historyplayer',
      );
      var openedSharedMatches = false;
      await tester.pumpWidget(
        MaterialApp(
          home: MatchHistoryScreen(
            account: account,
            repository: MemoryMatchRepository(),
            onOpenSharedMatches: () => openedSharedMatches = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('No local snooker matches yet.'), findsOneWidget);
      final sharedHistory = find.byKey(const Key('snooker-shared-history'));
      expect(sharedHistory, findsOneWidget);
      await tester.tap(sharedHistory);

      expect(openedSharedMatches, isTrue);
    },
  );

  testWidgets(
    'Standard match selector offers every preset and accepts a custom odd length',
    (tester) async {
      final repository = MemoryMatchRepository();
      const account = PlayerAccount(
        id: 'custom-length-player',
        email: 'player@example.test',
        displayName: 'Player',
        username: 'player',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => NewMatchScreen(
                        account: account,
                        repository: repository,
                      ),
                    ),
                  ),
                  child: const Text('Open match setup'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open match setup'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Match length'),
        220,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      for (final count in [1, 3, 5, 7, 9, 11, 13, 17]) {
        expect(find.text('$count'), findsOneWidget);
      }
      await tester.enterText(
        find.byKey(const Key('guest-name-Player 2')),
        'Guest',
      );
      await tester.tap(find.text('Add guest'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Custom'));
      await tester.tap(find.widgetWithText(ChoiceChip, 'Custom'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('standard-custom-best-of')),
        '19',
      );
      await tester.scrollUntilVisible(
        find.byKey(NewMatchScreen.startKey),
        240,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(NewMatchScreen.startKey));
      await tester.pumpAndSettle();
      expect((await repository.listMatches(account.id)).single.bestOf, 19);
    },
  );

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
      await tester.tap(find.byKey(PlayScreen.startSnookerKey));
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
      expect(find.text('Shot timer'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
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
      await tester.tap(find.text('Home').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(HomeScreen.historyKey));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alex Player v Walk In'));
      await tester.pumpAndSettle();
      expect(find.text('Scoring history and head-to-head'), findsOneWidget);
      expect(find.textContaining('1–0'), findsWidgets);
    },
  );

  testWidgets('Standard UI advances from yellow to green after one saved tap', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryMatchRepository();
    var match = await repository.startMatch(
      createdBy: 'player-a',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'Player A', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'Player B', isGuest: true),
      ],
    );
    for (var red = 0; red < 15; red++) {
      match = (await repository.commit(
        match,
        const PotBall(SnookerBall.red),
      )).match!;
      match = (await repository.commit(
        match,
        const PotBall(SnookerBall.yellow),
      )).match!;
    }
    expect(match.state.frame.nextColourIndex, 0);
    expect(match.events, hasLength(30));

    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(match: match, repository: repository),
      ),
    );
    final yellow = find.byKey(const Key('ball-yellow'));
    await tester.ensureVisible(yellow);
    await tester.tap(yellow);
    await tester.pumpAndSettle();

    final saved = repository.matches.single;
    expect(saved.state.frame.nextColourIndex, 1);
    expect(saved.state.frame.scores[0], match.state.frame.scores[0] + 2);
    expect(saved.events, hasLength(31));
    expect(
      tester.widget<BallButton>(find.byKey(const Key('ball-green'))).enabled,
      isTrue,
    );
    expect(
      tester.widget<BallButton>(find.byKey(const Key('ball-yellow'))).enabled,
      isFalse,
    );
  });

  testWidgets('Snookered and escape controls record separate audited actions', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryMatchRepository();
    final match = MatchBook.start(
      id: 'snooker-status-controls',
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
          guestId: 'player-b',
        ),
      ],
      frameId: 'snooker-status-frame',
      startedAt: DateTime.utc(2026, 12, 7),
    );
    repository.matches.add(match);
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(match: match, repository: repository),
      ),
    );

    await tester.tap(find.byKey(const Key('snooker-mark-snookered')));
    await tester.pumpAndSettle();
    expect(repository.matches.single.state.frame.snookerInPlay, isTrue);
    expect(repository.matches.single.state.frame.striker, 1);
    expect(find.byKey(const Key('snooker-failed-escape')), findsOneWidget);
    expect(
      repository.matches.single.events.where(
        (event) => event.action is MarkSnookerLaid,
      ),
      hasLength(1),
    );

    await tester.tap(find.byKey(const Key('snooker-failed-escape')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm foul decision'));
    await tester.pumpAndSettle();
    final attempts = repository.matches.single.events
        .where((event) => event.action is DeclareFoul)
        .toList();
    expect(attempts, hasLength(1));
    expect((attempts.single.action as DeclareFoul).escapeAttempt, isTrue);
    expect(repository.matches.single.state.frame.scores, [4, 0]);
  });

  testWidgets('Standard shot timer records event-based elapsed time', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = MemoryMatchRepository();
    final match = MatchBook.start(
      id: 'timed-match',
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
          guestId: 'player-b',
        ),
      ],
      frameId: 'timed-frame',
      startedAt: DateTime.utc(2026, 12, 7),
    );
    repository.matches.add(match);
    await tester.pumpWidget(
      MaterialApp(
        home: LiveMatchScreen(match: match, repository: repository),
      ),
    );
    expect(find.text('Shot timer'), findsOneWidget);
    await tester.tap(find.byKey(const Key('fluke-marker')));
    await tester.pumpAndSettle();
    expect(find.text('Fluke armed'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
    await tester.tap(find.byKey(const Key('ball-red')));
    await tester.pumpAndSettle();
    final potEvent = repository.matches.single.events
        .where((event) => event.action is PotBall)
        .single;
    expect(potEvent.shotDurationMs, greaterThan(0));
    expect((potEvent.action as PotBall).isFluke, isTrue);
  });
}
