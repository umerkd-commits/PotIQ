import 'dart:convert';
import 'dart:io';

import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../domain/doubles_state.dart';
import 'doubles_records.dart';
import '../../match_archive/match_archive_snapshot_sync.dart';

/// Versioned local log for one doubles match. The event UUID is the identity.
class DoublesStore {
  DoublesStore({required this.root, this.archiveSync});

  static const schemaVersion = 3;

  /// Version 1 stored A2 in slot 1 and B1 in slot 2. It is migrated, not reinterpreted.

  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  Future<void> save(DoublesSnapshot snapshot) async {
    final file = File('${root.path}/matches/${snapshot.match.id}.json');
    final json = snapshot.toJson();
    await _writeAtomic(file, jsonEncode(json));
    scheduleMatchArchiveSync(
      sync: archiveSync,
      gameMode: snapshot.match.mode.storageName,
      matchId: snapshot.match.id,
      payload: json,
    );
  }

  Future<DoublesSnapshot?> load(String matchId) {
    return _open(File('${root.path}/matches/$matchId.json'));
  }

  Future<void> markMatchUploaded(String matchId) async {
    final snapshot = await load(matchId);
    if (snapshot == null || snapshot.matchUploaded) {
      return;
    }
    await save(
      DoublesSnapshot(
        match: snapshot.match,
        records: snapshot.records,
        matchUploaded: true,
      ),
    );
  }

  Future<void> markUploaded(String matchId, String eventId) async {
    final snapshot = await load(matchId);
    if (snapshot == null) {
      return;
    }
    await save(
      DoublesSnapshot(
        match: snapshot.match,
        matchUploaded: snapshot.matchUploaded,
        records: [
          for (final record in snapshot.records)
            record.event.id == eventId
                ? DoublesEventRecord(
                    event: record.event,
                    localSequence: record.localSequence,
                    uploaded: true,
                  )
                : record,
        ],
      ),
    );
  }

  Future<List<DoublesSnapshot>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) {
      return const [];
    }
    final snapshots = <DoublesSnapshot>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) {
        continue;
      }
      final snapshot = await _open(entity);
      if (snapshot != null) {
        snapshots.add(snapshot);
      }
    }
    return snapshots;
  }

  Future<DoublesSnapshot?> _open(File file) async {
    final json = await _readVersioned(file);
    if (json == null || !json.containsKey('match')) {
      return null;
    }
    if (json['schemaVersion'] == 1) {
      final migrated = migrateLegacyDoublesDocument(json);
      await _writeAtomic(file, jsonEncode(migrated));
      return DoublesSnapshot.fromJson(migrated);
    }
    return DoublesSnapshot.fromJson(json);
  }

  Future<void> _writeAtomic(File target, String contents) async {
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}.tmp');
    final previous = File('${target.path}.prev');
    await temporary.writeAsString(contents, flush: true);
    if (await target.exists()) {
      await target.copy(previous.path);
    }
    try {
      await temporary.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) {
        await target.delete();
      }
      await temporary.rename(target.path);
    }
  }

  Future<Map<String, Object?>?> _readVersioned(File target) async {
    final primary = await _decode(target);
    if (primary != null) {
      _requireSupported(primary);
      return primary;
    }
    final previous = await _decode(File('${target.path}.prev'));
    if (previous != null) {
      _requireSupported(previous);
      return previous;
    }
    if (await target.exists()) {
      throw const DoublesRecoveryException(
        'A saved doubles match could not be read.',
      );
    }
    return null;
  }

  void _requireSupported(Map<String, Object?> json) {
    final version = json['schemaVersion'];
    if (version != 1 && version != 2 && version != schemaVersion) {
      throw DoublesRecoveryException(
        'Saved doubles version $version is not supported. The file was left unchanged.',
      );
    }
  }

  Future<Map<String, Object?>?> _decode(File file) async {
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) {
        return decoded.map((key, value) => MapEntry('$key', value));
      }
    } catch (_) {
      return null;
    }
    return null;
  }
}

