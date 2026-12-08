import 'package:cueiq_mobile/features/live_match/live_match_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'create sends selected mode and returns one-time invitation material',
    () async {
      final transport = _FakeTransport((body) {
        expect(body['action'], 'create');
        expect(body['game_mode'], 'snooker_doubles_v2');
        expect(body['settings'], {'best_of': 5});
        return {
          'match_id': 'match-id',
          'join_token': 'one-time-token',
          'backup_code': 'ABCDE-FG234',
          'sequence_no': 1,
          'status': 'joining',
        };
      });

      final invite = await LiveMatchRepository(transport)
          .create(mode: LiveGameMode.doublesV2, settings: const {'best_of': 5});

      expect(invite.matchId, 'match-id');
      expect(invite.joinToken, 'one-time-token');
      expect(invite.sequence, 1);
    },
  );

  test('join supports a backup code and parses pending approval', () async {
    final transport = _FakeTransport((body) {
      expect(body['action'], 'join');
      expect(body['backup_code'], '23456-789AB');
      return {
        'match_id': 'match-id',
        'participant_id': 'participant-id',
        'approval_status': 'pending',
        'duplicate': false,
      };
    });

    final joined = await LiveMatchRepository(transport)
        .join(backupCode: '23456-789AB');

    expect(joined.approvalStatus, LiveApprovalStatus.pending);
    expect(joined.duplicate, isFalse);
  });

  test(
    'approval sends the selected role and a stable idempotency key',
    () async {
      final transport = _FakeTransport((body) {
        expect(body['action'], 'approve_join');
        expect(body['role'], 'viewer');
        expect(body['idempotency_key'], 'approval-key');
        return {
          'match_id': 'match-id',
          'sequence_no': 3,
          'approval_status': 'approved',
          'duplicate': false,
        };
      });
      final result = await LiveMatchRepository(transport).approveJoin(
        'match-id',
        'late-player',
        approve: true,
        role: LiveParticipantRole.viewer,
        idempotencyKey: 'approval-key',
      );
      expect(result.sequence, 3);
    },
  );

  test(
    'Points departure role change carries the stable boundary key',
    () async {
      final transport = _FakeTransport((body) {
        expect(body['action'], 'set_role');
        expect(body['user_id'], 'player-b');
        expect(body['role'], 'viewer');
        expect(body['idempotency_key'], 'departure-key');
        return {'match_id': 'match-id', 'sequence_no': 7};
      });
      final result = await LiveMatchRepository(transport).setRole(
        'match-id',
        'player-b',
        LiveParticipantRole.viewer,
        idempotencyKey: 'departure-key',
      );
      expect(result.sequence, 7);
    },
  );

  test(
    'start sends roster-dependent settings to the manager-only boundary',
    () async {
      final transport = _FakeTransport((body) {
        expect(body['action'], 'start');
        expect(body['start_settings'], {
          'targets': {'player-a': 100, 'player-b': 150},
        });
        return {'match_id': 'match-id', 'sequence_no': 4, 'duplicate': false};
      });
      final result = await LiveMatchRepository(transport).start(
        'match-id',
        startSettings: const {
          'targets': {'player-a': 100, 'player-b': 150},
        },
      );
      expect(result.sequence, 4);
    },
  );

  test('event append preserves ordering and idempotency envelope', () async {
    final transport = _FakeTransport((body) {
      expect(body['action'], 'append_event');
      expect(body['expected_sequence'], 9);
      expect(body['idempotency_key'], 'event-key');
      expect(body['reference_event_id'], 'prior-event');
      return {
        'match_id': 'match-id',
        'sequence_no': 10,
        'event_id': 'event-id',
        'duplicate': false,
      };
    });

    final result = await LiveMatchRepository(transport).appendEvent(
      matchId: 'match-id',
      expectedSequence: 9,
      idempotencyKey: 'event-key',
      eventType: 'pot',
      payload: const {'ball': 'red'},
      referenceEventId: 'prior-event',
    );

    expect(result.sequence, 10);
    expect(result.eventId, 'event-id');
  });

  test('read parses match, participants, and ordered event snapshot', () async {
    final transport = _FakeTransport(
      (_) => {
        'match': {
          'id': 'match-id',
          'created_by': 'creator',
          'manager_id': 'manager',
          'game_mode': 'points',
          'status': 'live',
          'settings': {'frames': 3},
          'initial_snapshot': {},
          'sequence_no': 4,
          'join_open': true,
        },
        'state': {
          'scores': [3, 0],
          'striker': 0,
        },
        'participants': [
          {
            'id': 'participant-id',
            'user_id': 'player',
            'role': 'viewer',
            'approval_status': 'approved',
            'joined_at': '2026-12-06T12:00:00Z',
          },
        ],
        'events': [
          {
            'id': 'event-id',
            'sequence_no': 4,
            'actor_id': 'manager',
            'idempotency_key': 'key',
            'event_type': 'score',
            'payload': {'points': 1},
          },
        ],
      },
    );

    final snapshot = await LiveMatchRepository(transport).read('match-id');
    expect(snapshot.mode, LiveGameMode.points);
    expect(snapshot.participants.single.role, LiveParticipantRole.viewer);
    expect(snapshot.events.single.sequence, 4);
    expect(snapshot.canonicalState, {
      'scores': [3, 0],
      'striker': 0,
    });
  });

  test(
    'listMine parses only the summaries returned by the authorized service',
    () async {
      final transport = _FakeTransport(
        (_) => {
          'matches': [
            {
              'id': 'match-id',
              'manager_id': 'manager-id',
              'game_mode': 'team_century',
              'status': 'completed',
              'created_at': '2026-12-06T12:00:00Z',
              'sequence_no': 8,
            },
          ],
        },
      );
      final matches = await LiveMatchRepository(transport).listMine();
      expect(matches.single.mode, LiveGameMode.teamCentury);
      expect(matches.single.status, LiveMatchStatus.completed);
      expect(matches.single.sequence, 8);
    },
  );

  test(
    'stale sequence error retains current sequence for safe recovery',
    () async {
      final transport = _FakeTransport(
        (_) => throw const LiveMatchServiceException(
          'Reload match events before retrying.',
          status: 409,
          code: 'stale_sequence',
          currentSequence: 12,
        ),
      );

      await expectLater(
        LiveMatchRepository(transport).appendEvent(
          matchId: 'match-id',
          expectedSequence: 11,
          idempotencyKey: 'key',
          eventType: 'score',
          payload: const {},
        ),
        throwsA(
          isA<LiveMatchServiceException>().having(
            (error) => error.currentSequence,
            'current sequence',
            12,
          ),
        ),
      );
    },
  );
}

class _FakeTransport implements LiveMatchTransport {
  _FakeTransport(this.handler);
  final Map<String, dynamic> Function(Map<String, Object?> body) handler;

  @override
  Future<Map<String, dynamic>> post(Map<String, Object?> body) async =>
      handler(body);
}
