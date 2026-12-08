import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../domain/doubles_state.dart';
import 'doubles_records.dart';
import 'doubles_remote.dart';
import 'doubles_store.dart';

abstract class DoublesRepository {
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    DoublesScoringMethod scoringMethod = DoublesScoringMethod.detailed,
    required int bestOf,
    required List<DoublesPlayer> players,
  });

  Future<DoublesCommit> commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    int? shotDurationMs,
  });

  Future<DoublesCommit> undo(DoublesMatchRecord match);

  Future<List<DoublesMatchRecord>> listMatches(String userId, DoublesMode mode);

  Future<DoublesMatchRecord?> getMatch(String id);
}

/// Saves an accepted doubles event on the phone before the shot counts as recorded.
///
/// When [remote] is set, the same event is uploaded with its original id.
/// A failed upload leaves the local event in place and retries that id.
class LocalDoublesRepository implements DoublesRepository {
  LocalDoublesRepository({required this.v1, required this.v2, this.remote});

  final DoublesStore v1;
  final DoublesStore v2;
  final DoublesRemote? remote;

  static const pendingNotice =
      'Saved on this phone. It will sync when the connection is available.';

  DoublesStore _store(DoublesMode mode) => mode == DoublesMode.v1 ? v1 : v2;

  @override
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    DoublesScoringMethod scoringMethod = DoublesScoringMethod.detailed,
    required int bestOf,
    required List<DoublesPlayer> players,
  }) async {
    final playersWithGuests = [
      for (final player in players)
        player.isGuest && player.guestId == null
            ? DoublesPlayer(
                slot: player.slot,
                displayName: player.displayName,
                isGuest: true,
                guestId: newEntityId(),
              )
            : player,
    ];
    final match = DoublesBook.start(
      id: newEntityId(),
      createdBy: createdBy,
      mode: mode,
      scoringMethod: scoringMethod,
      bestOf: bestOf,
      players: playersWithGuests,
      frameId: newEntityId(),
      startedAt: DateTime.now().toUtc(),
    );
    await _store(mode).save(DoublesSnapshot.capture(match));
    await _uploadPending(mode, match.id);
    final saved = await _store(mode).load(match.id);
    if (saved == null) {
      throw StateError('The doubles match was not saved on this phone.');
    }
    return saved.match;
  }

  @override
  Future<DoublesCommit> commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    int? shotDurationMs,
  }) {
    return _record(
      match,
      DoublesBook.commit(match, action, shotDurationMs: shotDurationMs),
    );
  }

  @override
  Future<DoublesCommit> undo(DoublesMatchRecord match) {
    return _record(match, DoublesBook.undo(match));
  }

  Future<DoublesCommit> _record(
    DoublesMatchRecord before,
    DoublesCommit result,
  ) async {
    final saved = result.match;
    if (saved == null) {
      return result;
    }
    final store = _store(saved.mode);
    final previous = await store.load(before.id);
    await store.save(
      DoublesSnapshot.capture(
        saved,
        previous: previous?.records ?? const [],
        matchUploaded: previous?.matchUploaded ?? false,
      ),
    );
    final uploaded = await _uploadPending(saved.mode, saved.id);
    final latest = await store.load(saved.id);
    if (latest == null) {
      throw StateError('The doubles shot was not saved on this phone.');
    }
    if (uploaded) {
      return DoublesCommit.ok(latest.match);
    }
    return DoublesCommit.ok(latest.match, notice: pendingNotice);
  }

  @override
  Future<List<DoublesMatchRecord>> listMatches(
    String userId,
    DoublesMode mode,
  ) async {
    List<DoublesMatchRecord> remoteMatches = const [];
    Object? remoteError;
    final server = remote;
    if (server != null) {
      try {
        remoteMatches = await server.listMatches(userId, mode);
      } catch (error) {
        remoteError = error;
      }
    }
    final local = await _store(mode).loadAll();
    final byId = <String, DoublesMatchRecord>{
      for (final match in remoteMatches) match.id: match,
    };
    for (final snapshot in local) {
      byId[snapshot.match.id] = _merge(byId[snapshot.match.id], snapshot);
    }
    final visible = byId.values.where((match) {
      return match.createdBy == userId ||
          match.players.any((player) => player.userId == userId);
    }).toList();
    for (final match in visible) {
      final snapshot = _snapshotFor(local, match.id);
      final remoteEvents = remoteMatches
          .where((item) => item.id == match.id)
          .expand((item) => item.events)
          .map((event) => event.id)
          .toSet();
      final known =
          snapshot?.match.events.map((event) => event.id).toSet() ?? const {};
      await _store(mode).save(
        DoublesSnapshot.capture(
          match,
          previous: snapshot?.records ?? const [],
          matchUploaded:
              snapshot?.matchUploaded == true ||
              remoteMatches.any((item) => item.id == match.id),
          adoptedEventIds: remoteEvents.difference(known),
        ),
      );
      await _uploadPending(mode, match.id);
    }
    if (remoteError != null && visible.isEmpty && local.isEmpty) {
      throw remoteError;
    }
    final refreshed = await _store(mode).loadAll();
    final results = refreshed
        .map((snapshot) => snapshot.match)
        .where(
          (match) =>
              match.createdBy == userId ||
              match.players.any((player) => player.userId == userId),
        )
        .toList();
    results.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return results;
  }

  @override
  Future<DoublesMatchRecord?> getMatch(String id) async {
    DoublesMatchRecord? remoteMatch;
    Object? remoteError;
    final server = remote;
    if (server != null) {
      try {
        remoteMatch = await server.getMatch(id);
      } catch (error) {
        remoteError = error;
      }
    }
    final local = await v1.load(id) ?? await v2.load(id);
    if (remoteMatch == null && local == null) {
      if (remoteError != null) {
        throw remoteError;
      }
      return null;
    }
    final merged = _merge(remoteMatch, local);
    final known =
        local?.match.events.map((event) => event.id).toSet() ?? const {};
    final remoteIds =
        remoteMatch?.events.map((event) => event.id).toSet() ?? const {};
    await _store(merged.mode).save(
      DoublesSnapshot.capture(
        merged,
        previous: local?.records ?? const [],
        matchUploaded: local?.matchUploaded == true || remoteMatch != null,
        adoptedEventIds: remoteIds.difference(known),
      ),
    );
    await _uploadPending(merged.mode, id);
    return (await _store(merged.mode).load(id))?.match;
  }

  Future<bool> _uploadPending(DoublesMode mode, String id) async {
    final server = remote;
    if (server == null) {
      return true;
    }
    final store = _store(mode);
    var snapshot = await store.load(id);
    if (snapshot == null) {
      return true;
    }
    if (!snapshot.matchUploaded) {
      try {
        await server.publishMatch(snapshot.match);
        await store.markMatchUploaded(id);
      } catch (_) {
        return false;
      }
      snapshot = await store.load(id);
      if (snapshot == null) {
        return false;
      }
    }
    var previous = _withoutEvents(snapshot.match);
    for (final record in snapshot.records) {
      final after = _through(snapshot.match, record.event.id);
      if (!record.uploaded) {
        try {
          await server.publishAccepted(previous, after);
          await store.markUploaded(id, record.event.id);
        } catch (_) {
          return false;
        }
      }
      previous = after;
    }
    return true;
  }

  DoublesMatchRecord _withoutEvents(DoublesMatchRecord match) {
    return DoublesMatchRecord(
      id: match.id,
      createdBy: match.createdBy,
      mode: match.mode,
      scoringMethod: match.scoringMethod,
      bestOf: match.bestOf,
      players: match.players,
      startedAt: match.startedAt,
      state: DoublesBook.replay(match.mode, match.bestOf, const []),
      events: const [],
      frameIds: match.frameIds,
    );
  }

  DoublesMatchRecord _through(DoublesMatchRecord match, String eventId) {
    final events = <DoublesEvent>[];
    for (final event in match.events) {
      events.add(event);
      if (event.id == eventId) {
        break;
      }
    }
    return DoublesMatchRecord(
      id: match.id,
      createdBy: match.createdBy,
      mode: match.mode,
      scoringMethod: match.scoringMethod,
      bestOf: match.bestOf,
      players: match.players,
      startedAt: match.startedAt,
      endedAt: DoublesBook.replay(match.mode, match.bestOf, events).matchOver
          ? match.endedAt ?? events.last.createdAt
          : null,
      state: DoublesBook.replay(match.mode, match.bestOf, events),
      events: events,
      frameIds: match.frameIds,
    );
  }

  DoublesMatchRecord _merge(
    DoublesMatchRecord? remoteMatch,
    DoublesSnapshot? local,
  ) {
    if (local == null) {
      return remoteMatch!;
    }
    if (remoteMatch == null) {
      return local.match;
    }
    final seen = <String>{};
    final events = <DoublesEvent>[];
    for (final event in local.match.events) {
      seen.add(event.id);
      events.add(event);
    }
    for (final event in remoteMatch.events) {
      if (seen.add(event.id)) {
        events.add(event);
      }
    }
    final frameIds = {...remoteMatch.frameIds, ...local.match.frameIds};
    final state = DoublesBook.replay(
      local.match.mode,
      local.match.bestOf,
      events,
    );
    return DoublesMatchRecord(
      id: local.match.id,
      createdBy: local.match.createdBy,
      mode: local.match.mode,
      scoringMethod:
          local.match.scoringMethod == DoublesScoringMethod.quick ||
              remoteMatch.scoringMethod == DoublesScoringMethod.quick ||
              remoteMatch.events.any(
                (event) => event.action is RecordQuickVisit,
              )
          ? DoublesScoringMethod.quick
          : DoublesScoringMethod.detailed,
      bestOf: local.match.bestOf,
      players: local.match.players,
      startedAt: local.match.startedAt,
      endedAt: state.matchOver
          ? (local.match.endedAt ?? remoteMatch.endedAt)
          : null,
      state: state,
      events: events,
      frameIds: frameIds,
    );
  }

  DoublesSnapshot? _snapshotFor(
    List<DoublesSnapshot> snapshots,
    String matchId,
  ) {
    for (final snapshot in snapshots) {
      if (snapshot.match.id == matchId) {
        return snapshot;
      }
    }
    return null;
  }
}

