import 'dart:convert';
import 'dart:io';

import '../../match_archive/match_archive_snapshot_sync.dart';
import '../domain/team_century_game.dart';

abstract interface class TeamCenturyRepository {
  Future<void> save(TeamCenturyMatch match);
  Future<TeamCenturyMatch?> load(String id);
  Future<List<TeamCenturyMatch>> loadAll();
}

/// Team Century has an isolated local event store and never writes to Supabase.
class TeamCenturyStore implements TeamCenturyRepository {
  TeamCenturyStore({required this.root, this.archiveSync});
  static const schemaVersion = 1;
  final Directory root;
  final MatchArchiveSnapshotSync? archiveSync;

  @override
  Future<void> save(TeamCenturyMatch match) async {
    final replayed = TeamCenturyEngine.replay(match);
    if (!_sameProjection(match, replayed)) {
      throw const TeamCenturyRecoveryException(
        'Team Century state does not match its event history.',
      );
    }
    final target = File('${root.path}/matches/${match.id}.json');
    await target.parent.create(recursive: true);
    if (await target.exists()) await target.copy('${target.path}.prev');
    final temp = File('${target.path}.tmp');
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
      gameMode: 'team_century',
      matchId: match.id,
      payload: json,
    );
  }

  @override
  Future<TeamCenturyMatch?> load(String id) async {
    final file = File('${root.path}/matches/$id.json');
    final decoded = await _read(file) ?? await _read(File('${file.path}.prev'));
    if (decoded == null) {
      if (await file.exists()) {
        throw const TeamCenturyRecoveryException(
          'Team Century match could not be recovered; its save was left unchanged.',
        );
      }
      return null;
    }
    if (decoded['schemaVersion'] != schemaVersion) {
      throw const TeamCenturyRecoveryException(
        'Unsupported Team Century save version.',
      );
    }
    try {
      final saved = TeamCenturyMatch.fromJson(_map(decoded['match']));
      if (saved.id != id) throw const FormatException('Match ID mismatch.');
      final replayed = TeamCenturyEngine.replay(saved);
      if (!_sameProjection(saved, replayed)) {
        throw const FormatException('Saved projection does not match events.');
      }
      return replayed;
    } catch (error) {
      throw TeamCenturyRecoveryException(
        'Team Century history is invalid; its save was left unchanged. ($error)',
      );
    }
  }

  @override
  Future<List<TeamCenturyMatch>> loadAll() async {
    final directory = Directory('${root.path}/matches');
    if (!await directory.exists()) return const [];
    final matches = <TeamCenturyMatch>[];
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

  Future<Map<String, Object?>?> _read(File file) async {
    if (!await file.exists()) return null;
    try {
      return _map(jsonDecode(await file.readAsString()));
    } catch (_) {
      return null;
    }
  }
}

class TeamCenturyRecoveryException implements Exception {
  const TeamCenturyRecoveryException(this.message);
  final String message;
  @override
  String toString() => message;
}

Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, item) => MapEntry('$key', item));

bool _sameProjection(TeamCenturyMatch a, TeamCenturyMatch b) =>
    a.id == b.id &&
    a.createdBy == b.createdBy &&
    a.createdAt == b.createdAt &&
    a.teamAName == b.teamAName &&
    a.teamBName == b.teamBName &&
    a.target == b.target &&
    a.redInPlay == b.redInPlay &&
    a.turnIndex == b.turnIndex &&
    a.redOnTable == b.redOnTable &&
    a.pendingYellowDecision == b.pendingYellowDecision &&
    a.pendingYellowActorId == b.pendingYellowActorId &&
    a.currentVisitPoints == b.currentVisitPoints &&
    a.winner == b.winner &&
    a.turnOrder.length == b.turnOrder.length &&
    List.generate(
      a.turnOrder.length,
      (i) => a.turnOrder[i] == b.turnOrder[i],
    ).every((v) => v) &&
    a.coloursOnTable.length == b.coloursOnTable.length &&
    a.coloursOnTable.containsAll(b.coloursOnTable) &&
    a.players.length == b.players.length &&
    List.generate(a.players.length, (i) {
      final x = a.players[i];
      final y = b.players[i];
      return x.id == y.id &&
          x.name == y.name &&
          x.team == y.team &&
          x.score == y.score &&
          x.fouls == y.fouls &&
          x.deductions == y.deductions &&
          x.pots.length == y.pots.length &&
          x.pots.entries.every((e) => y.pots[e.key] == e.value);
    }).every((v) => v);
