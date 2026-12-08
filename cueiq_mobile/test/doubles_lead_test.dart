import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/presentation/live_doubles_screen.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final mode in DoublesMode.values) {
    testWidgets(
      '${mode.label} shows live team lead through score and undo',
      (tester) async {
        tester.view.physicalSize = const Size(900, 1600);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        await tester.pumpWidget(
          MaterialApp(
            home: LiveDoublesScreen(
              match: _match(mode),
              repository: _MemoryDoublesRepository(),
            ),
          ),
        );

        expect(find.text('Scores Level'), findsOneWidget);
        expect(find.text('Umer · Saad'), findsOneWidget);
        expect(find.text('Alex · Maya'), findsOneWidget);

        await tester.tap(find.byKey(const Key('doubles-ball-red')));
        await _pumpAnimations(tester);
        final secondBall = mode == DoublesMode.v1
            ? SnookerBall.red
            : SnookerBall.yellow;
        if (mode == DoublesMode.v1) {
          await tester.tap(find.text('Miss'));
          await _pumpAnimations(tester);
          await tester.tap(find.text('Miss'));
          await _pumpAnimations(tester);
        }
        await tester.tap(find.byKey(Key('doubles-ball-${secondBall.name}')));
        await _pumpAnimations(tester);

        final teamAScore = secondBall == SnookerBall.red ? 2 : 3;
        final teamALead = teamAScore;
        expect(
          find.text('Team A leading by $teamALead points'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(LiveDoublesScreen.undoKey));
        await _pumpAnimations(tester);
        expect(find.text('Team A leading by 1 point'), findsOneWidget);

        // Repeating the undone shot is the app's existing redo path.
        await tester.tap(find.byKey(Key('doubles-ball-${secondBall.name}')));
        await _pumpAnimations(tester);
        expect(
          find.text('Team A leading by $teamALead points'),
          findsOneWidget,
        );

      },
    );
  }
}

Future<void> _pumpAnimations(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 350));

DoublesMatchRecord _match(DoublesMode mode) => DoublesBook.start(
  id: 'match-${mode.name}',
  createdBy: 'scorer',
  mode: mode,
  bestOf: 3,
  players: const [
    DoublesPlayer(slot: 0, displayName: 'Umer', isGuest: true, guestId: 'umer'),
    DoublesPlayer(slot: 1, displayName: 'Alex', isGuest: true, guestId: 'alex'),
    DoublesPlayer(slot: 2, displayName: 'Saad', isGuest: true, guestId: 'saad'),
    DoublesPlayer(slot: 3, displayName: 'Maya', isGuest: true, guestId: 'maya'),
  ],
  frameId: 'frame-1',
  startedAt: DateTime.utc(2026),
);

class _MemoryDoublesRepository implements DoublesRepository {
  @override
  Future<DoublesCommit> commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    int? shotDurationMs,
  }) async => DoublesBook.commit(match, action, shotDurationMs: shotDurationMs);

  @override
  Future<DoublesCommit> undo(DoublesMatchRecord match) async =>
      DoublesBook.undo(match);

  @override
  Future<DoublesMatchRecord?> getMatch(String id) async => null;

  @override
  Future<List<DoublesMatchRecord>> listMatches(
    String userId,
    DoublesMode mode,
  ) async => const [];

  @override
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    DoublesScoringMethod scoringMethod = DoublesScoringMethod.detailed,
    required int bestOf,
    required List<DoublesPlayer> players,
  }) => throw UnimplementedError();
}
