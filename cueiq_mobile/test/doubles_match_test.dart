import 'dart:convert';
import 'dart:io';

import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_remote.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_store.dart';
import 'package:cueiq_mobile/features/doubles/data/supabase_doubles_repository.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_stats.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'undo restores the score and a new store reopens the same history',
    () async {
      final directory = await Directory.systemTemp.createTemp('potiq-doubles-');
      final repository = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${directory.path}/v1')),
        v2: DoublesStore(root: Directory('${directory.path}/v2')),
      );
      final started = await repository.startMatch(
        createdBy: 'player-1',
        mode: DoublesMode.v1,
        bestOf: 11,
        players: const [
          DoublesPlayer(
            slot: 0,
            displayName: 'Alex',
            isGuest: false,
            userId: 'player-1',
          ),
          DoublesPlayer(slot: 1, displayName: 'A2', isGuest: true),
          DoublesPlayer(slot: 2, displayName: 'B1', isGuest: true),
          DoublesPlayer(slot: 3, displayName: 'B2', isGuest: true),
        ],
      );
      final scored = (await repository.commit(
        started,
        const PotBall(SnookerBall.red),
      )).match!;
      expect(scored.state.frame.scores, [1, 0]);
      final rejected = await repository.commit(
        scored,
        const PotBall(SnookerBall.red),
      );
      expect(rejected.match, isNull);
      expect((await repository.getMatch(started.id))!.events, hasLength(1));

      final undone = (await repository.undo(scored)).match!;
      expect(undone.state.frame.scores, [0, 0]);
      expect(undone.state.frame.reds, 15);
      expect(undone.events, hasLength(2));
      expect(undone.events.last.undoesEventId, scored.events.single.id);

      final reopened = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${directory.path}/v1')),
        v2: DoublesStore(root: Directory('${directory.path}/v2')),
      );
      final loaded = await reopened.getMatch(started.id);
      expect(loaded!.state.frame.reds, 15);
      expect(loaded.events.last.isUndo, isTrue);

      final v2 = await repository.startMatch(
        createdBy: 'player-1',
        mode: DoublesMode.v2,
        bestOf: 1,
        players: started.players,
      );
      await repository.commit(v2, const PotBall(SnookerBall.red));
      expect(
        await repository.listMatches('player-1', DoublesMode.v1),
        hasLength(1),
      );
      expect(
        (await repository.listMatches('player-1', DoublesMode.v2)).single.mode,
        DoublesMode.v2,
      );
      final stats = DoublesStatistics.fromMatches(
        await repository.listMatches('player-1', DoublesMode.v2),
        'player-1',
      );
      expect(stats.pots, 1);
      expect(stats.pointsScored, 1);
      final v1Stats = DoublesStatistics.fromMatches(
        await reopened.listMatches('player-1', DoublesMode.v1),
        'player-1',
      );
      expect(v1Stats.pots, 0);
    },
  );

  test(
    'a version 1 file keeps its old seats on disk and rewrites canonical seats',
    () async {
      final migrated = migrateLegacyDoublesDocument({
        'schemaVersion': 1,
        'match': {'players': []},
        'events': [
          {
            'playerSlot': 2,
            'action': {'type': 'respotted_striker', 'slot': 2},
          },
          {
            'playerSlot': null,
            'action': {'type': 'concede_frame', 'slot': 0},
          },
        ],
      });
      final events = migrated['events'] as List;
      expect((events[0] as Map)['playerSlot'], 1);
      expect(((events[0] as Map)['action'] as Map)['slot'], 1);
      expect(((events[1] as Map)['action'] as Map)['slot'], 0);

      final directory = await Directory.systemTemp.createTemp(
        'potiq-doubles-slots-',
      );
      final file = File('${directory.path}/matches/match-1.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        jsonEncode({
          'schemaVersion': 1,
          'match': {
            'id': 'match-1',
            'createdBy': 'player-1',
            'mode': 'doubles_v1',
            'bestOf': 1,
            'startedAt': '2026-12-03T00:00:00.000Z',
            'endedAt': null,
            'players': [
              {
                'slot': 0,
                'displayName': 'Alex',
                'isGuest': false,
                'userId': 'player-1',
                'guestId': null,
              },
              {
                'slot': 1,
                'displayName': 'Amy',
                'isGuest': true,
                'userId': null,
                'guestId': 'amy',
              },
              {
                'slot': 2,
                'displayName': 'Bob',
                'isGuest': true,
                'userId': null,
                'guestId': 'bob',
              },
              {
                'slot': 3,
                'displayName': 'Bea',
                'isGuest': true,
                'userId': null,
                'guestId': 'bea',
              },
            ],
            'frameIds': {'1': 'frame-1'},
          },
          'events': [
            {
              'id': 'event-1',
              'localSequence': 1,
              'serverEventIndex': 0,
              'frameId': 'frame-1',
              'frameNumber': 1,
              'type': 'pot',
              'createdAt': '2026-12-03T00:00:01.000Z',
              'playerSlot': 0,
              'userId': 'player-1',
              'guestPlayerId': null,
              'pointsAwarded': 1,
              'awardedToTeam': 0,
              'undoesEventId': null,
              'action': {
                'type': 'pot',
                'ball': 'red',
                'also_potted_ball_on': false,
              },
            },
          ],
        }),
      );

      final loaded = await DoublesStore(root: directory).load('match-1');
      expect(loaded!.match.player(0).displayName, 'Alex');
      expect(loaded.match.player(1).displayName, 'Bob');
      expect(loaded.match.player(2).displayName, 'Amy');
      expect(loaded.match.player(3).displayName, 'Bea');
      expect(loaded.match.state.frame.scores, [1, 0]);
      expect(loaded.match.state.contributions[0], 1);

      final rewritten = jsonDecode(await file.readAsString()) as Map;
      expect(rewritten['schemaVersion'], 2);
      final preserved =
          jsonDecode(await File('${file.path}.prev').readAsString()) as Map;
      expect(preserved['schemaVersion'], 1);
      expect(
        (preserved['match'] as Map)['players'],
        contains(containsPair('displayName', 'Amy')),
      );
      expect(
        ((preserved['match'] as Map)['players'] as List)[1],
        containsPair('slot', 1),
      );

      final again = await DoublesStore(root: directory).load('match-1');
      expect(again!.match.player(2).displayName, 'Amy');
    },
  );

  test('doubles lengths and team slots are the rows saved for Supabase', () {
    for (final length in const [1, 3, 5, 7, 9, 11, 13]) {
      final state = DoublesMatch.start(mode: DoublesMode.v2, bestOf: length);
      expect(state.framesNeeded, length ~/ 2 + 1);
    }
    expect(
      () => DoublesMatch.start(mode: DoublesMode.v1, bestOf: 15),
      throwsArgumentError,
    );

    final match = _sample(bestOf: 11);
    final row = doublesMatchRow(match);
    expect(row['game_mode'], 'snooker_doubles_v1');
    expect(row['best_of'], 11);
    final participants = doublesParticipantRows(match);
    expect(participants.map((player) => player['slot']), [0, 1, 2, 3]);
    expect(
      participants.any((player) => player.containsKey('team_slot')),
      isFalse,
    );
    expect(doublesOpeningFrameRow(match)['breaker_slot'], 0);
    expect(match.title(), 'Alex & Amy v Bea & Bob');
    final standard = File(
      'lib/features/snooker/data/supabase_match_repository.dart',
    ).readAsStringSync();
    expect(
      'eq(\'game_mode\', \'snooker_standard\')'.allMatches(standard),
      hasLength(2),
    );
  });

  test('break-off annotation records the opening doubles player without changing rotation', () async {
    final directory = await Directory.systemTemp.createTemp('potiq-break-off-');
    final repository = LocalDoublesRepository(
      v1: DoublesStore(root: Directory('${directory.path}/v1')),
      v2: DoublesStore(root: Directory('${directory.path}/v2')),
    );
    for (final mode in DoublesMode.values) {
      final started = await repository.startMatch(
        createdBy: 'player-1',
        mode: mode,
        bestOf: 3,
        players: _players(),
      );
      final opening = (await repository.commit(
        started,
        const SafetyShot(),
      )).match!;
      final marked = (await repository.commit(
        opening,
        MarkBreakOff(opening.events.single.id),
      )).match!;
      expect(marked.events.last.type, 'break_off');
      expect(marked.events.last.playerSlot, 0);
      expect(marked.state.frame.striker, 1);
      expect(
        DoublesBook.replay(mode, marked.bestOf, marked.events).frame.striker,
        1,
      );
    }
  });

  test(
    'a failed upload is retried once and a reopened match keeps both teams',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'potiq-doubles-sync-',
      );
      final remote = _MemoryDoublesRemote();
      final repository = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${directory.path}/v1')),
        v2: DoublesStore(root: Directory('${directory.path}/v2')),
        remote: remote,
      );
      final players = _players();
      for (final length in const [1, 3, 5, 7, 9, 11, 13]) {
        final started = await repository.startMatch(
          createdBy: 'player-1',
          mode: DoublesMode.v1,
          bestOf: length,
          players: players,
        );
        expect(remote.matches[started.id]!['best_of'], length);
      }

      remote.fail = true;
      final started = await repository.startMatch(
        createdBy: 'player-1',
        mode: DoublesMode.v1,
        bestOf: 9,
        players: players,
      );
      expect(remote.matches.containsKey(started.id), isFalse);
      final scored = await repository.commit(
        started,
        const PotBall(SnookerBall.red),
      );
      expect(scored.notice, LocalDoublesRepository.pendingNotice);
      expect(scored.match!.state.contributions, [1, 0, 0, 0]);
      expect(remote.events[started.id], isNull);

      remote.fail = false;
      final synced = await repository.getMatch(started.id);
      expect(synced!.state.frame.scores, [1, 0]);
      expect(remote.events[started.id], hasLength(1));
      expect(remote.events[started.id]!.single['player_slot'], 0);
      expect(remote.events[started.id]!.single['awarded_to_slot'], 0);
      expect(remote.participants[started.id]!.map((player) => player['slot']), [
        0,
        1,
        2,
        3,
      ]);

      await repository.getMatch(started.id);
      expect(remote.events[started.id], hasLength(1));

      final missed = (await repository.commit(
        synced,
        const MissedPot(),
      )).match!;
      final red = (await repository.commit(
        missed,
        const PotBall(SnookerBall.red),
      )).match!;
      expect(red.state.frame.scores, [1, 1]);
      expect(red.state.contributions, [1, 1, 0, 0]);
      expect(red.state.frame.reds, 13);
      expect(red.state.frame.awaitingColour, isTrue);
      expect(red.state.frame.striker, 1);

      final conceded = (await repository.commit(
        red,
        const ConcedeFrame(slot: 0),
      )).match!;
      expect(conceded.state.frameNumber, 2);
      expect(conceded.state.frame.breaker, 2);
      expect(conceded.state.framesWon, [0, 1]);
      final result = remote.results[started.id]!.single;
      expect(result['winner_slot'], 1);
      expect(result['score_slot_0'], 1);
      expect(result['score_slot_1'], 1);
      final nextFrame = remote.frames[started.id]!.singleWhere(
        (frame) => frame['frame_number'] == 2,
      );
      expect(nextFrame['breaker_slot'], 2);

      final reopened = LocalDoublesRepository(
        v1: DoublesStore(root: Directory('${directory.path}/empty')),
        v2: DoublesStore(root: Directory('${directory.path}/empty-v2')),
        remote: remote,
      );
      final loaded = await reopened.getMatch(started.id);
      expect(loaded!.state.frame.breaker, 2);
      expect(loaded.state.contributions, [1, 1, 0, 0]);
      expect(loaded.state.framesWon, [0, 1]);
      expect(loaded.player(0).displayName, 'Alex');
      expect(loaded.player(2).displayName, 'Amy');
      expect(loaded.events, hasLength(4));

      final undone = (await reopened.undo(loaded)).match!;
      expect(undone.state.frameNumber, 1);
      expect(undone.state.frame.scores, [1, 1]);
      expect(
        remote.frames[started.id]!.any((frame) => frame['frame_number'] == 2),
        isFalse,
      );

      final v2 = await repository.startMatch(
        createdBy: 'player-1',
        mode: DoublesMode.v2,
        bestOf: 13,
        players: players,
      );
      final potted = (await repository.commit(
        v2,
        const PotBall(SnookerBall.red),
      )).match!;
      expect(potted.state.frame.striker, 2);
      final v2Loaded = await reopened.getMatch(v2.id);
      expect(v2Loaded!.mode, DoublesMode.v2);
      expect(v2Loaded.state.frame.striker, 2);
      expect(v2Loaded.state.contributions[0], 1);
      expect(remote.matches[v2.id]!['game_mode'], 'snooker_doubles_v2');
      expect(remote.matches[v2.id]!['best_of'], 13);
    },
  );
}

