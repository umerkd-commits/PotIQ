import 'dart:async';

import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:cueiq_mobile/features/live_match/shared_live_gameplay_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/shot_timer_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('shot start follows the latest effective physical shot event', () {
    final state = _pointsState(
      createdAtMs: 1000,
      events: [
        _pointsEvent(id: 'shot-1', type: 'shot', atMs: 2000),
        _pointsEvent(id: 'rates', type: 'rates_changed', atMs: 5000),
        _pointsEvent(id: 'shot-2', type: 'shot', atMs: 7000),
        _pointsEvent(
          id: 'undo-shot-2',
          type: 'undo',
          atMs: 8000,
          undoesEventId: 'shot-2',
        ),
      ],
    );

    expect(pointsShotStartedAtMs(state), 2000);
    expect(pointsShotElapsedSeconds(nowMs: 18000, startedAtMs: 2000), 16);
  });

  test('frame start and opening timestamp anchor the first shot', () {
    final opening = _pointsState(createdAtMs: 1000, events: const []);
    expect(pointsShotStartedAtMs(opening), 1000);

    final nextFrame = _pointsState(
      createdAtMs: 1000,
      frame: 2,
      events: [
        _pointsEvent(
          id: 'frame-2',
          type: 'frame_started',
          frame: 2,
          atMs: 9000,
        ),
      ],
    );
    expect(pointsShotStartedAtMs(nextFrame), 9000);
  });

  testWidgets('live scoreboard count-up survives canonical reconnect updates', (
    tester,
  ) async {
    final startedAtMs = DateTime.now().millisecondsSinceEpoch - 120000;
    final realtime = _StreamingRealtime();
    addTearDown(realtime.controller.close);
    final snapshot = _snapshot(startedAtMs: startedAtMs, sequence: 5);

    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'points-match',
          matches: LiveMatchRepository(_Transport()),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(snapshot);
    await tester.pump();
    expect(find.text('Shot timer'), findsOneWidget);
    final initialSeconds = _shownTimerSeconds(tester);
    final expectedInitial =
        (DateTime.now().millisecondsSinceEpoch - startedAtMs) ~/ 1000;
    expect(
      initialSeconds,
      inInclusiveRange(expectedInitial - 1, expectedInitial + 1),
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );

    // A realtime refresh supplies the same server event timestamp. It must not
    // replace the elapsed time with a new local start time.
    realtime.controller.add(_snapshot(startedAtMs: startedAtMs, sequence: 6));
    await tester.pump();
    final refreshedSeconds = _shownTimerSeconds(tester);
    final expectedRefreshed =
        (DateTime.now().millisecondsSinceEpoch - startedAtMs) ~/ 1000;
    expect(
      refreshedSeconds,
      inInclusiveRange(expectedRefreshed - 1, expectedRefreshed + 1),
    );
    expect(refreshedSeconds, greaterThan(initialSeconds));
    expect(tester.takeException(), isNull);
  });

  testWidgets('shot timer catches up from its event anchor on app resume', (
    tester,
  ) async {
    final startedAtMs = DateTime.now().millisecondsSinceEpoch - 120000;
    final realtime = _StreamingRealtime();
    addTearDown(realtime.controller.close);
    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'points-match',
          matches: LiveMatchRepository(_Transport()),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(_snapshot(startedAtMs: startedAtMs, sequence: 5));
    await tester.pump();
    expect(find.text('Shot timer'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 1200)),
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    expect(find.text('02:01'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Map<String, dynamic> _pointsState({
  required int createdAtMs,
  required List<Map<String, Object?>> events,
  int frame = 1,
}) => {
  'createdAtMs': createdAtMs,
  'events': events,
  'status': 'live',
  'turnOrder': ['player-a', 'player-b'],
  'turnIndex': 0,
  'ledger': {
    'frame': frame,
    'frameBoundary': false,
    'matchEnded': false,
    'seatOrder': ['player-a', 'player-b'],
    'players': [
      {'id': 'player-a', 'name': 'Player A', 'active': true, 'balance': 0},
      {'id': 'player-b', 'name': 'Player B', 'active': true, 'balance': 0},
    ],
    'tBalance': 0,
    'currentFrameScores': {'player-a': 0, 'player-b': 0},
  },
  'table': {
    'frame': {'pending': 'none'},
  },
};

Map<String, Object?> _pointsEvent({
  required String id,
  required String type,
  required int atMs,
  int frame = 1,
  String? undoesEventId,
}) => {
  'id': id,
  'index': 0,
  'frame': frame,
  'type': type,
  'atMs': atMs,
  'undoesEventId': undoesEventId,
};

LiveMatchSnapshot _snapshot({required int startedAtMs, required int sequence}) {
  final state = _pointsState(
    createdAtMs: startedAtMs - 100000,
    events: [
      _pointsEvent(id: 'shot-1', type: 'shot', atMs: startedAtMs),
      _pointsEvent(
        id: 'rate-change',
        type: 'rates_changed',
        atMs: startedAtMs + 1000,
      ),
    ],
  );
  return LiveMatchSnapshot(
    id: 'points-match',
    creatorId: 'player-a',
    managerId: 'player-a',
    mode: LiveGameMode.points,
    status: LiveMatchStatus.live,
    settings: const {},
    initialSnapshot: const {},
    sequence: sequence,
    joinOpen: true,
    participants: [
      LiveMatchParticipant(
        id: 'player-a-participant',
        userId: 'player-a',
        role: LiveParticipantRole.viewer,
        approvalStatus: LiveApprovalStatus.approved,
        joinedAt: DateTime.utc(2026),
      ),
    ],
    events: const [],
    canonicalState: state,
  );
}

class _Transport implements LiveMatchTransport {
  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async =>
      throw StateError('This test does not issue transport requests.');
}

class _StreamingRealtime implements LiveMatchRealtime {
  final controller = StreamController<LiveMatchSnapshot>.broadcast();

  @override
  SupabaseClient get client => throw UnimplementedError();
  @override
  LiveMatchRepository get matches => throw UnimplementedError();
  @override
  Stream<LiveMatchSnapshot> watch(String matchId) => controller.stream;
}

int _shownTimerSeconds(WidgetTester tester) {
  final formatted = tester.widget<ShotTimerDisplay>(
    find.byType(ShotTimerDisplay),
  ).formattedTime;
  final parts = formatted.split(':');
  return int.parse(parts.first) * 60 + int.parse(parts.last);
}
