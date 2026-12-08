import 'dart:convert';
import 'dart:io';

import '../../snooker/data/local_match_store.dart';
import '../../match_archive/match_archive_snapshot_sync.dart';
import '../domain/shootout_game.dart';

/// Offline-only Shootout store. The snooker event snapshot is embedded with
/// clock metadata so recovery cannot observe mismatched files.
abstract interface class ShootoutRepository {
  Future<void> save(ShootoutGame game);
  Future<ShootoutGame?> load(String id);
  Future<List<ShootoutGame>> loadAll();
}

class ShootoutStore implements ShootoutRepository {
  ShootoutStore({required this.root, this.archiveSync});
  static const schemaVersion = 1;
  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  @override
  Future<void> save(ShootoutGame game) async {
    final json = await archivePayload(game);
    final target = File('${root.path}/matches/${game.match.id}.json');
    await _writeJson(target, json, preserveCompletedBackup: game.isComplete);
    scheduleMatchArchiveSync(
      sync: archiveSync,
      gameMode: 'shootout',
      matchId: game.match.id,
      payload: json,
    );
  }

  Future<Map<String, Object?>> archivePayload(ShootoutGame game) async {
    final snapshot = await LocalMatchSnapshot.capture(
      store: LocalMatchStore(root: Directory('${root.path}/events')),
      match: game.match,
    );
    return {
      'schemaVersion': schemaVersion,
      'metadata': game.metadataJson(),
      'snapshot': snapshot.toJson(),
    };
  }

  /// Restores the exact event envelope received from the account archive.
  /// Event identities, origin device and local event ordering are preserved.
  Future<void> restoreArchive(Map<String, Object?> json) async {
    final version = json['schemaVersion'];
    final snapshotRaw = json['snapshot'];
    final metadataRaw = json['metadata'];
    if (version != schemaVersion ||
        snapshotRaw is! Map ||
        metadataRaw is! Map) {
      throw const ShootoutRecoveryException(
        'The synchronized Shootout record is unsupported.',
      );
    }
    final snapshot = LocalMatchSnapshot.fromJson(_map(snapshotRaw));
    final game = ShootoutGame.fromMetadata(snapshot.match, _map(metadataRaw));
    if (game.match.id.isEmpty || !await _isValidArchive(game)) {
      throw const ShootoutRecoveryException(
        'The synchronized Shootout history is invalid.',
      );
    }
    final target = File('${root.path}/matches/${game.match.id}.json');
    await _writeJson(target, json, preserveCompletedBackup: game.isComplete);
  }

  Future<bool> _isValidArchive(ShootoutGame game) async {
    final eventIds = game.match.events.map((event) => event.id).toSet();
    final auditIds = game.auditEvents.map((event) => event.id).toSet();
    const auditTypes = {
      'timeout',
      'frame_completed',
      'match_completed',
      'overall_expired',
      'manual_end',
    };
    return eventIds.length == game.match.events.length &&
        auditIds.length == game.auditEvents.length &&
        game.auditEvents.every(
          (event) =>
              auditTypes.contains(event.type) &&
              (event.sourceEventId == null ||
                  eventIds.contains(event.sourceEventId)),
        ) &&
        game.timeoutEventIds.every(eventIds.contains) &&
        (game.durationMinutes == null || game.durationMinutes! > 0) &&
        (!game.isComplete ||
            (game.completedAt != null &&
                game.shotStartedAt == null &&
                game.transitionUntil == null)) &&
        (game.isComplete || game.completedAt == null) &&
        !(game.transitionUntil != null && game.shotStartedAt != null);
  }

  Future<void> _writeJson(
    File target,
    Map<String, Object?> json, {
    required bool preserveCompletedBackup,
  }) async {
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.tmp');
    if (await target.exists()) await target.copy('${target.path}.prev');
    await temp.writeAsString(jsonEncode(json), flush: true);
    try {
      await temp.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) await target.delete();
      await temp.rename(target.path);
    }
    if (preserveCompletedBackup) {
      // A completed match must not fall back to an older live backup.
      await target.copy('${target.path}.prev');
    }
  }

  @override
  Future<ShootoutGame?> load(String id) async {
    final file = File('${root.path}/matches/$id.json');
    final json = await _read(file) ?? await _read(File('${file.path}.prev'));
    if (json == null) {
      if (await file.exists()) {
        throw const ShootoutRecoveryException(
          'This Shootout save could not be recovered.',
        );
      }
      return null;
    }
    if (json['schemaVersion'] != schemaVersion) {
      throw const ShootoutRecoveryException(
        'This Shootout save version is unsupported; the file was left unchanged.',
      );
    }
    try {
      final snapshotJson = _map(json['snapshot']);
      final snapshot = LocalMatchSnapshot.fromJson(snapshotJson);
      final metadata = _map(json['metadata']);
      final game = ShootoutGame.fromMetadata(snapshot.match, metadata);
      final eventIds = game.match.events.map((event) => event.id).toSet();
      final timeoutAuditIds = game.auditEvents
          .where((event) => event.type == 'timeout')
          .map((event) => event.id)
          .toSet();
      final auditIds = game.auditEvents.map((event) => event.id).toSet();
      const auditTypes = {
        'timeout',
        'frame_completed',
        'match_completed',
        'overall_expired',
        'manual_end',
      };
      if (game.match.id != id ||
          eventIds.length != game.match.events.length ||
          auditIds.length != game.auditEvents.length ||
          game.auditEvents.any(
            (event) =>
                !auditTypes.contains(event.type) ||
                (event.sourceEventId != null &&
                    !eventIds.contains(event.sourceEventId)),
          ) ||
          timeoutAuditIds.length != game.timeoutEventIds.length ||
          !timeoutAuditIds.containsAll(game.timeoutEventIds) ||
          game.durationMinutes != null && game.durationMinutes! <= 0 ||
          game.isComplete &&
              (game.completedAt == null ||
                  game.shotStartedAt != null ||
                  game.transitionUntil != null) ||
          !game.isComplete && game.completedAt != null ||
          game.transitionUntil != null && game.shotStartedAt != null ||
          !game.timeoutEventIds.every(
            (eventId) => eventIds.contains(eventId),
          )) {
        throw const FormatException('Invalid Shootout event references.');
      }
      return game;
    } catch (_) {
      throw const ShootoutRecoveryException(
        'This Shootout save has invalid event or clock data; the file was left unchanged.',
      );
    }
  }

  @override
  Future<List<ShootoutGame>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) return const [];
    final result = <ShootoutGame>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final game = await load(
        entity.uri.pathSegments.last.replaceAll('.json', ''),
      );
      if (game != null) result.add(game);
    }
    result.sort((a, b) => b.match.startedAt.compareTo(a.match.startedAt));
    return result;
  }

  Future<Map<String, Object?>?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      final value = jsonDecode(await file.readAsString());
      return value is Map
          ? value.map((key, value) => MapEntry('$key', value))
          : null;
    } catch (_) {
      return null;
    }
  }
}

Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, value) => MapEntry('$key', value));

class ShootoutRecoveryException implements Exception {
  const ShootoutRecoveryException(this.message);
  final String message;
  @override
  String toString() => message;
}
