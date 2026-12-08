import '../../doubles/data/doubles_records.dart';
import '../../doubles/domain/doubles_state.dart';
import '../../century/domain/century_game.dart';
import '../../points/domain/points_game.dart';
import '../../shootout/domain/shootout_game.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_engine.dart';
import '../../snooker/domain/snooker_state.dart';
import '../../team_century/domain/team_century_game.dart';
import 'achievement_engine.dart';

/// Builds achievement inputs from completed, account-owned local records.
///
/// Local records are self-recorded by default. A caller may supply
/// multiplayer-confirmed only after loading a trusted authoritative result;
/// a local QR session or synced personal archive is not verification.
///
/// Century and Team Century expose completed-result/winner projections but no
/// snooker breaks or comparable competitive frame totals. Points Mode exposes
/// completion and participation only: it has no winner, and monetary/T
/// settlement is not a sporting achievement. Shootout embeds the Standard
/// Snooker event ledger, so its completed breaks and effective, detailed
/// pot/safety events can be attributed without combining them with other
/// modes. These locally stored mode records are always self-recorded.
abstract final class AchievementEvidenceMapper {
  static List<AchievementMatchEvidence> standardSnooker(
    Iterable<SnookerMatch> matches,
    String userId, {
    AchievementConfidence confidence = AchievementConfidence.selfRecorded,
  }) => [
    for (final match in matches)
      if (_standardForUser(match, userId) case final slot?)
        AchievementMatchEvidence(
          matchId: match.id,
          mode: AchievementMode.standardSnooker,
          completed: match.state.matchOver,
          completedAt: match.endedAt,
          won: match.state.matchWinner == slot,
          comeback: _standardComeback(match, slot),
          framesWon: match.state.framesWon[slot],
          confidence: confidence,
          breaks: [
            for (final entry in match.state.breaks)
              if (entry.playerSlot == slot)
                AchievementBreakEvidence(points: entry.points),
          ],
          events: _standardEvents(match, slot),
        ),
  ];

  static List<AchievementMatchEvidence> doubles(
    Iterable<DoublesMatchRecord> matches,
    String userId, {
    AchievementConfidence confidence = AchievementConfidence.selfRecorded,
  }) => [
    for (final match in matches)
      if (_doublesForUser(match, userId) case final slot?)
        AchievementMatchEvidence(
          matchId: match.id,
          mode: match.mode == DoublesMode.v1
              ? AchievementMode.doublesVisit
              : AchievementMode.doublesAlternateShot,
          completed: match.state.matchOver,
          completedAt: match.endedAt,
          won: match.state.matchWinner == DoublesRotation.teamOf(slot),
          comeback: _doublesComeback(match, DoublesRotation.teamOf(slot)),
          framesWon: match.state.framesWon[DoublesRotation.teamOf(slot)],
          confidence: confidence,
          breaks: [
            for (final entry in match.state.breaks)
              if (entry.playerSlot == slot)
                AchievementBreakEvidence(points: entry.points),
          ],
          events: _doublesEvents(match, slot),
        ),
  ];

  static List<AchievementMatchEvidence> century(
    Iterable<CenturyMatchState> matches,
    String userId,
  ) => [
    for (final source in matches)
      if (source.players.any((player) => player.id == userId))
        _centuryEvidence(CenturyEngine.replay(source), userId),
  ];

  static AchievementMatchEvidence _centuryEvidence(
    CenturyMatchState match,
    String userId,
  ) => AchievementMatchEvidence(
    matchId: 'century:${match.id}',
    mode: AchievementMode.century,
    completed: match.matchEnded,
    completedAt: match.effectiveEvents.isEmpty
        ? null
        : match.effectiveEvents.last.createdAt,
    // A manual early end has no loser and therefore does not prove a win.
    won: match.loserId != null && match.loserId != userId,
    framesWon: 0,
    confidence: AchievementConfidence.selfRecorded,
  );

