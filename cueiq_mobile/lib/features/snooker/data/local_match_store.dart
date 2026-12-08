import 'dart:convert';
import 'dart:io';

import 'match_records.dart';
import '../../match_archive/match_archive_snapshot_sync.dart';

/// A versioned, per-match event log stored on the phone.
///
/// The event UUID is the permanent identity. [localSequence] counts events
/// from the device that recorded them. [serverEventIndex] is only the slot
/// required by the current single-scorer table. It is not a global order
/// shared by future devices.
class LocalMatchStore {
  LocalMatchStore({required this.root, this.archiveSync});

  static const schemaVersion = 1;

  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  Future<String> deviceId() async {
    final file = File('${root.path}/device.json');
    final existing = await _readVersioned(file);
    final saved = existing?['deviceId'];
    if (saved is String && saved.isNotEmpty) {
      return saved;
    }
    final id = newEntityId();
    await _writeAtomic(
      file,
      jsonEncode({'schemaVersion': schemaVersion, 'deviceId': id}),
    );
    return id;
  }

  Future<void> save(LocalMatchSnapshot snapshot) async {
    final file = _matchFile(snapshot.match.id);
    final json = snapshot.toJson();
    await _writeAtomic(file, jsonEncode(json));
    scheduleMatchArchiveSync(
      sync: archiveSync,
      gameMode: 'snooker_standard',
      matchId: snapshot.match.id,
      payload: json,
    );
  }

  Future<LocalMatchSnapshot?> load(String matchId) async {
    final json = await _readVersioned(_matchFile(matchId));
    if (json == null) {
      return null;
    }
    return LocalMatchSnapshot.fromJson(json);
  }

