import 'dart:async';
import 'dart:io';

import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/local_first_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/local_match_store.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/match_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Quick Scoring survives offline persistence, reopen, and undo replay',
    () async {
      final harness = await _Harness.create();
      harness.sync.offline = true;
      var match = await harness.repository.startMatch(
        createdBy: 'player-1',
        bestOf: 1,
        players: const [
          MatchParticipant(slot: 0, displayName: 'Alex', isGuest: true),
          MatchParticipant(slot: 1, displayName: 'Sam', isGuest: true),
        ],
      );
      match = (await harness.repository.commit(
        match,
        const SetQuickScoring(true),
      )).match!;
      match = (await harness.repository.commit(
        match,
        const QuickAddPoints(side: 0, points: 40),
      )).match!;
      match = (await harness.repository.commit(
        match,
        const QuickAddPoints(side: 1, points: 10),
      )).match!;
      match = (await harness.repository.commit(
        match,
        const EndQuickFrame(1),
      )).match!;
      expect(match.state.matchWinner, 1);

      final reopened = LocalFirstMatchRepository(
        remote: harness.sync,
        store: LocalMatchStore(root: harness.directory),
      );
      var loaded = (await reopened.getMatch(match.id))!;
      expect(loaded.usesQuickScoring, isTrue);
      expect(loaded.state.matchWinner, 1);
      expect(loaded.state.completedFrames.single.scores, [40, 10]);
      expect(
        loaded.events.map((event) => event.action),
        contains(isA<QuickAddPoints>()),
      );

      loaded = (await reopened.undo(loaded)).match!;
      expect(loaded.state.matchOver, isFalse);
      expect(loaded.state.frame.scores, [40, 10]);
      expect(MatchBook.replay(1, loaded.events).frame.scores, [40, 10]);
    },
  );

  test('an accepted shot is durable before upload and a rejected shot is not stored', () async {
    final harness = await _Harness.create();
    final match = await harness.repository.startMatch(
      createdBy: 'player-1',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(slot: 1, displayName: 'Walk In', isGuest: true),
      ],
    );

    final rejected = await harness.repository.commit(
      match,
      const PotBall(SnookerBall.black),
    );
    expect(rejected.match, isNull);
    expect(rejected.error, isNotNull);
    expect(harness.sync.attempts, isEmpty);
    expect((await harness.store.load(match.id))!.match.events, isEmpty);

    final accepted = await harness.repository.commit(
      match,
      const PotBall(SnookerBall.red),
    );
    final saved = accepted.match!;
    expect(accepted.error, isNull);
    expect(saved.state.frame.scores, [1, 0]);
    expect(saved.state.frame.reds, 14);
    expect(harness.sync.attempts, [saved.events.single.id]);
    expect(harness.sync.sawDurableFileFirst, isTrue);

    final persisted = await harness.store.load(match.id);
    expect(persisted!.records.single.uploaded, isTrue);
    expect(persisted.records.single.localSequence, 1);
    expect(persisted.records.single.originDeviceId, isNot('server'));
    final raw = await File('${harness.directory.path}/matches/${match.id}.json')
        .readAsString();
    expect(raw, contains(saved.events.single.id));
    expect(raw, contains('"localSequence"'));
    expect(raw, contains('"serverEventIndex"'));
  });

  test(
    'a closed app reopens the latest score, history, and undo state',
    () async {
      final harness = await _Harness.create();
      final started = await harness.repository.startMatch(
        createdBy: 'player-1',
        bestOf: 1,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Alex',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Sam',
            isGuest: false,
            userId: 'player-2',
          ),
        ],
      );
      final scored = (await harness.repository.commit(
        started,
        const PotBall(SnookerBall.red),
      )).match!;
      final undone = (await harness.repository.undo(scored)).match!;
      expect(undone.state.frame.scores, [0, 0]);
      expect(undone.state.frame.reds, 15);
      expect(undone.events, hasLength(2));

      final reopenedStore = LocalMatchStore(root: harness.directory);
      final reopened = LocalFirstMatchRepository(
        remote: harness.sync,
        store: reopenedStore,
      );
      final loaded = await reopened.getMatch(started.id);
      expect(loaded!.state.frame.scores, [0, 0]);
      expect(loaded.state.frame.reds, 15);
      expect(
        loaded.events.map((event) => event.id),
        undone.events.map((event) => event.id),
      );
      expect(loaded.events.last.undoesEventId, scored.events.single.id);
      expect(loaded.events.last.isUndo, isTrue);

      harness.sync.remoteDown = true;
      final listed = await reopened.listMatches('player-1');
      expect(listed.single.state.frame.reds, 15);
      expect(listed.single.events, hasLength(2));
    },
  );

  test('a failed upload stays on the phone and a retry does not create a second action', () async {
    final harness = await _Harness.create();
    harness.sync.offline = true;
    final started = await harness.repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(slot: 1, displayName: 'Guest', isGuest: true),
      ],
    );
    final pending = await harness.repository.commit(
      started,
      const PotBall(SnookerBall.red),
    );
    expect(pending.match!.state.frame.scores, [1, 0]);
    expect(pending.error, LocalFirstMatchRepository.pendingNotice);
    expect(harness.sync.stored, isEmpty);
    expect((await harness.store.load(started.id))!.pendingEvents, hasLength(1));
    final eventId = pending.match!.events.single.id;

    harness.sync.offline = false;
    final synced = await harness.repository.getMatch(started.id);
    expect(synced!.state.frame.scores, [1, 0]);
    expect(harness.sync.attempts, [eventId]);
    expect(harness.sync.stored, [eventId]);
    expect(
      (await harness.store.load(started.id))!.records.single.uploaded,
      isTrue,
    );

    await harness.sync.publishAccepted(synced, synced);
    await harness.sync.publishAccepted(synced, synced);
    expect(harness.sync.attempts, [eventId, eventId, eventId]);
    expect(harness.sync.stored, [eventId]);
  });

  test('a stalled remote upload cannot block local scoring confirmation', () async {
    final harness = await _Harness.create();
    harness.sync.uploadGate = Completer<void>();
    final repository = LocalFirstMatchRepository(
      remote: harness.sync,
      store: harness.store,
      uploadTimeout: const Duration(milliseconds: 20),
    );
    final started = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'Player 1', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'Player 2', isGuest: true),
      ],
    );

    final result = await repository.commit(started, const SetQuickScoring(true));

    expect(result.match!.state.quickScoring, isTrue);
    expect(result.error, LocalFirstMatchRepository.pendingNotice);
    expect((await harness.store.load(started.id))!.pendingEvents, hasLength(1));
    expect(harness.sync.sawDurableFileFirst, isTrue);
    harness.sync.uploadGate!.complete();
    await harness.directory.delete(recursive: true);
  });

  test('Fluke and a mixed multi-red shot survive offline recovery with the same event order', () async {
    final harness = await _Harness.create();
    harness.sync.offline = true;
    final started = await harness.repository.startMatch(
      createdBy: 'player-1',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Sam',
          isGuest: false,
          userId: 'player-2',
        ),
      ],
    );
    final armed = (await harness.repository.commit(
      started,
      const SetFlukeMarker(true),
    )).match!;
    final scored = (await harness.repository.commit(
      armed,
      const PotMultipleReds([
        PotAnnotation.intentional,
        PotAnnotation.fluke,
        PotAnnotation.fluke,
      ]),
    )).match!;
    final marked = (await harness.repository.commit(
      scored,
      MarkBreakOff(scored.events.last.id),
    )).match!;
    final originalIds = marked.events.map((event) => event.id).toList();
    expect(scored.state.frame.scores, [3, 0]);
    expect(scored.state.frame.reds, 12);
    expect(scored.state.frame.flukeArmed, isFalse);
    expect(marked.events.last.action, isA<MarkBreakOff>());
    expect(marked.events.last.playerSlot, 0);

    final recovered = (await harness.store.load(started.id))!.match;
    expect(recovered.events.map((event) => event.id), originalIds);
    expect(recovered.state.frame.scores, [3, 0]);
    expect(recovered.state.frame.reds, 12);
    expect((recovered.events[1].action as PotMultipleReds).annotations, [
      PotAnnotation.intentional,
      PotAnnotation.fluke,
      PotAnnotation.fluke,
    ]);
    expect(recovered.events.last.action, isA<MarkBreakOff>());
    expect(
      MatchBook.replay(recovered.bestOf, recovered.events).frame.striker,
      recovered.state.frame.striker,
    );

    final undoBreakOff = (await harness.repository.undo(recovered)).match!;
    final undoMultiRed = (await harness.repository.undo(undoBreakOff)).match!;
    expect(undoMultiRed.state.frame.scores, [0, 0]);
    expect(undoMultiRed.state.frame.reds, 15);
    expect(undoMultiRed.state.frame.flukeArmed, isTrue);
    expect((undoMultiRed.events[1].action as PotMultipleReds).annotations, [
      PotAnnotation.intentional,
      PotAnnotation.fluke,
      PotAnnotation.fluke,
    ]);
    expect(
      MatchBook.replay(
        undoMultiRed.bestOf,
        undoMultiRed.events,
      ).frame.flukeArmed,
      isTrue,
    );

    harness.sync.offline = false;
    final synced = await harness.repository.getMatch(started.id);
    expect(
      synced!.events.map((event) => event.id),
      undoMultiRed.events.map((event) => event.id),
    );
    expect(harness.sync.stored, undoMultiRed.events.map((event) => event.id));
  });

  test('a damaged match file is recovered and an unknown version is left untouched', () async {
    final harness = await _Harness.create();
    final started = await harness.repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(slot: 1, displayName: 'Guest', isGuest: true),
      ],
    );
    final scored = (await harness.repository.commit(
      started,
      const PotBall(SnookerBall.red),
    )).match!;
    final file = File('${harness.directory.path}/matches/${started.id}.json');
    await harness.repository.commit(scored, const PotBall(SnookerBall.yellow));
    await file.writeAsString('not json', flush: true);

    final recovered = await harness.store.load(started.id);
    expect(recovered!.match.state.frame.scores, [3, 0]);
    expect(recovered.match.events, hasLength(2));
    expect(recovered.match.events.last.action, isA<PotBall>());

    final unknown = File('${harness.directory.path}/matches/future.json');
    await unknown.parent.create(recursive: true);
    await unknown.writeAsString(
      '{"schemaVersion": 99, "match": {}}',
      flush: true,
    );
    await expectLater(
      harness.store.load('future'),
      throwsA(isA<LocalMatchRecoveryException>()),
    );
    expect(await unknown.readAsString(), contains('"schemaVersion": 99'));
  });

  test('the existing scoring event constraints stay unique by id and match position', () async {
    expect(isExistingEventConflict('23505'), isTrue);
    expect(isExistingEventConflict('42501'), isFalse);
    final migration = File(
      '../supabase/migrations/20261202180000_standard_snooker.sql',
    );
    final sql = await migration.readAsString();
    expect(sql, contains('id uuid primary key'));
    expect(
      sql,
      contains(
        'constraint scoring_events_order unique (match_id, event_index)',
      ),
    );
    expect(
      sql,
      contains('create policy events_insert on public.scoring_events'),
    );
    expect(sql, isNot(contains('create policy events_update')));
    expect(sql, isNot(contains('grant update on public.scoring_events')));

    final repository = File(
      'lib/features/snooker/data/supabase_match_repository.dart',
    ).readAsStringSync();
    final insert = repository.substring(
      repository.indexOf('Future<void> _insertEvent'),
      repository.indexOf('Future<void> _syncProjection'),
    );
    expect(insert, contains("from('scoring_events').insert"));
    expect(
      insert.replaceAll(RegExp(r'\s+'), ''),
      contains(".select('id').eq('id',event.id)"),
    );
    expect(insert, isNot(contains('.update(')));
    expect(insert, isNot(contains('.delete(')));
  });
}