List<DoublesPlayer> _players() {
  return const [
    DoublesPlayer(
      slot: 0,
      displayName: 'Alex',
      isGuest: false,
      userId: 'player-1',
    ),
    DoublesPlayer(
      slot: 1,
      displayName: 'Bea',
      isGuest: true,
      guestId: 'guest-bea',
    ),
    DoublesPlayer(
      slot: 2,
      displayName: 'Amy',
      isGuest: true,
      guestId: 'guest-amy',
    ),
    DoublesPlayer(
      slot: 3,
      displayName: 'Bob',
      isGuest: true,
      guestId: 'guest-bob',
    ),
  ];
}

DoublesMatchRecord _sample({required int bestOf}) {
  return DoublesBook.start(
    id: 'match-sample',
    createdBy: 'player-1',
    mode: DoublesMode.v1,
    bestOf: bestOf,
    players: _players(),
    frameId: 'frame-1',
    startedAt: DateTime.utc(2026, 12, 3),
  );
}

class _MemoryDoublesRemote implements DoublesRemote {
  var fail = false;
  final matches = <String, Map<String, dynamic>>{};
  final participants = <String, List<Map<String, dynamic>>>{};
  final frames = <String, List<Map<String, dynamic>>>{};
  final results = <String, List<Map<String, dynamic>>>{};
  final events = <String, List<Map<String, dynamic>>>{};

