import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../domain/doubles_state.dart';
import 'doubles_records.dart';
import 'doubles_store.dart';

abstract class DoublesRepository {
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    required int bestOf,
    required List<DoublesPlayer> players,
  });

  Future<DoublesCommit> commit(DoublesMatchRecord match, SnookerAction action);

  Future<DoublesCommit> undo(DoublesMatchRecord match);

  Future<List<DoublesMatchRecord>> listMatches(String userId, DoublesMode mode);

  Future<DoublesMatchRecord?> getMatch(String id);
}

/// Saves an accepted doubles event on the phone before the shot counts as recorded.
///
/// There is no server upload yet. The current database cannot store four players
/// or these match lengths.
class LocalDoublesRepository implements DoublesRepository {
  LocalDoublesRepository({required this.v1, required this.v2});

  final DoublesStore v1;
  final DoublesStore v2;

  DoublesStore _store(DoublesMode mode) => mode == DoublesMode.v1 ? v1 : v2;

  @override
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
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
      bestOf: bestOf,
      players: playersWithGuests,
      frameId: newEntityId(),
      startedAt: DateTime.now().toUtc(),
    );
    await _store(mode).save(DoublesSnapshot.capture(match));
    final saved = await _store(mode).load(match.id);
    if (saved == null) {
      throw StateError('The doubles match was not saved on this phone.');
    }
    return saved.match;
  }

  @override
  Future<DoublesCommit> commit(DoublesMatchRecord match, SnookerAction action) {
    return _record(match, DoublesBook.commit(match, action));
  }

  @override
  Future<DoublesCommit> undo(DoublesMatchRecord match) {
    return _record(match, DoublesBook.undo(match));
  }

  Future<DoublesCommit> _record(DoublesMatchRecord before, DoublesCommit result) async {
    final saved = result.match;
    if (saved == null) {
      return result;
    }
    final store = _store(saved.mode);
    final previous = await store.load(before.id);
    await store.save(DoublesSnapshot.capture(saved, previous: previous?.records ?? const []));
    final latest = await store.load(saved.id);
    if (latest == null) {
      throw StateError('The doubles shot was not saved on this phone.');
    }
    return DoublesCommit.ok(latest.match);
  }

  @override
  Future<List<DoublesMatchRecord>> listMatches(String userId, DoublesMode mode) async {
    final snapshots = await _store(mode).loadAll();
    final matches = snapshots.map((snapshot) => snapshot.match).where((match) {
      return match.createdBy == userId || match.players.any((player) => player.userId == userId);
    }).toList();
    matches.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return matches;
  }

  @override
  Future<DoublesMatchRecord?> getMatch(String id) async {
    return (await v1.load(id))?.match ?? (await v2.load(id))?.match;
  }
}

class MemoryDoublesRepository implements DoublesRepository {
  final List<DoublesMatchRecord> matches = [];

  @override
  Future<DoublesMatchRecord> startMatch({
    required String createdBy,
    required DoublesMode mode,
    required int bestOf,
    required List<DoublesPlayer> players,
  }) async {
    final match = DoublesBook.start(
      id: newEntityId(),
      createdBy: createdBy,
      mode: mode,
      bestOf: bestOf,
      players: [
        for (final player in players)
          player.isGuest && player.guestId == null
              ? DoublesPlayer(slot: player.slot, displayName: player.displayName, isGuest: true, guestId: newEntityId())
              : player,
      ],
      frameId: newEntityId(),
      startedAt: DateTime.now().toUtc(),
    );
    matches.add(match);
    return match;
  }

  @override
  Future<DoublesCommit> commit(DoublesMatchRecord match, SnookerAction action) async {
    final result = DoublesBook.commit(match, action);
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
  Future<List<DoublesMatchRecord>> listMatches(String userId, DoublesMode mode) async {
    return matches.where((match) => match.mode == mode && match.createdBy == userId).toList();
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
