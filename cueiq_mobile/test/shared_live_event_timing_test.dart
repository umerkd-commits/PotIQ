import 'dart:async';

import 'package:cueiq_mobile/features/live_match/live_match_realtime.dart';
import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:cueiq_mobile/features/live_match/shared_live_gameplay_screen.dart';
import 'package:cueiq_mobile/features/snooker/presentation/shot_timer_display.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('read model preserves server event and match start timestamps', () {
    final snapshot = LiveMatchSnapshot.fromJson({
      'match': {
        'id': 'match-id',
        'created_by': 'player-a',
        'manager_id': 'player-a',
        'game_mode': 'snooker_standard',
        'status': 'live',
        'settings': {},
        'initial_snapshot': {},
        'sequence_no': 3,
        'join_open': true,
        'started_at': '2026-12-07T12:00:00.000Z',
      },
      'participants': [],
      'events': [
        {
          'id': 'scoring-event',
          'sequence_no': 3,
          'actor_id': 'player-a',
          'idempotency_key': 'action-key',
          'event_type': 'scoring_action',
          'payload': {'command': {}, 'audit': {}},
          'reference_event_id': null,
          'created_at': '2026-12-07T12:00:04.000Z',
        },
      ],
      'state': {},
    });

    expect(
      snapshot.startedAt,
      DateTime.parse('2026-12-07T12:00:00.000Z').toLocal(),
    );
    expect(
      snapshot.events.single.createdAt,
      DateTime.parse('2026-12-07T12:00:04.000Z').toLocal(),
    );
  });

  test(
    'undo excludes the reversed action and uses the prior effective event',
    () {
      final match = _snapshot(
        mode: LiveGameMode.doublesV1,
        startedAt: DateTime.fromMillisecondsSinceEpoch(1000),
        events: [
          _event(id: 'event-1', key: 'key-1', sequence: 2, atMs: 2000),
          _event(id: 'event-2', key: 'key-2', sequence: 3, atMs: 3000),
          _event(
            id: 'undo-event',
            key: 'undo-key',
            sequence: 4,
            atMs: 4000,
            referenceEventId: 'event-2',
            audit: {'undoesEventId': 'key-2'},
          ),
        ],
      );

      final anchor = sharedLiveEventTimerAnchor(match);
      expect(anchor?.source, SharedLiveEventTimerSource.scoringAction);
      expect(anchor?.startedAt.millisecondsSinceEpoch, 2000);
    },
  );

  test('corrected event becomes the new effective event anchor', () {
    final match = _snapshot(
      mode: LiveGameMode.standardSnooker,
      startedAt: DateTime.fromMillisecondsSinceEpoch(1000),
      events: [
        _event(id: 'event-1', key: 'key-1', sequence: 2, atMs: 2000),
        _event(
          id: 'undo-event',
          key: 'undo-key',
          sequence: 3,
          atMs: 3000,
          referenceEventId: 'event-1',
          audit: {'undoesEventId': 'key-1'},
        ),
        _event(id: 'corrected', key: 'key-corrected', sequence: 4, atMs: 5000),
      ],
    );

    expect(
      sharedLiveEventTimerAnchor(match)?.startedAt.millisecondsSinceEpoch,
      5000,
    );
  });

  testWidgets(
    'all shared non-Shootout snooker modes show persisted entry time',
    (tester) async {
      final startedAt = DateTime.now().subtract(const Duration(minutes: 3));
      final eventAt = DateTime.now().subtract(const Duration(minutes: 2));
      final modes = [
        LiveGameMode.standardSnooker,
        LiveGameMode.doublesV1,
        LiveGameMode.doublesV2,
        LiveGameMode.century,
        LiveGameMode.teamCentury,
      ];

      for (final mode in modes) {
        await tester.pumpWidget(
          MaterialApp(
            home: SharedLiveGameplayScreen(
              accountId: 'player-a',
              matchId: 'match-id',
              matches: LiveMatchRepository(_Transport()),
              realtime: _Realtime(
                _snapshot(
                  mode: mode,
                  startedAt: startedAt,
                  events: [
                    _event(
                      id: 'score-$mode',
                      key: 'key-$mode',
                      sequence: 3,
                      atMs: eventAt.millisecondsSinceEpoch,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('Since last scoring event'), findsOneWidget);
        final shownSeconds = _shownTimerSeconds(tester);
        final expectedSeconds = DateTime.now().difference(eventAt).inSeconds;
        expect(shownSeconds, inInclusiveRange(expectedSeconds - 1, expectedSeconds + 1));
        expect(
          find.byKey(const ValueKey('shared-event-entry-timer')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull, reason: mode.wireValue);
      }
    },
  );

  testWidgets('canonical refresh does not reset the persisted event anchor', (
    tester,
  ) async {
    final startedAt = DateTime.now().subtract(const Duration(minutes: 3));
    final eventAt = DateTime.now().subtract(const Duration(minutes: 2));
    final events = [
      _event(
        id: 'score-event',
        key: 'score-key',
        sequence: 3,
        atMs: eventAt.millisecondsSinceEpoch,
      ),
    ];
    final realtime = _StreamingRealtime();
    addTearDown(realtime.controller.close);

    await tester.pumpWidget(
      MaterialApp(
        home: SharedLiveGameplayScreen(
          accountId: 'player-a',
          matchId: 'match-id',
          matches: LiveMatchRepository(_Transport()),
          realtime: realtime,
        ),
      ),
    );
    realtime.controller.add(
      _snapshot(
        mode: LiveGameMode.doublesV2,
        startedAt: startedAt,
        sequence: 3,
        events: events,
      ),
    );
    await tester.pump();
    expect(find.text('Since last scoring event'), findsOneWidget);
    final initialSeconds = _shownTimerSeconds(tester);
    final expectedInitial = DateTime.now().difference(eventAt).inSeconds;
    expect(
      initialSeconds,
      inInclusiveRange(expectedInitial - 1, expectedInitial + 1),
    );

    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 3)),
    );
    realtime.controller.add(
      _snapshot(
        mode: LiveGameMode.doublesV2,
        startedAt: startedAt,
        sequence: 4,
        events: events,
      ),
    );
    await tester.pump();
    expect(find.text('Since last scoring event'), findsOneWidget);
    final refreshedSeconds = _shownTimerSeconds(tester);
    final expectedRefreshed = DateTime.now().difference(eventAt).inSeconds;
    expect(
      refreshedSeconds,
      inInclusiveRange(expectedRefreshed - 1, expectedRefreshed + 1),
    );
    expect(refreshedSeconds, greaterThan(initialSeconds));
  });
}

LiveMatchEvent _event({
  required String id,
  required String key,
  required int sequence,
  required int atMs,
  String? referenceEventId,
  Map<String, dynamic> audit = const {},
}) => LiveMatchEvent(
  id: id,
  sequence: sequence,
  actorId: 'player-a',
  idempotencyKey: key,
  type: 'scoring_action',
  payload: {
    'audit': audit,
    'command': {
      'command': {'type': 'pot'},
    },
  },
  referenceEventId: referenceEventId,
  createdAt: DateTime.fromMillisecondsSinceEpoch(atMs),
);

LiveMatchSnapshot _snapshot({
  required LiveGameMode mode,
  required DateTime startedAt,
  required List<LiveMatchEvent> events,
  int sequence = 4,
}) => LiveMatchSnapshot(
  id: 'match-id',
  creatorId: 'player-a',
  managerId: 'player-a',
  mode: mode,
  status: LiveMatchStatus.live,
  settings: const {},
  initialSnapshot: const {},
  sequence: sequence,
  joinOpen: false,
  participants: [
    for (final id in ['player-a', 'player-b'])
      LiveMatchParticipant(
        id: '$id-participant',
        userId: id,
        role: LiveParticipantRole.viewer,
        approvalStatus: LiveApprovalStatus.approved,
        joinedAt: DateTime.utc(2026),
      ),
  ],
  events: events,
  canonicalState: switch (mode) {
    LiveGameMode.standardSnooker ||
    LiveGameMode.doublesV1 ||
    LiveGameMode.doublesV2 => {
      'status': 'live',
      'playerIds': ['player-a', 'player-b'],
      'frameNumber': 1,
      'frameWins': [0, 0],
      'frame': {
        'scores': [0, 0],
        'strikerSlot': 0,
        'pending': 'none',
        'redsRemaining': 15,
      },
    },
    LiveGameMode.century => {
      'status': 'live',
      'players': [
        {'id': 'player-a', 'name': 'Player A', 'score': 0, 'target': 100},
        {'id': 'player-b', 'name': 'Player B', 'score': 0, 'target': 100},
      ],
      'currentPlayerId': 'player-a',
      'pendingYellowDecision': false,
    },
    LiveGameMode.teamCentury => {
      'status': 'live',
      'players': [
        {'id': 'player-a', 'name': 'Player A', 'score': 0, 'team': 'A'},
        {'id': 'player-b', 'name': 'Player B', 'score': 0, 'team': 'B'},
      ],
      'teamScores': {'A': 0, 'B': 0},
      'currentPlayerId': 'player-a',
      'pendingYellowDecision': false,
    },
    LiveGameMode.shootout || LiveGameMode.points => const {},
  },
  startedAt: startedAt,
);

class _Transport implements LiveMatchTransport {
  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async =>
      throw StateError('The event-timing test does not issue requests.');
}

class _Realtime implements LiveMatchRealtime {
  _Realtime(this.snapshot);
  final LiveMatchSnapshot snapshot;

  @override
  SupabaseClient get client => throw UnimplementedError();
  @override
  LiveMatchRepository get matches => throw UnimplementedError();
  @override
  Stream<LiveMatchSnapshot> watch(String matchId) => Stream.value(snapshot);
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
