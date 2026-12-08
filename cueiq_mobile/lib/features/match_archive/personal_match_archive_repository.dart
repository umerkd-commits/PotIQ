import 'dart:async';
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart';

const personalArchiveDoublesV1Mode = 'snooker_doubles_v1';
const personalArchiveDoublesV2Mode = 'snooker_doubles_v2';

const personalMatchArchiveModes = {
  'snooker_standard',
  personalArchiveDoublesV1Mode,
  personalArchiveDoublesV2Mode,
  'points',
  'century',
  'team_century',
  'shootout',
};

enum PersonalArchiveSyncStatus {
  stored,
  unchanged,
  remoteAhead,
  conflict,
  retryable,
}

class PersonalMatchArchive {
  const PersonalMatchArchive({
    required this.matchId,
    required this.gameMode,
    required this.revision,
    required this.payload,
    required this.updatedAt,
  });

  final String matchId;
  final String gameMode;
  final int revision;
  final Map<String, Object?> payload;
  final DateTime updatedAt;

  factory PersonalMatchArchive.fromJson(Map<String, dynamic> json) {
    final matchId = json['match_id'];
    final gameMode = json['game_mode'];
    final revision = json['revision'];
    final payload = json['payload'];
    final updatedAt = json['updated_at'];
    if (matchId is! String ||
        gameMode is! String ||
        !personalMatchArchiveModes.contains(gameMode) ||
        revision is! num ||
        payload is! Map ||
        updatedAt is! String) {
      throw const FormatException('Invalid personal match archive.');
    }
    final parsedAt = DateTime.tryParse(updatedAt);
    if (parsedAt == null) {
      throw const FormatException('Invalid personal match archive time.');
    }
    return PersonalMatchArchive(
      matchId: matchId,
      gameMode: gameMode,
      revision: revision.toInt(),
      payload: _stringMap(payload),
      updatedAt: parsedAt.toLocal(),
    );
  }
}

class PersonalArchiveSyncResult {
  const PersonalArchiveSyncResult(this.status, {this.archive});

  final PersonalArchiveSyncStatus status;
  final PersonalMatchArchive? archive;
}

abstract interface class PersonalMatchArchiveRepository {
  Future<List<PersonalMatchArchive>> listOwnArchives();

  Future<PersonalArchiveSyncResult> syncSnapshot({
    required String gameMode,
    required String matchId,
    required Map<String, Object?> payload,
  });
}

