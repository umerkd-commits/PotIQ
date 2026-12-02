import 'dart:convert';
import 'dart:io';

import '../../snooker/data/match_records.dart';
import '../domain/doubles_state.dart';
import 'doubles_records.dart';

/// Versioned local log for one doubles match. The event UUID is the identity.
class DoublesStore {
  DoublesStore({required this.root});

  static const schemaVersion = 1;

  final Directory root;

  Future<void> save(DoublesSnapshot snapshot) async {
    final file = File('${root.path}/matches/${snapshot.match.id}.json');
    await _writeAtomic(file, jsonEncode(snapshot.toJson()));
  }

  Future<DoublesSnapshot?> load(String matchId) async {
    final json = await _readVersioned(File('${root.path}/matches/$matchId.json'));
    if (json == null) {
      return null;
    }
    return DoublesSnapshot.fromJson(json);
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
      final json = await _readVersioned(entity);
      if (json != null && json.containsKey('match')) {
        snapshots.add(DoublesSnapshot.fromJson(json));
      }
    }
    return snapshots;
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
      throw const DoublesRecoveryException('A saved doubles match could not be read.');
    }
    return null;
  }

  void _requireSupported(Map<String, Object?> json) {
    if (json['schemaVersion'] != schemaVersion) {
      throw DoublesRecoveryException(
        'Saved doubles version ${json['schemaVersion']} is not supported. The file was left unchanged.',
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
  const DoublesSnapshot({required this.match, required this.records});

  final DoublesMatchRecord match;
  final List<DoublesEventRecord> records;

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': DoublesStore.schemaVersion,
      'match': {
        'id': match.id,
        'createdBy': match.createdBy,
        'mode': match.mode.storageName,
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
            },
        ],
        'frameIds': {for (final entry in match.frameIds.entries) '${entry.key}': entry.value},
      },
      'events': [for (final record in records) record.toJson()],
    };
  }

  static DoublesSnapshot fromJson(Map<String, Object?> json) {
    final header = _map(json['match']);
    final mode = switch (header['mode']) {
      'doubles_v1' => DoublesMode.v1,
      'doubles_v2' => DoublesMode.v2,
      _ => throw DoublesRecoveryException('Saved doubles mode ${header['mode']} is not supported. The file was left unchanged.'),
    };
    final records = [for (final raw in json['events'] as List? ?? const []) DoublesEventRecord.fromJson(_map(raw))];
    final events = [for (final record in records) record.event];
    final bestOf = _int(header['bestOf']);
    final frameIds = <int, String>{
      for (final entry in _map(header['frameIds']).entries) int.parse(entry.key): entry.value as String,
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
          undoesEventId: event.undoesEventId,
        ),
    ];
    return DoublesSnapshot(
      records: records,
      match: DoublesMatchRecord(
        id: header['id']! as String,
        createdBy: header['createdBy']! as String,
        mode: mode,
        bestOf: bestOf,
        players: [
          for (final raw in header['players'] as List? ?? const [])
            DoublesPlayer(
              slot: _int(_map(raw)['slot']),
              displayName: _map(raw)['displayName'] as String? ?? '',
              isGuest: _map(raw)['isGuest'] == true,
              userId: _map(raw)['userId'] as String?,
              guestId: _map(raw)['guestId'] as String?,
            ),
        ],
        startedAt: DateTime.parse(header['startedAt']! as String).toUtc(),
        endedAt: header['endedAt'] == null ? null : DateTime.parse(header['endedAt']! as String).toUtc(),
        state: DoublesBook.replay(mode, bestOf, withMatch),
        events: withMatch,
        frameIds: frameIds,
      ),
    );
  }

  static DoublesSnapshot capture(DoublesMatchRecord match, {List<DoublesEventRecord> previous = const []}) {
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
      if (kept != null) {
        records.add(DoublesEventRecord(event: event, localSequence: kept.localSequence));
        continue;
      }
      sequence += 1;
      records.add(DoublesEventRecord(event: event, localSequence: sequence));
    }
    return DoublesSnapshot(match: match, records: records);
  }
}

class DoublesEventRecord {
  const DoublesEventRecord({required this.event, required this.localSequence});

  final DoublesEvent event;
  final int localSequence;

  Map<String, Object?> toJson() {
    return {
      'id': event.id,
      'localSequence': localSequence,
      'serverEventIndex': event.eventIndex,
      'frameId': event.frameId,
      'frameNumber': event.frameNumber,
      'type': event.type,
      'createdAt': event.createdAt.toIso8601String(),
      'playerSlot': event.playerSlot,
      'userId': event.userId,
      'guestPlayerId': event.guestPlayerId,
      'pointsAwarded': event.pointsAwarded,
      'awardedToTeam': event.awardedToTeam,
      'undoesEventId': event.undoesEventId,
      'action': actionToJson(event.action),
    };
  }

  static DoublesEventRecord fromJson(Map<String, Object?> json) {
    return DoublesEventRecord(
      localSequence: _int(json['localSequence']),
      event: DoublesEvent(
        id: json['id']! as String,
        matchId: '',
        frameId: json['frameId']! as String,
        frameNumber: _int(json['frameNumber']),
        eventIndex: _int(json['serverEventIndex']),
        type: json['type']! as String,
        action: actionFromJson(_map(json['action'])),
        createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
        playerSlot: json['playerSlot'] == null ? null : _int(json['playerSlot']),
        userId: json['userId'] as String?,
        guestPlayerId: json['guestPlayerId'] as String?,
        pointsAwarded: json['pointsAwarded'] == null ? 0 : _int(json['pointsAwarded']),
        awardedToTeam: json['awardedToTeam'] == null ? null : _int(json['awardedToTeam']),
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