  Future<List<LocalMatchSnapshot>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) {
      return const [];
    }
    final snapshots = <LocalMatchSnapshot>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) {
        continue;
      }
      final json = await _readVersioned(entity);
      if (json != null && json.containsKey('match')) {
        snapshots.add(LocalMatchSnapshot.fromJson(json));
      }
    }
    return snapshots;
  }

  Future<void> markUploaded(String matchId, String eventId) async {
    final snapshot = await load(matchId);
    if (snapshot == null || snapshot.uploadedEventIds.contains(eventId)) {
      return;
    }
    await save(
      snapshot.copyWith(
        uploadedEventIds: {...snapshot.uploadedEventIds, eventId},
      ),
    );
  }

  File _matchFile(String matchId) => File('${root.path}/matches/$matchId.json');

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
      _requireSupported(primary, target.path);
      return primary;
    }
    final previous = await _decode(File('${target.path}.prev'));
    if (previous != null) {
      _requireSupported(previous, '${target.path}.prev');
      return previous;
    }
    if (await target.exists()) {
      throw LocalMatchRecoveryException(
        'The saved match at ${target.path} could not be read.',
      );
    }
    return null;
  }

  void _requireSupported(Map<String, Object?> json, String path) {
    final version = json['schemaVersion'];
    if (version != schemaVersion) {
      throw LocalMatchRecoveryException(
        'Saved match version $version at $path is not supported. The file was left unchanged.',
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

class LocalMatchRecoveryException implements Exception {
  const LocalMatchRecoveryException(this.message);

  final String message;

  @override
  String toString() => message;
}

class LocalEventRecord {
  const LocalEventRecord({
    required this.event,
    required this.originDeviceId,
    required this.localSequence,
    required this.uploaded,
  });

  final StoredEvent event;
  final String originDeviceId;
  final int localSequence;
  final bool uploaded;

  Map<String, Object?> toJson() {
    return {
      'id': event.id,
      'originDeviceId': originDeviceId,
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
      'awardedToSlot': event.awardedToSlot,
      'shotDurationMs': event.shotDurationMs,
      'undoesEventId': event.undoesEventId,
      'action': actionToJson(event.action),
    };
  }

  static LocalEventRecord fromJson(Map<String, Object?> json) {
    final event = StoredEvent(
      id: json['id']! as String,
      matchId: '',
      frameId: json['frameId']! as String,
      frameNumber: _asInt(json['frameNumber']),
      eventIndex: _asInt(json['serverEventIndex']),
      type: json['type']! as String,
      action: actionFromJson(_asMap(json['action'])),
      createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
      playerSlot: json['playerSlot'] == null
          ? null
          : _asInt(json['playerSlot']),
      userId: json['userId'] as String?,
      guestPlayerId: json['guestPlayerId'] as String?,
      pointsAwarded: json['pointsAwarded'] == null
          ? 0
          : _asInt(json['pointsAwarded']),
      awardedToSlot: json['awardedToSlot'] == null
          ? null
          : _asInt(json['awardedToSlot']),
      shotDurationMs: json['shotDurationMs'] == null
          ? null
          : _asInt(json['shotDurationMs']),
      undoesEventId: json['undoesEventId'] as String?,
    );
    return LocalEventRecord(
      event: event,
      originDeviceId: json['originDeviceId']! as String,
      localSequence: _asInt(json['localSequence']),
      uploaded: json['uploaded'] == true,
    );
  }
}

class LocalMatchSnapshot {
  const LocalMatchSnapshot({
    required this.originDeviceId,
    required this.match,
    required this.records,
  });

  final String originDeviceId;
  final SnookerMatch match;
  final List<LocalEventRecord> records;

  Set<String> get uploadedEventIds => {
    for (final record in records)
      if (record.uploaded) record.event.id,
  };

  List<StoredEvent> get pendingEvents => [
    for (final record in records)
      if (!record.uploaded) record.event,
  ];

  LocalMatchSnapshot copyWith({Set<String>? uploadedEventIds}) {
    final uploaded = uploadedEventIds ?? this.uploadedEventIds;
    return LocalMatchSnapshot(
      originDeviceId: originDeviceId,
      match: match,
      records: [
        for (final record in records)
          LocalEventRecord(
            event: record.event,
            originDeviceId: record.originDeviceId,
            localSequence: record.localSequence,
            uploaded: uploaded.contains(record.event.id),
          ),
      ],
    );
  }

  Map<String, Object?> toJson() {
    return {
      'schemaVersion': LocalMatchStore.schemaVersion,
      'originDeviceId': originDeviceId,
      'match': {
        'id': match.id,
        'createdBy': match.createdBy,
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
              'avatarUrl': player.avatarUrl,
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

  static LocalMatchSnapshot fromJson(Map<String, Object?> json) {
    final header = _asMap(json['match']);
    final origin = json['originDeviceId']! as String;
    final records = [
      for (final raw in json['events'] as List? ?? const [])
        LocalEventRecord.fromJson(_asMap(raw)),
    ];
    final events = [
      for (final record in records)
        record.event._withMatch(header['id']! as String),
    ];
    final bestOf = _asInt(header['bestOf']);
    final state = MatchBook.replay(bestOf, events);
    final frameIds = <int, String>{
      for (final entry in _asMap(header['frameIds']).entries)
        int.parse(entry.key): entry.value as String,
    };
    return LocalMatchSnapshot(
      originDeviceId: origin,
      records: records,
      match: SnookerMatch(
        id: header['id']! as String,
        createdBy: header['createdBy']! as String,
        bestOf: bestOf,
        players: [
          for (final raw in header['players'] as List? ?? const [])
            MatchParticipant(
              slot: _asInt(_asMap(raw)['slot']),
              displayName: _asMap(raw)['displayName'] as String? ?? '',
              isGuest: _asMap(raw)['isGuest'] == true,
              userId: _asMap(raw)['userId'] as String?,
              guestId: _asMap(raw)['guestId'] as String?,
              avatarUrl: _asMap(raw)['avatarUrl'] as String?,
              avatarId: _asMap(raw)['avatarId'] as String? ?? 'cue_01',
            ),
        ],
        startedAt: DateTime.parse(header['startedAt']! as String).toUtc(),
        endedAt: header['endedAt'] == null
            ? null
            : DateTime.parse(header['endedAt']! as String).toUtc(),
        state: state,
        events: events,
        frameIds: frameIds,
      ),
    );
  }

  static Future<LocalMatchSnapshot> capture({
    required LocalMatchStore store,
    required SnookerMatch match,
    Set<String> uploadedEventIds = const {},
    Set<String> adoptedEventIds = const {},
  }) async {
    final device = await store.deviceId();
    final previous = await store.load(match.id);
    final previousRecords = {
      for (final record in previous?.records ?? const [])
        record.event.id: record,
    };
    var nextSequence = 0;
    for (final record in previous?.records ?? const <LocalEventRecord>[]) {
      if (record.originDeviceId == device &&
          record.localSequence > nextSequence) {
        nextSequence = record.localSequence;
      }
    }
    final records = <LocalEventRecord>[];
    for (final event in match.events) {
      final existing = previousRecords[event.id];
      if (existing != null) {
        records.add(
          LocalEventRecord(
            event: event,
            originDeviceId: existing.originDeviceId,
            localSequence: existing.localSequence,
            uploaded: uploadedEventIds.contains(event.id) || existing.uploaded,
          ),
        );
        continue;
      }
      if (adoptedEventIds.contains(event.id)) {
        records.add(
          LocalEventRecord(
            event: event,
            originDeviceId: 'server',
            localSequence: event.eventIndex,
            uploaded: true,
          ),
        );
        continue;
      }
      nextSequence += 1;
      records.add(
        LocalEventRecord(
          event: event,
          originDeviceId: device,
          localSequence: nextSequence,
          uploaded: uploadedEventIds.contains(event.id),
        ),
      );
    }
    return LocalMatchSnapshot(
      originDeviceId: previous?.originDeviceId ?? device,
      match: match,
      records: records,
    );
  }
}

extension on StoredEvent {
  StoredEvent _withMatch(String matchId) {
    return StoredEvent(
      id: id,
      matchId: matchId,
      frameId: frameId,
      frameNumber: frameNumber,
      eventIndex: eventIndex,
      type: type,
      action: action,
      createdAt: createdAt,
      playerSlot: playerSlot,
      userId: userId,
      guestPlayerId: guestPlayerId,
      pointsAwarded: pointsAwarded,
      awardedToSlot: awardedToSlot,
      shotDurationMs: shotDurationMs,
      undoesEventId: undoesEventId,
    );
  }
}

Map<String, Object?> _asMap(Object? value) {
  if (value is Map<String, Object?>) {
    return value;
  }
  if (value is Map) {
    return value.map((key, item) => MapEntry('$key', item));
  }
  return {};
}

int _asInt(Object? value) => value is int ? value : (value as num).toInt();
