import 'dart:async';

typedef MatchArchiveSnapshotSync = Future<void> Function(
  String gameMode,
  String matchId,
  Map<String, Object?> payload,
);

/// Local persistence always completes first. Remote failure is left for the
/// next foreground synchronization; it never rejects an accepted score.
void scheduleMatchArchiveSync({
  required MatchArchiveSnapshotSync? sync,
  required String gameMode,
  required String matchId,
  required Map<String, Object?> payload,
}) {
  if (sync == null) return;
  unawaited(
    Future<void>.sync(() => sync(gameMode, matchId, payload))
        .catchError((Object _) {}),
  );
}
