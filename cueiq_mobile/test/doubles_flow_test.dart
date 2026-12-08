import 'dart:async';

import 'package:cueiq_mobile/app/potiq_app.dart';
import 'package:cueiq_mobile/features/authentication/presentation/sign_in_screen.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/presentation/live_doubles_screen.dart';
import 'package:cueiq_mobile/features/doubles/presentation/new_doubles_screen.dart';
import 'package:cueiq_mobile/features/live_match/presentation/dedicated_scoreboard_screen.dart';
import 'package:cueiq_mobile/features/play/play_screen.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/presentation/ball_style.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_auth_repository.dart';

void main() {
  testWidgets(
    'a final-clearance pot disables duplicate input until its event is saved',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final repository = _GatedDoublesRepository();
      var match = await repository.startMatch(
        createdBy: 'player-a',
        mode: DoublesMode.v1,
        bestOf: 1,
        players: [
          for (var slot = 0; slot < 4; slot++)
            DoublesPlayer(
              slot: slot,
              displayName: 'Player $slot',
              isGuest: true,
            ),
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
      repository.commitCalls = 0;
      repository.gate = Completer<void>();
      expect(match.state.frame.coloursPhase, isTrue);
      expect(match.state.matchOver, isFalse);
      await tester.pumpWidget(
        MaterialApp(
          home: LiveDoublesScreen(match: match, repository: repository),
        ),
      );
      await tester.pumpAndSettle();

      final yellow = find.byKey(const Key('doubles-ball-yellow'));
      await tester.ensureVisible(yellow);
      await tester.tap(yellow);
      await tester.pump();
      expect(repository.commitCalls, 1);
      expect(tester.widget<BallButton>(yellow).enabled, isFalse);

      await tester.tap(yellow, warnIfMissed: false);
      expect(repository.commitCalls, 1);
      repository.gate!.complete();
      await tester.pumpAndSettle();

      expect(repository.matches.single.state.frame.nextColourIndex, 1);
      expect(repository.matches.single.state.frame.scores, [47, 0]);
      expect(
        tester
            .widget<BallButton>(find.byKey(const Key('doubles-ball-green')))
            .enabled,
        isTrue,
      );
      expect(repository.matches.single.events, hasLength(31));
    },
  );

  testWidgets('a doubles V1 match can be started, scored, and undone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(PotiqApp(authRepository: FakeAuthRepository()));
    await tester.enterText(find.byKey(SignInScreen.emailKey), 'alex@potiq.app');
    await tester.enterText(find.byKey(SignInScreen.passwordKey), 'longenough');
    await tester.tap(find.byKey(SignInScreen.submitKey));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Play'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(PlayScreen.startDoublesKey));
    await tester.pumpAndSettle();
    expect(find.text('Alternate Visit'), findsOneWidget);
    await tester.tap(find.text('Alternate Visit'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('doubles-name-1')), 'A2');
    await tester.enterText(find.byKey(const Key('doubles-name-2')), 'B1');
    await tester.enterText(find.byKey(const Key('doubles-name-3')), 'B2');
    await tester.tap(find.byKey(NewDoublesScreen.startKey));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(LiveDoublesScreen.scoreboardKey));
    await tester.pumpAndSettle();
    expect(find.byType(DedicatedScoreboardScreen), findsOneWidget);
    expect(find.text('READ ONLY'), findsNWidgets(2));
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('At the table: A1 Alex Player'), findsOneWidget);
    expect(find.byKey(const Key('doubles-mark-snookered')), findsOneWidget);
    expect(find.text('Scores Level'), findsOneWidget);
    await tester.tap(find.byKey(const Key('doubles-ball-red')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Break 1'), findsOneWidget);
    expect(find.text('Team A leading by 1 point'), findsOneWidget);

    await tester.tap(find.text('Extra details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('A1 Alex Player: 1 points'), findsOneWidget);

    await tester.tap(find.byKey(LiveDoublesScreen.undoKey));
    await tester.pumpAndSettle();
    expect(find.textContaining('A1 Alex Player: 0 points'), findsOneWidget);
    expect(find.textContaining('Break 0'), findsOneWidget);
    expect(find.text('Scores Level'), findsOneWidget);
  });
}

class _GatedDoublesRepository extends MemoryDoublesRepository {
  Completer<void>? gate;
  int commitCalls = 0;

  @override
  Future<DoublesCommit> commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    int? shotDurationMs,
  }) async {
    commitCalls++;
    final result = await super.commit(
      match,
      action,
      shotDurationMs: shotDurationMs,
    );
    final pending = gate;
    if (pending != null) await pending.future;
    return result;
  }
}
