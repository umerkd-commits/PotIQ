import '../../authentication/auth_repository.dart';
import 'match_records.dart';
import '../domain/snooker_actions.dart';

abstract class MatchRepository {
  Future<void> ensureProfile(PlayerAccount account);

  Future<List<PlayerProfile>> searchPlayers(String query);

  Future<SnookerMatch> startMatch({
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
  });

  Future<CommitResult> commit(
    SnookerMatch match,
    SnookerAction action, {
    int? shotDurationMs,
  });

  Future<CommitResult> undo(SnookerMatch match);

  Future<List<SnookerMatch>> listMatches(String userId);

  Future<SnookerMatch?> getMatch(String id);
}

/// The existing authenticated save path used after a local event is durable.
abstract class SyncingMatchRepository implements MatchRepository {
  Future<void> publishAccepted(SnookerMatch before, SnookerMatch after);
}
