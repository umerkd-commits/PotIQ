import '../data/match_records.dart';
import 'snooker_actions.dart';

class PlayerStatistics {
  const PlayerStatistics({
    required this.matchesPlayed,
    required this.matchesWon,
    required this.matchesLost,
    required this.framesWon,
    required this.framesLost,
    required this.pointsScored,
    required this.fouls,
    required this.safeties,
    required this.missedPots,
    required this.pots,
    required this.recordedAttempts,
    required this.highestBreak,
    required this.completedBreaks,
    required this.averageBreak,
    required this.timedShots,
    required this.averageShotMs,
    required this.playedDuration,
  });

  final int matchesPlayed;
  final int matchesWon;
  final int matchesLost;
  final int framesWon;
  final int framesLost;
  final int pointsScored;
  final int fouls;
  final int safeties;
  final int missedPots;
  final int pots;
  final int recordedAttempts;
  final int highestBreak;
  final int completedBreaks;
  final double? averageBreak;
  final int timedShots;
  final double? averageShotMs;
  final Duration playedDuration;

  double? get winPercentage =>
      matchesPlayed == 0 ? null : matchesWon / matchesPlayed;

  /// Pots divided by recorded strokes. Null until a stroke has been recorded.
  double? get recordedPotRate =>
      recordedAttempts == 0 ? null : pots / recordedAttempts;

  static PlayerStatistics fromMatches(
    List<SnookerMatch> matches,
    String identityKey,
  ) {
    var played = 0;
    var won = 0;
    var lost = 0;
    var framesWon = 0;
    var framesLost = 0;
    var points = 0;
    var fouls = 0;
    var safeties = 0;
    var misses = 0;
    var pots = 0;
    var attempts = 0;
    var highest = 0;
    var breakCount = 0;
    var breakTotal = 0;
    var timed = 0;
    var timedTotal = 0;
    var millis = 0;

    for (final match in matches) {
      final slot = _slot(match, identityKey);
      if (slot == null) {
        continue;
      }
      played += 1;
      if (match.state.matchOver) {
        if (match.state.matchWinner == slot) {
          won += 1;
        } else if (match.state.matchWinner != null) {
          lost += 1;
        }
      }
      framesWon += match.state.framesWon[slot];
      framesLost += match.state.framesWon[1 - slot];
      final end = match.endedAt ?? match.startedAt;
      millis += end.difference(match.startedAt).inMilliseconds;
      for (final entry in match.state.breaks) {
        if (entry.playerSlot == slot) {
          breakCount += 1;
          breakTotal += entry.points;
          if (entry.points > highest) {
            highest = entry.points;
          }
        }
      }
      if (match.state.frame.striker == slot &&
          match.state.frame.currentBreak > highest) {
        highest = match.state.frame.currentBreak;
      }
      final undone = {
        for (final event in match.events)
          if (event.undoesEventId != null) event.undoesEventId!,
      };
      for (final event in match.events) {
        if (event.isUndo ||
            undone.contains(event.id) ||
            event.playerSlot != slot) {
          continue;
        }
        final action = event.action;
        if (action is PotBall) {
          pots += 1;
          attempts += 1;
          points += event.pointsAwarded;
        } else if (action is PotMultipleReds) {
          pots += action.annotations.length;
          attempts += 1;
          points += event.pointsAwarded;
        } else if (action is SafetyShot) {
          safeties += 1;
          attempts += 1;
        } else if (action is MissedPot) {
          misses += 1;
          attempts += 1;
        } else if (action is DeclareFoul) {
          fouls += 1;
          attempts += 1;
        } else if (action is AccidentalMovement && action.isFoul) {
          fouls += 1;
          attempts += 1;
        }
        if (event.shotDurationMs != null) {
          timed += 1;
          timedTotal += event.shotDurationMs!;
        }
      }
    }

    return PlayerStatistics(
      matchesPlayed: played,
      matchesWon: won,
      matchesLost: lost,
      framesWon: framesWon,
      framesLost: framesLost,
      pointsScored: points,
      fouls: fouls,
      safeties: safeties,
      missedPots: misses,
      pots: pots,
      recordedAttempts: attempts,
      highestBreak: highest,
      completedBreaks: breakCount,
      averageBreak: breakCount == 0 ? null : breakTotal / breakCount,
      timedShots: timed,
      averageShotMs: timed == 0 ? null : timedTotal / timed,
      playedDuration: Duration(milliseconds: millis),
    );
  }
}

class HeadToHead {
  const HeadToHead({
    required this.matches,
    required this.winsForFirst,
    required this.winsForSecond,
    required this.framesForFirst,
    required this.framesForSecond,
  });

  final int matches;
  final int winsForFirst;
  final int winsForSecond;
  final int framesForFirst;
  final int framesForSecond;

  static HeadToHead between(
    List<SnookerMatch> matches,
    String firstKey,
    String secondKey,
  ) {
    var played = 0;
    var firstWins = 0;
    var secondWins = 0;
    var firstFrames = 0;
    var secondFrames = 0;
    for (final match in matches) {
      final first = _slot(match, firstKey);
      final second = _slot(match, secondKey);
      if (first == null || second == null || first == second) {
        continue;
      }
      played += 1;
      firstFrames += match.state.framesWon[first];
      secondFrames += match.state.framesWon[second];
      if (match.state.matchWinner == first) {
        firstWins += 1;
      } else if (match.state.matchWinner == second) {
        secondWins += 1;
      }
    }
    return HeadToHead(
      matches: played,
      winsForFirst: firstWins,
      winsForSecond: secondWins,
      framesForFirst: firstFrames,
      framesForSecond: secondFrames,
    );
  }
}

int? _slot(SnookerMatch match, String identityKey) {
  for (final player in match.players) {
    if (player.identityKey == identityKey ||
        (player.isGuest &&
            identityKey == 'name:${player.displayName.trim().toLowerCase()}')) {
      return player.slot;
    }
  }
  return null;
}