/// Private account archive transport. These rows are intentionally separate
/// from canonical live-match events and are never inputs to Elo or community
/// result queries.
class SupabasePersonalMatchArchiveRepository
    implements PersonalMatchArchiveRepository {
  SupabasePersonalMatchArchiveRepository(this._client);

  final SupabaseClient _client;
  final Map<String, Future<void>> _syncTails = {};

  @override
  Future<List<PersonalMatchArchive>> listOwnArchives() async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) return const [];
    const pageSize = 500;
    final archives = <PersonalMatchArchive>[];
    for (var offset = 0; ; offset += pageSize) {
      final rows = await _client
          .from('personal_match_archives')
          .select('match_id,game_mode,revision,payload,updated_at')
          .eq('owner_id', userId)
          // match_id is immutable and unique per owner, so updating an archive
          // while paging cannot move it across offset boundaries.
          .order('match_id')
          .range(offset, offset + pageSize - 1);
      archives.addAll(
        rows.map(
          (row) =>
              PersonalMatchArchive.fromJson(Map<String, dynamic>.from(row)),
        ),
      );
      if (rows.length < pageSize) return archives;
    }
  }

  @override
  Future<PersonalArchiveSyncResult> syncSnapshot({
    required String gameMode,
    required String matchId,
    required Map<String, Object?> payload,
  }) async {
    final key = '${_client.auth.currentUser?.id ?? 'signed-out'}:$matchId';
    final previous = _syncTails[key] ?? Future<void>.value();
    final completion = Completer<PersonalArchiveSyncResult>();
    final next = previous.catchError((Object _) {}).then((_) async {
      try {
        completion.complete(
          await _syncSnapshotOnce(
            gameMode: gameMode,
            matchId: matchId,
            payload: payload,
          ),
        );
      } catch (error, stack) {
        completion.completeError(error, stack);
      }
    });
    _syncTails[key] = next;
    return completion.future.whenComplete(() {
      if (identical(_syncTails[key], next)) _syncTails.remove(key);
    });
  }

  Future<PersonalArchiveSyncResult> _syncSnapshotOnce({
    required String gameMode,
    required String matchId,
    required Map<String, Object?> payload,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw const PersonalArchiveSyncException(
        'Sign in to synchronize history.',
      );
    }
    if (!personalMatchArchiveModes.contains(gameMode) ||
        matchId.isEmpty ||
        archiveMatchId(payload) != matchId ||
        !archiveBelongsToAccount(payload, userId)) {
      throw const PersonalArchiveSyncException(
        'This local match is not associated with the signed-in account.',
      );
    }

    final currentRow = await _client
        .from('personal_match_archives')
        .select('match_id,game_mode,revision,payload,updated_at')
        .eq('owner_id', userId)
        .eq('match_id', matchId)
        .maybeSingle();
    final current = currentRow == null
        ? null
        : PersonalMatchArchive.fromJson(Map<String, dynamic>.from(currentRow));
    if (current != null && current.gameMode != gameMode) {
      throw const PersonalArchiveSyncException(
        'The saved match mode conflicts with its synchronized record.',
      );
    }
    if (current != null && _samePayload(current.payload, payload)) {
      return PersonalArchiveSyncResult(
        PersonalArchiveSyncStatus.unchanged,
        archive: current,
      );
    }
    if (current != null) {
      final relation = compareArchiveEvents(current.payload, payload);
      final decision = archiveSyncStatusForRelation(relation);
      if (decision == PersonalArchiveSyncStatus.remoteAhead) {
        return PersonalArchiveSyncResult(decision!, archive: current);
      }
      if (decision == PersonalArchiveSyncStatus.conflict) {
        return PersonalArchiveSyncResult(decision!, archive: current);
      }
    }

    var expectedRevision = current?.revision;
    var latestArchive = current;
    for (var attempt = 0; attempt < 3; attempt++) {
      final response = await _client.rpc(
        'sync_personal_match_archive',
        params: {
          'p_match_id': matchId,
          'p_game_mode': gameMode,
          'p_payload': payload,
          'p_expected_revision': expectedRevision,
        },
      );
      if (response is! Map) {
        throw const PersonalArchiveSyncException(
          'The history synchronization service returned an invalid response.',
        );
      }
      final result = Map<String, dynamic>.from(response);
      final status = result['status'];
      final revision = result['revision'];
      final remotePayload = result['payload'];
      if (status == 'conflict') {
        final archive = revision is num && remotePayload is Map
            ? PersonalMatchArchive(
                matchId: matchId,
                gameMode: gameMode,
                revision: revision.toInt(),
                payload: _stringMap(remotePayload),
                updatedAt: DateTime.now(),
              )
            : current;
        latestArchive = archive ?? latestArchive;
        if (archive != null) {
          final relation = compareArchiveEvents(archive.payload, payload);
          final decision = archiveSyncStatusForRelation(relation);
          if (decision == PersonalArchiveSyncStatus.remoteAhead) {
            return PersonalArchiveSyncResult(decision!, archive: archive);
          }
          if (decision == null) {
            // Another device appended while this snapshot was in flight. The
            // event streams are still a single safe history, so retry against
            // the returned revision instead of showing a false conflict.
            expectedRevision = archive.revision;
            continue;
          }
        }
        if (archive != null && revision is num) {
          expectedRevision = revision.toInt();
        }
        return PersonalArchiveSyncResult(
          PersonalArchiveSyncStatus.conflict,
          archive: archive,
        );
      }
      if ((status != 'stored' && status != 'unchanged') || revision is! num) {
        throw const PersonalArchiveSyncException(
          'The history synchronization service rejected the record.',
        );
      }
      final savedPayload = remotePayload is Map
          ? _stringMap(remotePayload)
          : payload;
      return PersonalArchiveSyncResult(
        status == 'stored'
            ? PersonalArchiveSyncStatus.stored
            : PersonalArchiveSyncStatus.unchanged,
        archive: PersonalMatchArchive(
          matchId: matchId,
          gameMode: gameMode,
          revision: revision.toInt(),
          payload: savedPayload,
          updatedAt: DateTime.now(),
        ),
      );
    }
    // Three consecutive compare-and-swap failures do not prove that the
    // event streams diverged. Another device may simply have appended again
    // between each retry. Reclassify the freshest server payload so only a
    // real divergent edit is surfaced as a conflict.
    if (latestArchive != null) {
      final finalRelation = compareArchiveEvents(
        latestArchive.payload,
        payload,
      );
      final finalDecision = archiveSyncStatusAfterRetryExhaustion(
        finalRelation,
      );
      if (finalDecision == PersonalArchiveSyncStatus.remoteAhead) {
        return PersonalArchiveSyncResult(
          PersonalArchiveSyncStatus.remoteAhead,
          archive: latestArchive,
        );
      }
      if (finalDecision == PersonalArchiveSyncStatus.conflict) {
        return PersonalArchiveSyncResult(
          PersonalArchiveSyncStatus.conflict,
          archive: latestArchive,
        );
      }
      return PersonalArchiveSyncResult(finalDecision, archive: latestArchive);
    }
    return PersonalArchiveSyncResult(
      PersonalArchiveSyncStatus.retryable,
      archive: latestArchive,
    );
  }
}