class _Harness {
  _Harness(this.directory, this.store, this.sync, this.repository);

  final Directory directory;
  final LocalMatchStore store;
  final _RecordingSync sync;
  final LocalFirstMatchRepository repository;

  static Future<_Harness> create() async {
    final directory = await Directory.systemTemp.createTemp('potiq-local-');
    final store = LocalMatchStore(root: directory);
    final sync = _RecordingSync(MemoryMatchRepository(), directory);
    return _Harness(
      directory,
      store,
      sync,
      LocalFirstMatchRepository(remote: sync, store: store),
    );
  }
}

class _RecordingSync implements SyncingMatchRepository {
  _RecordingSync(this.inner, this.directory);

  final MemoryMatchRepository inner;
  final Directory directory;
  final attempts = <String>[];
  final stored = <String>[];
  var offline = false;
  var remoteDown = false;
  var sawDurableFileFirst = false;
  Completer<void>? uploadGate;

  @override
  Future<void> publishAccepted(SnookerMatch before, SnookerMatch after) async {
    final event = after.events.last;
    final file = File('${directory.path}/matches/${after.id}.json');
    final durable =
        file.existsSync() && file.readAsStringSync().contains(event.id);
    if (!durable) {
      throw StateError(
        'Upload started before the shot was saved on this phone.',
      );
    }
    sawDurableFileFirst = true;
    if (uploadGate != null) await uploadGate!.future;
    if (offline) {
      throw StateError('offline');
    }
    attempts.add(event.id);
    if (!stored.contains(event.id)) {
      stored.add(event.id);
    }
  }

  @override
  Future<void> ensureProfile(PlayerAccount account) =>
      inner.ensureProfile(account);

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) =>
      inner.searchPlayers(query);

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) {
    return inner.startMatch(
      createdBy: createdBy,
      bestOf: bestOf,
      players: players,
    );
  }

  @override
  Future<CommitResult> commit(
    SnookerMatch match,
    SnookerAction action, {
    int? shotDurationMs,
  }) {
    return inner.commit(match, action, shotDurationMs: shotDurationMs);
  }

  @override
  Future<CommitResult> undo(SnookerMatch match) => inner.undo(match);

  @override
  Future<List<SnookerMatch>> listMatches(String userId) {
    if (remoteDown) {
      throw StateError('offline');
    }
    return inner.listMatches(userId);
  }

  @override
  Future<SnookerMatch?> getMatch(String id) {
    if (remoteDown) {
      throw StateError('offline');
    }
    return inner.getMatch(id);
  }
}
