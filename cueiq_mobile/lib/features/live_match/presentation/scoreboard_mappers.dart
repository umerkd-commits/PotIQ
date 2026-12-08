import '../../doubles/data/doubles_records.dart';
import '../../doubles/domain/doubles_state.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import 'dedicated_scoreboard_screen.dart';

/// Converts engine-owned match projections to a read-only scoreboard model.
/// The renderer has no scoring controls and cannot mutate the match.
class ScoreboardMappers {
  const ScoreboardMappers._();

  static ScoreboardViewModel standardSnooker(SnookerMatch match) {
    final state = match.state;
    final frame = state.frame;
    return ScoreboardViewModel(
      matchTitle: 'Standard Snooker',
      frameNumber: state.frameNumber,
      frameCount: state.bestOf,
      currentPlayerId: match.player(frame.striker).identityKey,
      currentBreak: frame.currentBreak,
      recentShots: _snookerRecentShots(match.events, (slot) {
        if (slot == null) return null;
        return match.player(slot).displayName;
      }),
      players: [
        for (final player in match.players)
          ScoreboardPlayer(
            id: player.identityKey,
            name: player.displayName,
            avatarId: player.avatarId,
            matchScore: state.framesWon[player.slot],
            frameScore: frame.scores[player.slot],
          ),
      ],
    );
  }

  static ScoreboardViewModel doubles(DoublesMatchRecord match) {
    final state = match.state;
    final frame = state.frame;
    return ScoreboardViewModel(
      matchTitle: match.mode.label,
      frameNumber: state.frameNumber,
      frameCount: state.bestOf,
      currentPlayerId: match.player(frame.striker).identityKey,
      currentBreak: frame.currentBreak,
      recentShots: _doublesRecentShots(match.events, (slot) {
        if (slot == null) return null;
        return match.player(slot).displayName;
      }),
      players: [
        for (final player in match.players)
          ScoreboardPlayer(
            id: player.identityKey,
            name: player.displayName,
            avatarId: player.avatarId,
            matchScore: state.framesWon[player.slot.isEven ? 0 : 1],
            frameScore: frame.scores[player.slot.isEven ? 0 : 1],
            teamName: player.slot.isEven ? 'Team A' : 'Team B',
          ),
      ],
    );
  }
}

List<ScoreboardRecentShot> _snookerRecentShots(
  Iterable<StoredEvent> events,
  String? Function(int? slot) playerName,
) {
  final undone = events
      .where((event) => event.isUndo)
      .map((event) => event.undoesEventId)
      .whereType<String>()
      .toSet();
  final active =
      events
          .where(
            (event) =>
                !event.isUndo &&
                !undone.contains(event.id) &&
                _isPhysicalShot(event.action),
          )
          .toList()
        ..sort((a, b) => a.eventIndex.compareTo(b.eventIndex));
  return [
    for (final event in active.reversed.take(5))
      ScoreboardRecentShot(
        description: describeAction(event.action),
        playerName: playerName(event.playerSlot),
        duration: event.shotDurationMs == null
            ? null
            : Duration(milliseconds: event.shotDurationMs!),
      ),
  ];
}

List<ScoreboardRecentShot> _doublesRecentShots(
  Iterable<DoublesEvent> events,
  String? Function(int? slot) playerName,
) {
  final undone = events
      .where((event) => event.isUndo)
      .map((event) => event.undoesEventId)
      .whereType<String>()
      .toSet();
  final active =
      events
          .where(
            (event) =>
                !event.isUndo &&
                !undone.contains(event.id) &&
                _isPhysicalShot(event.action),
          )
          .toList()
        ..sort((a, b) => a.eventIndex.compareTo(b.eventIndex));
  return [
    for (final event in active.reversed.take(5))
      ScoreboardRecentShot(
        description: describeAction(event.action),
        playerName: playerName(event.playerSlot),
        duration: event.shotDurationMs == null
            ? null
            : Duration(milliseconds: event.shotDurationMs!),
      ),
  ];
}

bool _isPhysicalShot(SnookerAction action) => switch (action) {
  PotBall() ||
  PotMultipleReds() ||
  RecordQuickVisit() ||
  SafetyShot() ||
  MissedPot() ||
  DeclareFoul() ||
  AccidentalMovement() ||
  RecordEscapeAttempt() => true,
  _ => false,
};
