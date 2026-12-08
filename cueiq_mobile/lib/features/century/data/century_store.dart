import 'dart:convert';
import 'dart:io';

import '../../match_archive/match_archive_snapshot_sync.dart';
import '../domain/century_game.dart';

abstract interface class CenturyRepository {
  Future<void> save(CenturyMatchState match);
  Future<CenturyMatchState?> load(String id);
  Future<List<CenturyMatchState>> loadAll();
}

/// Local-first, recoverable event snapshot storage for Century Mode.
class CenturyStore implements CenturyRepository {
  CenturyStore({required this.root, this.archiveSync});

  static const schemaVersion = 1;
  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  @override
  Future<void> save(CenturyMatchState match) async {
    final verified = CenturyEngine.replay(match);
    try {
      _validateProjection(match, verified);
    } catch (_) {
      throw const CenturyRecoveryException('Century event history is invalid.');
    }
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
      gameMode: 'century',
      matchId: match.id,
      payload: json,
    );
  }

  @override
  Future<CenturyMatchState?> load(String id) async {
    final file = File('${root.path}/matches/$id.json');
    final decoded =
        await _decode(file) ?? await _decode(File('${file.path}.prev'));
    if (decoded == null) {
      if (await file.exists()) {
        throw const CenturyRecoveryException(
          'This Century match could not be recovered; its save was left unchanged.',
        );
      }
      return null;
    }
    if (decoded['schemaVersion'] != schemaVersion) {
      throw const CenturyRecoveryException(
        'This Century match version is unsupported; its save was left unchanged.',
      );
    }
    try {
      final match = CenturyMatchState.fromJson(_map(decoded['match']));
      if (match.id != id) throw const FormatException('Match ID mismatch.');
      final replayed = CenturyEngine.replay(match);
      _validateProjection(match, replayed);
      return replayed;
    } catch (error) {
      throw CenturyRecoveryException(
        'This Century match history is invalid; its save was left unchanged. ($error)',
      );
    }
  }

  @override
  Future<List<CenturyMatchState>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) return const [];
    final matches = <CenturyMatchState>[];
    await for (final entity in directory.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final id = entity.uri.pathSegments.last.replaceFirst(
        RegExp(r'\.json$'),
        '',
      );
      final match = await load(id);
      if (match != null) matches.add(match);
    }
    matches.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return matches;
  }

  Future<Map<String, Object?>?> _decode(File file) async {
    if (!await file.exists()) return null;
    try {
      final value = jsonDecode(await file.readAsString());
      if (value is Map) return _map(value);
    } catch (_) {
      return null;
    }
    return null;
  }
}

class CenturyRecoveryException implements Exception {
  const CenturyRecoveryException(this.message);
  final String message;
  @override
  String toString() => message;
}

Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, item) => MapEntry('$key', item));

void _validateProjection(CenturyMatchState saved, CenturyMatchState replayed) {
  if (saved.id != replayed.id ||
      saved.createdBy != replayed.createdBy ||
      saved.createdAt != replayed.createdAt ||
      saved.targetMode != replayed.targetMode ||
      saved.commonTarget != replayed.commonTarget ||
      saved.redInPlay != replayed.redInPlay ||
      saved.turnOrder.length != replayed.turnOrder.length ||
      saved.turnOrder.asMap().entries.any(
        (entry) => replayed.turnOrder[entry.key] != entry.value,
      ) ||
      saved.turnIndex != replayed.turnIndex ||
      saved.redOnTable != replayed.redOnTable ||
      saved.matchEnded != replayed.matchEnded ||
      saved.loserId != replayed.loserId ||
      saved.pendingYellowDecision != replayed.pendingYellowDecision ||
      saved.pendingYellowActorId != replayed.pendingYellowActorId ||
      saved.currentVisitPoints != replayed.currentVisitPoints ||
      !saved.coloursOnTable.containsAll(replayed.coloursOnTable) ||
      !replayed.coloursOnTable.containsAll(saved.coloursOnTable) ||
      saved.players.length != replayed.players.length) {
    throw const FormatException(
      'Saved Century state does not match its events.',
    );
  }
  for (var index = 0; index < saved.players.length; index++) {
    final left = saved.players[index];
    final right = replayed.players[index];
    if (left.id != right.id ||
        left.name != right.name ||
        left.target != right.target ||
        left.score != right.score ||
        left.completed != right.completed) {
      throw const FormatException(
        'Saved Century scores do not match the event log.',
      );
    }
  }
}