enum ArchiveEventRelation {
  sameEvents,
  localIsPrefix,
  remoteIsPrefix,
  diverged,
}

/// Maps the relation between [remote] and [local] event streams to the action
/// safe for account archive synchronization. A null result means that the
/// local append can be submitted with compare-and-swap.
PersonalArchiveSyncStatus? archiveSyncStatusForRelation(
  ArchiveEventRelation relation,
) => switch (relation) {
  ArchiveEventRelation.localIsPrefix => PersonalArchiveSyncStatus.remoteAhead,
  ArchiveEventRelation.diverged => PersonalArchiveSyncStatus.conflict,
  ArchiveEventRelation.remoteIsPrefix ||
  ArchiveEventRelation.sameEvents => null,
};

PersonalArchiveSyncStatus archiveSyncStatusAfterRetryExhaustion(
  ArchiveEventRelation relation,
) => switch (relation) {
  ArchiveEventRelation.localIsPrefix => PersonalArchiveSyncStatus.remoteAhead,
  ArchiveEventRelation.diverged => PersonalArchiveSyncStatus.conflict,
  ArchiveEventRelation.remoteIsPrefix ||
  ArchiveEventRelation.sameEvents => PersonalArchiveSyncStatus.retryable,
};

ArchiveEventRelation compareArchiveEvents(
  Map<String, Object?> remote,
  Map<String, Object?> local,
) {
  final remoteEvents = _archiveEventsById(remote);
  final localEvents = _archiveEventsById(local);
  final remoteIds = _orderedEventIds(remote);
  final localIds = _orderedEventIds(local);
  if (remoteEvents.length != remoteIds.length ||
      localEvents.length != localIds.length) {
    return ArchiveEventRelation.diverged;
  }
  final sharedCount = remoteIds.length < localIds.length
      ? remoteIds.length
      : localIds.length;
  for (var index = 0; index < sharedCount; index++) {
    final id = remoteIds[index];
    final remoteEvent = remoteEvents[id];
    final localEvent = localEvents[id];
    if (remoteEvent == null ||
        localEvent == null ||
        !_samePayload(remoteEvent, localEvent)) {
      return ArchiveEventRelation.diverged;
    }
  }
  if (remoteIds.length == localIds.length &&
      _isPrefix(remoteIds, localIds) &&
      remoteIds.isNotEmpty) {
    return ArchiveEventRelation.sameEvents;
  }
  if (remoteIds.length < localIds.length && _isPrefix(remoteIds, localIds)) {
    return ArchiveEventRelation.remoteIsPrefix;
  }
  if (localIds.length < remoteIds.length && _isPrefix(localIds, remoteIds)) {
    return ArchiveEventRelation.localIsPrefix;
  }
  return ArchiveEventRelation.diverged;
}

List<String> _orderedEventIds(Map<String, Object?> payload) =>
    archiveEventIds(payload);

Map<String, Map<String, Object?>> _archiveEventsById(
  Map<String, Object?> payload,
) {
  final events = <String, Map<String, Object?>>{};
  final nestedMatch = payload['match'];
  final snapshot = payload['snapshot'];
  final primary = payload['events'] is List
      ? payload['events']
      : nestedMatch is Map && _stringMap(nestedMatch)['events'] is List
      ? _stringMap(nestedMatch)['events']
      : snapshot is Map
      ? _stringMap(snapshot)['events']
      : null;
  _addArchiveEvents(events, primary);
  final metadata = payload['metadata'];
  _addArchiveEvents(
    events,
    metadata is Map ? _stringMap(metadata)['auditEvents'] : null,
  );
  return events;
}

void _addArchiveEvents(Map<String, Map<String, Object?>> target, Object? raw) {
  if (raw is! List) return;
  for (final item in raw) {
    if (item is! Map) continue;
    final wrapper = _stringMap(item);
    final event = wrapper['event'] is Map
        ? _stringMap(wrapper['event'] as Map)
        : {
            for (final entry in wrapper.entries)
              if (!const {
                'uploaded',
                'originDeviceId',
                'localSequence',
              }.contains(entry.key))
                entry.key: entry.value,
          };
    final id = event['id'];
    if (id is! String || id.isEmpty) continue;
    target[id] = event;
  }
}