class DoublesRecoveryException implements Exception {
  const DoublesRecoveryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DoublesSnapshot {
  const DoublesSnapshot({
    required this.match,
    required this.records,
    this.matchUploaded = false,
  });

  final DoublesMatchRecord match;
  final List<DoublesEventRecord> records;
  final bool matchUploaded;

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': DoublesStore.schemaVersion,
      'matchUploaded': matchUploaded,
      'match': {
        'id': match.id,
        'createdBy': match.createdBy,
        'mode': match.mode.storageName,
        'scoringMethod': match.scoringMethod.name,
        'bestOf': match.bestOf,
        'startedAt': match.startedAt.toIso8601String(),
        'endedAt': match.endedAt?.toIso8601String(),
        'players': [
          for (final player in match.players)
            {
              'slot': player.slot,
              'displayName': player.displayName,
              'isGuest': player.isGuest,
              'userId': player.userId,
              'guestId': player.guestId,
              'avatarId': player.avatarId,
            },
        ],
        'frameIds': {
          for (final entry in match.frameIds.entries)
            '${entry.key}': entry.value,
        },
      },
      'events': [for (final record in records) record.toJson()],
    };
  }

  static DoublesSnapshot fromJson(Map<String, Object?> json) {
    final header = _map(json['match']);
    final mode = switch (header['mode']) {
      'doubles_v1' => DoublesMode.v1,
      'doubles_v2' => DoublesMode.v2,
      _ => throw DoublesRecoveryException(
        'Saved doubles mode ${header['mode']} is not supported. The file was left unchanged.',
      ),
    };
    final records = [
      for (final raw in json['events'] as List? ?? const [])
        DoublesEventRecord.fromJson(_map(raw)),
    ];
    final events = [for (final record in records) record.event];
    final bestOf = _int(header['bestOf']);
    final frameIds = <int, String>{
      for (final entry in _map(header['frameIds']).entries)
        int.parse(entry.key): entry.value as String,
    };
    final withMatch = [
      for (final event in events)
        DoublesEvent(
          id: event.id,
          matchId: header['id']! as String,
          frameId: event.frameId,
          frameNumber: event.frameNumber,
          eventIndex: event.eventIndex,
          type: event.type,
          action: event.action,
          createdAt: event.createdAt,
          playerSlot: event.playerSlot,
          userId: event.userId,
          guestPlayerId: event.guestPlayerId,
          pointsAwarded: event.pointsAwarded,
          awardedToTeam: event.awardedToTeam,
          shotDurationMs: event.shotDurationMs,
          undoesEventId: event.undoesEventId,
        ),
    ];
    return DoublesSnapshot(
      records: records,
      matchUploaded: json['matchUploaded'] == true,
      match: DoublesMatchRecord(
        id: header['id']! as String,
        createdBy: header['createdBy']! as String,
        mode: mode,
        scoringMethod:
            header['scoringMethod'] == 'quick' ||
                events.any((event) => event.action is RecordQuickVisit)
            ? DoublesScoringMethod.quick
            : DoublesScoringMethod.detailed,
        bestOf: bestOf,
        players: [
          for (final raw in header['players'] as List? ?? const [])
            DoublesPlayer(
              slot: _int(_map(raw)['slot']),
              displayName: _map(raw)['displayName'] as String? ?? '',
              isGuest: _map(raw)['isGuest'] == true,
              userId: _map(raw)['userId'] as String?,
              guestId: _map(raw)['guestId'] as String?,
              avatarId: _map(raw)['avatarId'] as String? ?? 'cue_01',
            ),
        ],
        startedAt: DateTime.parse(header['startedAt']! as String).toUtc(),
        endedAt: header['endedAt'] == null
            ? null
            : DateTime.parse(header['endedAt']! as String).toUtc(),
        state: DoublesBook.replay(mode, bestOf, withMatch),
        events: withMatch,
        frameIds: frameIds,
      ),
    );
  }

  static DoublesSnapshot capture(
    DoublesMatchRecord match, {
    List<DoublesEventRecord> previous = const [],
    bool matchUploaded = false,
    Set<String> uploadedEventIds = const {},
    Set<String> adoptedEventIds = const {},
  }) {
    final existing = {for (final record in previous) record.event.id: record};
    var sequence = 0;
    for (final record in previous) {
      if (record.localSequence > sequence) {
        sequence = record.localSequence;
      }
    }
    final records = <DoublesEventRecord>[];
    for (final event in match.events) {
      final kept = existing[event.id];
      final uploaded =
          kept?.uploaded == true ||
          uploadedEventIds.contains(event.id) ||
          adoptedEventIds.contains(event.id);
      if (kept != null) {
        records.add(
          DoublesEventRecord(
            event: event,
            localSequence: kept.localSequence,
            uploaded: uploaded,
          ),
        );
        continue;
      }
      sequence += 1;
      records.add(
        DoublesEventRecord(
          event: event,
          localSequence: sequence,
          uploaded: uploaded,
        ),
      );
    }
    return DoublesSnapshot(
      match: match,
      records: records,
      matchUploaded: matchUploaded,
    );
  }
}