  @override
  Future<void> publishMatch(DoublesMatchRecord match) async {
    if (fail) {
      throw Exception('offline');
    }
    matches[match.id] = Map<String, dynamic>.from(doublesMatchRow(match));
    participants[match.id] = [
      for (final row in doublesParticipantRows(match))
        Map<String, dynamic>.from(row),
    ];
    final storedFrames = frames.putIfAbsent(match.id, () => []);
    final opening = Map<String, dynamic>.from(doublesOpeningFrameRow(match));
    if (!storedFrames.any((frame) => frame['frame_number'] == 1)) {
      storedFrames.add(opening);
    }
  }

  @override
  Future<void> publishAccepted(
    DoublesMatchRecord before,
    DoublesMatchRecord after,
  ) async {
    if (fail) {
      throw Exception('offline');
    }
    final row = Map<String, dynamic>.from(doublesEventRow(after.events.last));
    final stored = events.putIfAbsent(after.id, () => []);
    if (stored.any((event) => event['id'] == row['id'])) {
      return;
    }
    stored.add(row);
    for (final change in doublesProjectionChanges(before, after)) {
      switch (change) {
        case DoublesInsert(:final table, :final values):
          _rows(table, after.id).add(Map<String, dynamic>.from(values));
        case DoublesUpdate(:final table, :final id, :final values):
          if (table == 'matches') {
            matches[id] = {...matches[id]!, ...values};
            continue;
          }
          final rows = _rows(table, after.id);
          final index = rows.indexWhere((item) => item['id'] == id);
          if (index >= 0) {
            rows[index] = {...rows[index], ...values};
          }
        case DoublesUpsert(:final values):
          final rows = results.putIfAbsent(after.id, () => []);
          final mapped = Map<String, dynamic>.from(values);
          final index = rows.indexWhere(
            (item) => item['frame_id'] == mapped['frame_id'],
          );
          if (index >= 0) {
            rows[index] = mapped;
          } else {
            rows.add(mapped);
          }
        case DoublesDeleteAbove(:final table, :final frameNumber):
          _rows(
            table,
            after.id,
          ).removeWhere((item) => (item['frame_number'] as int) > frameNumber);
      }
    }
  }

  @override
  Future<DoublesMatchRecord?> getMatch(String id) async {
    final row = matches[id];
    if (row == null) {
      return null;
    }
    return doublesMatchFromRows(
      row: row,
      participants: participants[id] ?? const [],
      events: events[id] ?? const [],
      frames: frames[id] ?? const [],
    );
  }

  @override
  Future<List<DoublesMatchRecord>> listMatches(
    String userId,
    DoublesMode mode,
  ) async {
    final matchesForMode = <DoublesMatchRecord>[];
    for (final id in matches.keys) {
      final match = await getMatch(id);
      if (match != null &&
          match.mode == mode &&
          (match.createdBy == userId ||
              match.players.any((player) => player.userId == userId))) {
        matchesForMode.add(match);
      }
    }
    return matchesForMode;
  }

  List<Map<String, dynamic>> _rows(String table, String matchId) {
    final store = table == 'frames' ? frames : results;
    return store.putIfAbsent(matchId, () => []);
  }
}
