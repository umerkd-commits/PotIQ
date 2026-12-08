import '../century/data/century_store.dart';
import '../century/domain/century_game.dart';
import '../doubles/data/doubles_store.dart';
import '../points/data/points_store.dart';
import '../points/domain/points_game.dart';
import '../shootout/data/shootout_store.dart';
import '../snooker/data/local_match_store.dart';
import '../team_century/data/team_century_store.dart';
import '../team_century/domain/team_century_game.dart';
import 'personal_match_archive_repository.dart';

class MatchArchiveSyncReport {
  const MatchArchiveSyncReport({
    required this.uploaded,
    required this.imported,
    required this.conflicts,
    required this.failures,
  });

  final int uploaded;
  final int imported;
  final int conflicts;
  final int failures;
}

/// Synchronizes complete, replayable device snapshots into private
/// account-owned archives. It never promotes a personal archive to a verified
/// match or a ranking input.
class MatchArchiveSyncCoordinator {
  MatchArchiveSyncCoordinator({
    required this.repository,
    required this.standard,
    required this.doublesV1,
    required this.doublesV2,
    required this.points,
    required this.century,
    required this.teamCentury,
    required this.shootout,
  });

  final PersonalMatchArchiveRepository repository;
  final LocalMatchStore standard;
  final DoublesStore doublesV1;
  final DoublesStore doublesV2;
  final PointsMatchStore points;
  final CenturyStore century;
  final TeamCenturyStore teamCentury;
  final ShootoutStore shootout;
  Future<MatchArchiveSyncReport>? _active;
  String? _activeAccountId;

  Future<MatchArchiveSyncReport> synchronize(String accountId) {
    if (_active != null && _activeAccountId == accountId) return _active!;
    final operation = _synchronize(accountId);
    _active = operation;
    _activeAccountId = accountId;
    return operation.whenComplete(() {
      if (identical(_active, operation)) {
        _active = null;
        _activeAccountId = null;
      }
    });
  }

  Future<MatchArchiveSyncReport> _synchronize(String accountId) async {
    var uploaded = 0;
    var imported = 0;
    var conflicts = 0;
    var failures = 0;
    final local = await _loadLocal(accountId);
    final localByKey = {for (final document in local) document.key: document};

    for (final document in local) {
      try {
        final result = await repository.syncSnapshot(
          gameMode: document.mode,
          matchId: document.id,
          payload: document.payload,
        );
        switch (result.status) {
          case PersonalArchiveSyncStatus.stored:
            uploaded++;
          case PersonalArchiveSyncStatus.unchanged:
            break;
          case PersonalArchiveSyncStatus.remoteAhead:
            final remote = result.archive;
            if (remote == null) {
              failures++;
            } else {
              await _restore(remote);
              imported++;
            }
          case PersonalArchiveSyncStatus.conflict:
            conflicts++;
          case PersonalArchiveSyncStatus.retryable:
            failures++;
        }
      } catch (_) {
        failures++;
      }
    }

    try {
      final remote = await repository.listOwnArchives();
      for (final archive in remote) {
        if (localByKey.containsKey('${archive.gameMode}:${archive.matchId}')) {
          continue;
        }
        try {
          await _restore(archive);
          imported++;
        } catch (_) {
          failures++;
        }
      }
    } catch (_) {
      failures++;
    }
    return MatchArchiveSyncReport(
      uploaded: uploaded,
      imported: imported,
      conflicts: conflicts,
      failures: failures,
    );
  }

  Future<List<_ArchiveDocument>> _loadLocal(String accountId) async {
    final documents = <_ArchiveDocument>[];
    for (final snapshot in await standard.loadAll()) {
      _add(
        documents,
        'snooker_standard',
        snapshot.match.id,
        snapshot.toJson(),
        accountId,
      );
    }
    for (final snapshot in await doublesV1.loadAll()) {
      _add(
        documents,
        personalArchiveDoublesV1Mode,
        snapshot.match.id,
        snapshot.toJson(),
        accountId,
      );
    }
    for (final snapshot in await doublesV2.loadAll()) {
      _add(
        documents,
        personalArchiveDoublesV2Mode,
        snapshot.match.id,
        snapshot.toJson(),
        accountId,
      );
    }
    for (final match in await points.loadAll()) {
      _add(documents, 'points', match.id, {
        'schemaVersion': PointsMatchStore.schemaVersion,
        'match': match.toJson(),
      }, accountId);
    }
    for (final match in await century.loadAll()) {
      _add(documents, 'century', match.id, {
        'schemaVersion': CenturyStore.schemaVersion,
        'match': match.toJson(),
      }, accountId);
    }
    for (final match in await teamCentury.loadAll()) {
      _add(documents, 'team_century', match.id, {
        'schemaVersion': TeamCenturyStore.schemaVersion,
        'match': match.toJson(),
      }, accountId);
    }
    for (final game in await shootout.loadAll()) {
      _add(
        documents,
        'shootout',
        game.match.id,
        await shootout.archivePayload(game),
        accountId,
      );
    }
    return documents;
  }

  void _add(
    List<_ArchiveDocument> target,
    String mode,
    String id,
    Map<String, Object?> payload,
    String accountId,
  ) {
    if (!archiveBelongsToAccount(payload, accountId)) return;
    target.add(_ArchiveDocument(mode, id, payload));
  }

  Future<void> _restore(PersonalMatchArchive archive) async {
    final payload = archive.payload;
    switch (archive.gameMode) {
      case 'snooker_standard':
        await standard.save(LocalMatchSnapshot.fromJson(payload));
      case personalArchiveDoublesV1Mode:
      case personalArchiveDoublesV2Mode:
        final snapshot = DoublesSnapshot.fromJson(payload);
        final destination = archive.gameMode == personalArchiveDoublesV1Mode
            ? doublesV1
            : doublesV2;
        await destination.save(snapshot);
      case 'points':
        await points.save(PointsGameState.fromJson(_map(payload['match'])));
      case 'century':
        await century.save(CenturyMatchState.fromJson(_map(payload['match'])));
      case 'team_century':
        await teamCentury.save(
          TeamCenturyMatch.fromJson(_map(payload['match'])),
        );
      case 'shootout':
        await shootout.restoreArchive(payload);
      default:
        throw const FormatException('Unsupported personal match mode.');
    }
  }
}

class _ArchiveDocument {
  const _ArchiveDocument(this.mode, this.id, this.payload);
  final String mode;
  final String id;
  final Map<String, Object?> payload;
  String get key => '$mode:$id';
}

Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, item) => MapEntry('$key', item));
