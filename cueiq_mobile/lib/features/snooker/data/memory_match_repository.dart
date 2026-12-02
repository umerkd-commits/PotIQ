import '../../authentication/auth_repository.dart';
import '../domain/snooker_actions.dart';
import 'match_records.dart';
import 'match_repository.dart';

class MemoryMatchRepository implements MatchRepository {
  MemoryMatchRepository({List<PlayerProfile>? directory, DateTime Function()? clock})
    : directory = directory ?? [],
      _clock = clock ?? DateTime.now;

  final List<PlayerProfile> directory;
  final List<SnookerMatch> matches = [];
  final DateTime Function() _clock;

  @override
  Future<void> ensureProfile(PlayerAccount account) async {
    directory.removeWhere((player) => player.id == account.id);
    directory.add(
      PlayerProfile(
        id: account.id,
        displayName: account.displayName,
        username: account.username,
      ),
    );
  }

  @override
  Future<List<PlayerProfile>> searchPlayers(String query) async {
    final needle = query.trim().toLowerCase();
    if (needle.length < 2) {
      return const [];
    }
    return directory
        .where(
          (player) =>
              player.displayName.toLowerCase().contains(needle) ||
              player.username.toLowerCase().contains(needle),
        )
        .take(20)
        .toList();
  }

  @override
  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  }) async {
    final prepared = [
      for (final player in players)
        player.isGuest && player.guestId == null
            ? MatchParticipant(
                slot: player.slot,
                displayName: player.displayName,
                isGuest: true,
                guestId: newEntityId(),
              )
            : player,
    ];
    final match = MatchBook.start(
      id: newEntityId(),
      createdBy: createdBy,
      bestOf: bestOf,
      players: prepared,
      frameId: newEntityId(),
      startedAt: _clock().toUtc(),
    );
    matches.add(match);
    return match;
  }

  @override
  Future<CommitResult> commit(SnookerMatch match, SnookerAction action, {int? shotDurationMs}) async {
    final result = MatchBook.commit(match, action, now: _clock().toUtc(), shotDurationMs: shotDurationMs);
    _replace(result.match);
    return result;
  }

  @override
  Future<CommitResult> undo(SnookerMatch match) async {
    final result = MatchBook.undo(match, now: _clock().toUtc());
    _replace(result.match);
    return result;
  }

  @override
  Future<List<SnookerMatch>> listMatches(String userId) async {
    final mine = matches.where((match) => _visible(match, userId)).toList();
    mine.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return mine;
  }

  @override
  Future<SnookerMatch?> getMatch(String id) async {
    for (final match in matches) {
      if (match.id == id) {
        final state = MatchBook.replay(match.bestOf, match.events);
        return SnookerMatch(
          id: match.id,
          createdBy: match.createdBy,
          bestOf: match.bestOf,
          players: match.players,
          startedAt: match.startedAt,
          endedAt: state.matchOver ? match.endedAt : null,
          state: state,
          events: match.events,
          frameIds: match.frameIds,
        );
      }
    }
    return null;
  }

  void _replace(SnookerMatch? match) {
    if (match == null) {
      return;
    }
    final index = matches.indexWhere((item) => item.id == match.id);
    if (index >= 0) {
      matches[index] = match;
    }
  }

  bool _visible(SnookerMatch match, String userId) {
    return match.createdBy == userId || match.players.any((player) => player.userId == userId);
  }
}