List<String> archiveEventIds(Map<String, Object?> payload) {
  final nestedMatch = payload['match'];
  final snapshot = payload['snapshot'];
  final primaryEvents = payload['events'] is List
      ? _eventIds(payload['events'])
      : nestedMatch is Map && _stringMap(nestedMatch)['events'] is List
      ? _eventIds(_stringMap(nestedMatch)['events'])
      : snapshot is Map
      ? _eventIds(_stringMap(snapshot)['events'])
      : const <String>[];
  final metadata = payload['metadata'];
  final auditRows = metadata is Map
      ? _stringMap(metadata)['auditEvents']
      : null;
  final auditEvents = _eventIds(auditRows);
  if (auditEvents.isEmpty) return primaryEvents;

  // Shootout keeps scoring and clock audits in separate arrays. Compare them
  // in their recorded time order; concatenating the arrays falsely labels an
  // interleaved but otherwise append-only history as divergent.
  final timed = [
    ..._timedEventIds(
      payload['events'] is List
          ? payload['events']
          : nestedMatch is Map && _stringMap(nestedMatch)['events'] is List
          ? _stringMap(nestedMatch)['events']
          : snapshot is Map
          ? _stringMap(snapshot)['events']
          : const [],
    ),
    ..._timedEventIds(auditRows),
  ];
  if (timed.length == primaryEvents.length + auditEvents.length &&
      timed.every((entry) => entry.createdAt != null)) {
    timed.sort((left, right) {
      final byTime = left.createdAt!.compareTo(right.createdAt!);
      return byTime != 0 ? byTime : left.id.compareTo(right.id);
    });
    return timed.map((entry) => entry.id).toList();
  }
  return [...primaryEvents, ...auditEvents];
}

String? archiveMatchId(Map<String, Object?> payload) {
  final core = _archiveCore(payload);
  final id = core['id'];
  return id is String ? id : null;
}

bool archiveBelongsToAccount(Map<String, Object?> payload, String userId) {
  final core = _archiveCore(payload);
  if (core['createdBy'] == userId || core['created_by'] == userId) return true;
  final players = core['players'] ?? core['participants'];
  if (players is! List) return false;
  return players.any((raw) {
    if (raw is! Map) return false;
    final player = _stringMap(raw);
    return player['userId'] == userId ||
        player['user_id'] == userId ||
        player['id'] == userId;
  });
}

Map<String, Object?> _archiveCore(Map<String, Object?> payload) {
  Object? value = payload;
  for (var attempt = 0; attempt < 3; attempt++) {
    if (value is! Map) break;
    final map = _stringMap(value);
    if (map['id'] is String) return map;
    value = map['match'] ?? map['snapshot'];
    if (value is Map && _stringMap(value)['match'] is Map) {
      value = _stringMap(value)['match'];
    }
  }
  return const {};
}

List<String> _eventIds(Object? value) => value is List
    ? [
        for (final row in value)
          if (row is Map && _stringMap(row)['id'] is String)
            _stringMap(row)['id']! as String,
      ]
    : const [];

List<_TimedArchiveEvent> _timedEventIds(Object? value) => value is List
    ? [
        for (final row in value)
          if (row is Map && _stringMap(row)['id'] is String)
            _TimedArchiveEvent(
              _stringMap(row)['id']! as String,
              _stringMap(row)['createdAt'] is String
                  ? DateTime.tryParse(_stringMap(row)['createdAt']! as String)
                  : null,
            ),
      ]
    : const [];

class _TimedArchiveEvent {
  const _TimedArchiveEvent(this.id, this.createdAt);
  final String id;
  final DateTime? createdAt;
}

bool _samePayload(Map<String, Object?> left, Map<String, Object?> right) =>
    jsonEncode(_canonical(left)) == jsonEncode(_canonical(right));

Object? _canonical(Object? value) => switch (value) {
  Map map => {
    for (final key in map.keys.map((key) => '$key').toList()..sort())
      key: _canonical(map[key]),
  },
  List list => [for (final item in list) _canonical(item)],
  _ => value,
};

bool _isPrefix(List<String> prefix, List<String> value) {
  for (var index = 0; index < prefix.length; index++) {
    if (prefix[index] != value[index]) return false;
  }
  return true;
}

Map<String, Object?> _stringMap(Map value) =>
    value.map((key, item) => MapEntry('$key', item));

class PersonalArchiveSyncException implements Exception {
  const PersonalArchiveSyncException(this.message);
  final String message;
  @override
  String toString() => message;
}
