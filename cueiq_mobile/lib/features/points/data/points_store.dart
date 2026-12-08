import 'dart:convert';
import 'dart:io';

import '../../match_archive/match_archive_snapshot_sync.dart';
import '../domain/points_settlement.dart';
import '../domain/points_game.dart';
import 'points_match_repository.dart';

/// Atomic, recoverable local snapshot storage for Points Mode.
class PointsStore {
  PointsStore({required this.root});
  static const schemaVersion = 1;
  final Directory root;

  Future<void> save(String sessionId, PointsSettlementState state) async {
    final file = File('${root.path}/$sessionId.json');
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.tmp');
    if (await file.exists()) await file.copy('${file.path}.prev');
    await temp.writeAsString(
      jsonEncode({
        'schemaVersion': schemaVersion,
        'sessionId': sessionId,
        'state': state.toJson(),
      }),
      flush: true,
    );
    try {
      await temp.rename(file.path);
    } on FileSystemException {
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
    }
  }

  Future<PointsSettlementState?> load(String sessionId) async {
    final file = File('${root.path}/$sessionId.json');
    final primary = await _decode(file);
    final recovered = primary ?? await _decode(File('${file.path}.prev'));
    if (recovered == null) {
      if (await file.exists()) {
        throw const PointsRecoveryException(
          'A saved Points Mode session could not be recovered.',
        );
      }
      return null;
    }
    if (recovered['schemaVersion'] != schemaVersion) {
      throw const PointsRecoveryException(
        'This Points Mode save version is not supported; the file was left unchanged.',
      );
    }
    return PointsSettlementState.fromJson(
      (recovered['state'] as Map).map((key, value) => MapEntry('$key', value)),
    );
  }

  Future<Map<String, Object?>?> _decode(File file) async {
    if (!await file.exists()) return null;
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

class PointsRecoveryException implements Exception {
  const PointsRecoveryException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Local-first event snapshot store for complete playable Points matches.
class PointsMatchStore implements PointsMatchRepository {
  PointsMatchStore({required this.root, this.archiveSync});
  static const schemaVersion = 1;
  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  @override
  Future<void> save(PointsGameState match) async {
    final target = File('${root.path}/matches/${match.id}.json');
    await target.parent.create(recursive: true);
    final temp = File('${target.path}.tmp');
    if (await target.exists()) await target.copy('${target.path}.prev');
    final json = {'schemaVersion': schemaVersion, 'match': match.toJson()};
    await temp.writeAsString(jsonEncode(json), flush: true);
    try {
      await temp.rename(target.path);
    } on FileSystemException {
      if (await target.exists()) await target.delete();
      await temp.rename(target.path);
    }
    scheduleMatchArchiveSync(
      sync: archiveSync,
      gameMode: 'points',
      matchId: match.id,
      payload: json,
    );
  }

  @override
  Future<PointsGameState?> load(String id) async {
    final file = File('${root.path}/matches/$id.json');
    final primary = await _decode(file);
    final decoded = primary ?? await _decode(File('${file.path}.prev'));
    if (decoded == null) {
      if (await file.exists()) {
        throw const PointsRecoveryException(
          'This Points Mode match could not be recovered.',
        );
      }
      return null;
    }
    if (decoded['schemaVersion'] != schemaVersion) {
      throw const PointsRecoveryException(
        'This Points Mode match version is unsupported; the file was left unchanged.',
      );
    }
    final match = PointsGameState.fromJson(
      (decoded['match'] as Map).map((k, v) => MapEntry('$k', v)),
    );
    if (match.id != id ||
        match.events.map((e) => e.id).toSet().length != match.events.length) {
      throw const PointsRecoveryException(
        'This Points Mode event history is invalid; the file was left unchanged.',
      );
    }
    return match;
  }

  @override
  Future<List<PointsGameState>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) return const [];
    final result = <PointsGameState>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final id = entity.uri.pathSegments.last.replaceAll('.json', '');
      final match = await load(id);
      if (match != null) result.add(match);
    }
    result.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return result;
  }

  Future<Map<String, Object?>?> _decode(File file) async {
    if (!await file.exists()) return null;
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is Map) return decoded.map((k, v) => MapEntry('$k', v));
    } catch (_) {
      return null;
    }
    return null;
  }
}