class MemoryDoublesRepository implements DoublesRepository {
  final List<DoublesMatchRecord> matches = [];

  @override
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    DoublesScoringMethod scoringMethod = DoublesScoringMethod.detailed,
    required int bestOf,
    required List<DoublesPlayer> players,
  }) async {
    final match = DoublesBook.start(
      id: newEntityId(),
      createdBy: createdBy,
      mode: mode,
      scoringMethod: scoringMethod,
      bestOf: bestOf,
      players: [
        for (final player in players)
          player.isGuest && player.guestId == null
              ? DoublesPlayer(
                  slot: player.slot,
                  displayName: player.displayName,
                  isGuest: true,
                  guestId: newEntityId(),
                )
              : player,
      ],
      frameId: newEntityId(),
      startedAt: DateTime.now().toUtc(),
    );
    matches.add(match);
    return match;
  }

  @override
  Future<DoublesCommit> commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    int? shotDurationMs,
  }) async {
    final result = DoublesBook.commit(
      match,
      action,
      shotDurationMs: shotDurationMs,
    );
    _replace(result.match);
    return result;
  }

  @override
  Future<DoublesCommit> undo(DoublesMatchRecord match) async {
    final result = DoublesBook.undo(match);
    _replace(result.match);
    return result;
  }

  void _replace(DoublesMatchRecord? match) {
    if (match == null) {
      return;
    }
    final index = matches.indexWhere((item) => item.id == match.id);
    if (index >= 0) {
      matches[index] = match;
    }
  }

  @override
  Future<List<DoublesMatchRecord>> listMatches(
    String userId,
    DoublesMode mode,
  ) async {
    return matches
        .where((match) => match.mode == mode && match.createdBy == userId)
        .toList();
  }

  @override
  Future<DoublesMatchRecord?> getMatch(String id) async {
    for (final match in matches) {
      if (match.id == id) {
        return match;
      }
    }
    return null;
  }
}
