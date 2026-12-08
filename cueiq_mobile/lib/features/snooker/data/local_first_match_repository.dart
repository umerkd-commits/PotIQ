import '../../authentication/auth_repository.dart';
import '../domain/snooker_actions.dart';
import 'local_match_store.dart';
import 'match_records.dart';
import 'match_repository.dart';

/// Saves an accepted Standard Snooker event on the phone before reporting success.
///
/// The remote repository remains the authenticated Supabase path. A failed
/// upload leaves the local event in place and retries the same event id.
class LocalFirstMatchRepository implements MatchRepository {
  LocalFirstMatchRepository({
    required this.remote,
    required this.store,
    this.uploadTimeout = const Duration(seconds: 3),
  });

  final SyncingMatchRepository remote;
  final LocalMatchStore store;
  final Duration uploadTimeout;

  static const pendingNotice = 'Saved on this phone. It will sync when the connection is available.';

  @override
  Future<void> ensureProfile(PlayerAccount account) => remote.ensureProfile(account);

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) => remote.searchPlayers(query);

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) async {
    final match = await remote.startMatch(createdBy: createdBy, bestOf: bestOf, players: players);
    await store.save(await LocalMatchSnapshot.capture(store: store, match: match));
    return match;
  }

  @override
  Future<CommitResult> commit(SnookerMatch match, SnookerAction action, {int? shotDurationMs}) {
    return _record(MatchBook.commit(match, action, shotDurationMs: shotDurationMs));
  }

  @override
  Future<CommitResult> undo(SnookerMatch match) {
    return _record(MatchBook.undo(match));
  }

  Future<CommitResult> _record(CommitResult result) async {
    final saved = result.match;
    if (saved == null) {
      return result;
    }
    await store.save(await LocalMatchSnapshot.capture(store: store, match: saved));
    final uploaded = await _uploadPending(saved.id).timeout(
      uploadTimeout,
      onTimeout: () => false,
    );
    final latest = await store.load(saved.id);
    final match = latest?.match ?? saved;
    if (uploaded) {
      return CommitResult.ok(match);
    }
    return CommitResult.savedLocally(match, pendingNotice);
  }

  @override
  Future<List<SnookerMatch>> listMatches(String userId) async {
    List<SnookerMatch> remoteMatches = const [];
    Object? remoteError;
    try {
      remoteMatches = await remote.listMatches(userId);
    } catch (error) {
      remoteError = error;
    }
    final local = await store.loadAll();
    final byId = <String, SnookerMatch>{for (final match in remoteMatches) match.id: match};
    for (final snapshot in local) {
      byId[snapshot.match.id] = _merge(byId[snapshot.match.id], snapshot);
    }
    final visible = byId.values.where((match) {
      return match.createdBy == userId || match.players.any((player) => player.userId == userId);
    }).toList();
    for (final match in visible) {
      final snapshot = _snapshotFor(local, match.id);
      final remoteEvents = remoteMatches
          .where((item) => item.id == match.id)
          .expand((item) => item.events)
          .map((event) => event.id)
          .toSet();
      final known = snapshot?.match.events.map((event) => event.id).toSet() ?? const {};
      await store.save(
        await LocalMatchSnapshot.capture(
          store: store,
          match: match,
          uploadedEventIds: snapshot?.uploadedEventIds ?? const {},
          adoptedEventIds: remoteEvents.difference(known),
        ),
      );
      await _uploadPending(match.id);
    }
    if (remoteError != null && visible.isEmpty) {
      throw remoteError;
    }
    final refreshed = await store.loadAll();
    final results = refreshed
        .map((snapshot) => snapshot.match)
        .where((match) => match.createdBy == userId || match.players.any((player) => player.userId == userId))
        .toList();
    results.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return results;
  }

  @override
  Future<SnookerMatch?> getMatch(String id) async {
    SnookerMatch? remoteMatch;
    Object? remoteError;
    try {
      remoteMatch = await remote.getMatch(id);
    } catch (error) {
      remoteError = error;
    }
    final local = await store.load(id);
    if (remoteMatch == null && local == null) {
      if (remoteError != null) {
        throw remoteError;
      }
      return null;
    }
    final merged = _merge(remoteMatch, local);
    final known = local?.match.events.map((event) => event.id).toSet() ?? const {};
    final remoteIds = remoteMatch?.events.map((event) => event.id).toSet() ?? const {};
    await store.save(
      await LocalMatchSnapshot.capture(
        store: store,
        match: merged,
        uploadedEventIds: local?.uploadedEventIds ?? const {},
        adoptedEventIds: remoteIds.difference(known),
      ),
    );
    await _uploadPending(id);
    return (await store.load(id))?.match;
  }

  Future<bool> _uploadPending(String matchId) async {
    final snapshot = await store.load(matchId);
    if (snapshot == null) {
      return true;
    }
    var previous = _withoutEvents(snapshot.match);
    for (final record in snapshot.records) {
      final after = _matchThrough(snapshot.match, record.event.id);
      if (!record.uploaded) {
        try {
          await remote.publishAccepted(previous, after);
          await store.markUploaded(matchId, record.event.id);
        } catch (_) {
          return false;
        }
      }
      previous = after;
    }
    return true;
  }

  SnookerMatch _withoutEvents(SnookerMatch match) {
    return SnookerMatch(
      id: match.id,
      createdBy: match.createdBy,
      bestOf: match.bestOf,
      players: match.players,
      startedAt: match.startedAt,
      state: MatchBook.replay(match.bestOf, const []),
      events: const [],
      frameIds: match.frameIds,
    );
  }

  SnookerMatch _merge(SnookerMatch? remoteMatch, LocalMatchSnapshot? local) {
    if (local == null) {
      return remoteMatch!;
    }
    if (remoteMatch == null) {
      return local.match;
    }
    final seen = <String>{};
    final events = <StoredEvent>[];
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
    final state = MatchBook.replay(local.match.bestOf, events);
    return SnookerMatch(
      id: local.match.id,
      createdBy: local.match.createdBy,
      bestOf: local.match.bestOf,
      players: local.match.players,
      startedAt: local.match.startedAt,
      endedAt: state.matchOver ? (local.match.endedAt ?? remoteMatch.endedAt) : null,
      state: state,
      events: events,
      frameIds: frameIds,
    );
  }

  SnookerMatch _matchThrough(SnookerMatch match, String eventId) {
    final events = <StoredEvent>[];
    for (final event in match.events) {
      events.add(event);
      if (event.id == eventId) {
        break;
      }
    }
    final state = MatchBook.replay(match.bestOf, events);
    return SnookerMatch(
      id: match.id,
      createdBy: match.createdBy,
      bestOf: match.bestOf,
      players: match.players,
      startedAt: match.startedAt,
      endedAt: state.matchOver ? match.endedAt : null,
      state: state,
      events: events,
      frameIds: match.frameIds,
    );
  }

  LocalMatchSnapshot? _snapshotFor(List<LocalMatchSnapshot> snapshots, String matchId) {
    for (final snapshot in snapshots) {
      if (snapshot.match.id == matchId) {
        return snapshot;
      }
    }
    return null;
  }
}