class DoublesEventRecord {
  const DoublesEventRecord({
    required this.event,
    required this.localSequence,
    this.uploaded = false,
  });

  final DoublesEvent event;
  final int localSequence;
  final bool uploaded;

  Map<String, Object?> toJson() {
    return {
      'id': event.id,
      'localSequence': localSequence,
      'serverEventIndex': event.eventIndex,
      'uploaded': uploaded,
      'frameId': event.frameId,
      'frameNumber': event.frameNumber,
      'type': event.type,
      'createdAt': event.createdAt.toIso8601String(),
      'playerSlot': event.playerSlot,
      'userId': event.userId,
      'guestPlayerId': event.guestPlayerId,
      'pointsAwarded': event.pointsAwarded,
      'awardedToTeam': event.awardedToTeam,
      'shotDurationMs': event.shotDurationMs,
      'undoesEventId': event.undoesEventId,
      'action': actionToJson(event.action),
    };
  }

  static DoublesEventRecord fromJson(Map<String, Object?> json) {
    return DoublesEventRecord(
      localSequence: _int(json['localSequence']),
      uploaded: json['uploaded'] == true,
      event: DoublesEvent(
        id: json['id']! as String,
        matchId: '',
        frameId: json['frameId']! as String,
        frameNumber: _int(json['frameNumber']),
        eventIndex: _int(json['serverEventIndex']),
        type: json['type']! as String,
        action: actionFromJson(_map(json['action'])),
        createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
        playerSlot: json['playerSlot'] == null
            ? null
            : _int(json['playerSlot']),
        userId: json['userId'] as String?,
        guestPlayerId: json['guestPlayerId'] as String?,
        pointsAwarded: json['pointsAwarded'] == null
            ? 0
            : _int(json['pointsAwarded']),
        awardedToTeam: json['awardedToTeam'] == null
            ? null
            : _int(json['awardedToTeam']),
        shotDurationMs: json['shotDurationMs'] == null
            ? null
            : _int(json['shotDurationMs']),
        undoesEventId: json['undoesEventId'] as String?,
      ),
    );
  }
}

Map<String, Object?> _map(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, item) => MapEntry('$key', item));
  }
  return {};
}

int _int(Object? value) => value is int ? value : (value as num).toInt();

/// Old local files used slot 1 for A2 and slot 2 for B1.
/// The canonical seats are slot 0 A1, slot 1 B1, slot 2 A2, slot 3 B2.
int canonicalSlotFromLegacy(int slot) {
  return switch (slot) {
    0 => 0,
    1 => 2,
    2 => 1,
    3 => 3,
    _ => throw DoublesRecoveryException(
      'Saved doubles slot $slot cannot be migrated. The file was left unchanged.',
    ),
  };
}

Map<String, Object?> migrateLegacyDoublesDocument(Map<String, Object?> json) {
  if (json['schemaVersion'] != 1) {
    throw const DoublesRecoveryException(
      'Only doubles file version 1 can be migrated.',
    );
  }
  final match = _map(json['match']);
  final players = <Map<String, Object?>>[];
  for (final raw in match['players'] as List? ?? const []) {
    final player = _map(raw);
    players.add({
      ...player,
      'slot': canonicalSlotFromLegacy(_int(player['slot'])),
    });
  }
  final events = <Map<String, Object?>>[];
  for (final raw in json['events'] as List? ?? const []) {
    final event = _map(raw);
    final action = _map(event['action']);
    final migratedAction = action['type'] == 'respotted_striker'
        ? {...action, 'slot': canonicalSlotFromLegacy(_int(action['slot']))}
        : action;
    events.add({
      ...event,
      'playerSlot': event['playerSlot'] == null
          ? null
          : canonicalSlotFromLegacy(_int(event['playerSlot'])),
      'action': migratedAction,
    });
  }
  return {
    'schemaVersion': DoublesStore.schemaVersion,
    'match': {...match, 'players': players},
    'events': events,
  };
}