  static List<AchievementMatchEvidence> teamCentury(
    Iterable<TeamCenturyMatch> matches,
    String userId,
  ) => [
    for (final source in matches)
      if (source.players.any((player) => player.id == userId))
        _teamCenturyEvidence(TeamCenturyEngine.replay(source), userId),
  ];

  static AchievementMatchEvidence _teamCenturyEvidence(
    TeamCenturyMatch match,
    String userId,
  ) {
    final player = match.playerById(userId)!;
    return AchievementMatchEvidence(
      matchId: 'team-century:${match.id}',
      mode: AchievementMode.teamCentury,
      completed: match.matchEnded,
      completedAt: match.effectiveEvents.isEmpty
          ? null
          : match.effectiveEvents.last.createdAt,
      won: match.winner != null && match.winner == player.team,
      framesWon: 0,
      confidence: AchievementConfidence.selfRecorded,
    );
  }

  static List<AchievementMatchEvidence> shootout(
    Iterable<ShootoutGame> games,
    String userId,
  ) => [
    for (final game in games)
      if (_standardForUser(game.match, userId) case final slot?)
        AchievementMatchEvidence(
          matchId: 'shootout:${game.match.id}',
          mode: AchievementMode.shootout,
          completed: game.isComplete,
          completedAt: game.completedAt ?? game.match.endedAt,
          won:
              game.match.state.matchOver &&
              game.match.state.matchWinner == slot,
          framesWon: game.match.state.framesWon[slot],
          confidence: AchievementConfidence.selfRecorded,
          breaks: [
            for (final entry in game.match.state.breaks)
              if (entry.playerSlot == slot)
                AchievementBreakEvidence(points: entry.points),
          ],
          events: _standardEvents(game.match, slot),
        ),
  ];

  static List<AchievementMatchEvidence> points(
    Iterable<PointsGameState> matches,
    String userId,
  ) => [
    for (final source in matches)
      if (source.participants.any((player) => player.id == userId))
        _pointsEvidence(PointsGameEngine.replayEvents(source), userId),
  ];

  static AchievementMatchEvidence _pointsEvidence(
    PointsGameState match,
    String userId,
  ) {
    final undone = {
      for (final event in match.events)
        if (event.isUndo) event.undoesEventId!,
    };
    final effective = match.events
        .where((event) => !event.isUndo && !undone.contains(event.id))
        .toList();
    return AchievementMatchEvidence(
      matchId: 'points:${match.id}',
      mode: AchievementMode.points,
      completed: match.matchEnded,
      completedAt: effective.isEmpty ? null : effective.last.createdAt,
      won: false,
      framesWon: 0,
      confidence: AchievementConfidence.selfRecorded,
    );
  }

  static int? _standardForUser(SnookerMatch match, String userId) {
    for (final player in match.players) {
      if (player.userId == userId) return player.slot;
    }
    return null;
  }

  static int? _doublesForUser(DoublesMatchRecord match, String userId) {
    for (final player in match.players) {
      if (player.userId == userId) return player.slot;
    }
    return null;
  }

  static bool _standardComeback(SnookerMatch match, int slot) {
    if (match.state.matchWinner != slot) return false;
    var playerFrames = 0;
    var opponentFrames = 0;
    var trailed = false;
    final frames = [...match.state.completedFrames]
      ..sort((a, b) => a.frameNumber.compareTo(b.frameNumber));
    for (final frame in frames) {
      if (frame.winnerSlot == slot) {
        playerFrames++;
      } else {
        opponentFrames++;
      }
      if (playerFrames < opponentFrames) trailed = true;
    }
    return trailed;
  }

  static bool _doublesComeback(DoublesMatchRecord match, int team) {
    if (match.state.matchWinner != team) return false;
    var teamFrames = 0;
    var opponentFrames = 0;
    var trailed = false;
    final frames = [...match.state.completedFrames]
      ..sort((a, b) => a.frameNumber.compareTo(b.frameNumber));
    for (final frame in frames) {
      if (frame.winnerTeam == team) {
        teamFrames++;
      } else {
        opponentFrames++;
      }
      if (teamFrames < opponentFrames) trailed = true;
    }
    return trailed;
  }

  static List<AchievementEventEvidence> _standardEvents(
    SnookerMatch match,
    int slot,
  ) {
    final undone = {
      for (final event in match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final evidence = <AchievementEventEvidence>[];
    var replayState = MatchState.start(match.bestOf);
    for (final event in match.events) {
      if (event.isUndo || undone.contains(event.id)) continue;
      final wasSnookered = replayState.frame.snookerInPlay;
      if (event.playerSlot == slot) {
        switch (event.action) {
          case PotBall(:final isFluke):
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.pot,
                points: event.pointsAwarded,
                isFluke: isFluke,
                occurredAt: event.createdAt,
              ),
            );
            if (wasSnookered) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.escapeAttempt,
                  escapeSuccessful: true,
                  occurredAt: event.createdAt,
                ),
              );
            }
          case PotMultipleReds(:final annotations):
            for (final annotation in annotations) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.pot,
                  points: 1,
                  isFluke: annotation == PotAnnotation.fluke,
                  occurredAt: event.createdAt,
                ),
              );
            }
            if (wasSnookered) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.escapeAttempt,
                  escapeSuccessful: true,
                  occurredAt: event.createdAt,
                ),
              );
            }
          case SafetyShot():
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.safety,
                occurredAt: event.createdAt,
              ),
            );
          case MarkSnookerLaid():
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.snookerLaid,
                occurredAt: event.createdAt,
              ),
            );
          case RecordEscapeAttempt(:final successful):
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.escapeAttempt,
                escapeSuccessful: successful,
                occurredAt: event.createdAt,
              ),
            );
          default:
            break;
        }
      }
      final applied = SnookerEngine.apply(replayState, event.action);
      if (applied is ApplyOk) replayState = applied.state;
    }
    return evidence;
  }

  static List<AchievementEventEvidence> _doublesEvents(
    DoublesMatchRecord match,
    int slot,
  ) {
    final undone = {
      for (final event in match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    final evidence = <AchievementEventEvidence>[];
    var replayState = DoublesMatch.start(
      mode: match.mode,
      bestOf: match.bestOf,
    );
    for (final event in match.events) {
      if (event.isUndo || undone.contains(event.id)) continue;
      final wasSnookered = replayState.frame.snookerInPlay;
      if (event.playerSlot == slot) {
        switch (event.action) {
          case PotBall(:final isFluke):
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.pot,
                points: event.pointsAwarded,
                isFluke: isFluke,
                occurredAt: event.createdAt,
              ),
            );
            if (wasSnookered) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.escapeAttempt,
                  escapeSuccessful: true,
                  occurredAt: event.createdAt,
                ),
              );
            }
          case PotMultipleReds(:final annotations):
            for (final annotation in annotations) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.pot,
                  points: 1,
                  isFluke: annotation == PotAnnotation.fluke,
                  occurredAt: event.createdAt,
                ),
              );
            }
            if (wasSnookered) {
              evidence.add(
                AchievementEventEvidence(
                  kind: AchievementEventKind.escapeAttempt,
                  escapeSuccessful: true,
                  occurredAt: event.createdAt,
                ),
              );
            }
          case SafetyShot():
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.safety,
                occurredAt: event.createdAt,
              ),
            );
          case MarkSnookerLaid():
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.snookerLaid,
                occurredAt: event.createdAt,
              ),
            );
          case RecordEscapeAttempt(:final successful):
            evidence.add(
              AchievementEventEvidence(
                kind: AchievementEventKind.escapeAttempt,
                escapeSuccessful: successful,
                occurredAt: event.createdAt,
              ),
            );
          default:
            break;
        }
      }
      final applied = DoublesBook.apply(replayState, event.action);
      if (applied is DoublesApplyOk) replayState = applied.state;
    }
    return evidence;
  }
}
