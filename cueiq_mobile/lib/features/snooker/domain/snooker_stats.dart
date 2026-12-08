import '../data/match_records.dart';
import 'snooker_actions.dart';
import 'snooker_engine.dart';
import 'snooker_state.dart';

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
    required this.medianShotMs,
    required this.fastestShotMs,
    required this.slowestShotMs,
    required this.timingTrendMs,
    required this.flukedPots,
    required this.playedDuration,
    required this.snookersLaid,
    required this.timesSnookered,
    required this.escapeAttempts,
    required this.successfulEscapes,
    required this.failedEscapes,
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
  final double? medianShotMs;
  final int? fastestShotMs;
  final int? slowestShotMs;
  final List<int> timingTrendMs;
  final int flukedPots;
  final Duration playedDuration;
  final int snookersLaid;
  final int timesSnookered;
  final int escapeAttempts;
  final int successfulEscapes;
  final int failedEscapes;

  double? get winPercentage =>
      matchesPlayed == 0 ? null : matchesWon / matchesPlayed;

  /// Pots divided by recorded strokes. Null until a stroke has been recorded.
  double? get recordedPotRate =>
      recordedAttempts == 0 ? null : pots / recordedAttempts;

  double? get flukedPotRate => pots == 0 ? null : flukedPots / pots;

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
    var flukedPots = 0;
    final shotTimes = <(DateTime, DateTime, String, int, int, int)>[];
    var millis = 0;
    var snookersLaid = 0;
    var timesSnookered = 0;
    var escapeAttempts = 0;
    var successfulEscapes = 0;
    var failedEscapes = 0;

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
      final snookeredBefore = <String, bool>{};
      var replayState = MatchState.start(match.bestOf);
      for (final replayEvent in match.events) {
        if (replayEvent.isUndo || undone.contains(replayEvent.id)) continue;
        snookeredBefore[replayEvent.id] = replayState.frame.snookerInPlay;
        final replay = SnookerEngine.apply(replayState, replayEvent.action);
        if (replay is ApplyOk) replayState = replay.state;
      }
      for (final event in match.events) {
        if (event.isUndo || undone.contains(event.id)) {
          continue;
        }
        final action = event.action;
        if (action is MarkSnookerLaid) {
          if (event.playerSlot == slot) snookersLaid += 1;
          if (event.playerSlot != null && 1 - event.playerSlot! == slot) {
            timesSnookered += 1;
          }
          continue;
        }
        if (action is QuickAddPoints) {
          if (action.side == slot) points += action.points;
          continue;
        }
        if (action is QuickFoul) {
          if (action.offenderSide == slot) fouls += 1;
          if (1 - action.offenderSide == slot) points += action.points;
          continue;
        }
        if (action is EndQuickFrame || action is SetQuickScoring) continue;
        if (event.playerSlot != slot) {
          continue;
        }
        if (action case RecordEscapeAttempt(:final successful)) {
          escapeAttempts += 1;
          if (successful) {
            successfulEscapes += 1;
          } else {
            failedEscapes += 1;
          }
        } else if (action is PotBall) {
          if (snookeredBefore[event.id] == true) {
            escapeAttempts += 1;
            successfulEscapes += 1;
          }
          pots += 1;
          attempts += 1;
          points += event.pointsAwarded;
          if (action.isFluke) flukedPots += 1;
        } else if (action is PotMultipleReds) {
          if (snookeredBefore[event.id] == true) {
            escapeAttempts += 1;
            successfulEscapes += 1;
          }
          pots += action.annotations.length;
          attempts += 1;
          points += event.pointsAwarded;
          flukedPots += action.annotations
              .where((annotation) => annotation == PotAnnotation.fluke)
              .length;
        } else if (action is RecordQuickVisit) {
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
          if (action.escapeAttempt) {
            escapeAttempts += 1;
            failedEscapes += 1;
          }
        } else if (action is AccidentalMovement && action.isFoul) {
          fouls += 1;
          attempts += 1;
        }
        if (event.shotDurationMs != null) {
          timed += 1;
          timedTotal += event.shotDurationMs!;
          shotTimes.add((
            match.startedAt,
            event.createdAt,
            match.id,
            event.frameNumber,
            event.eventIndex,
            event.shotDurationMs!,
          ));
        }
      }
    }

    shotTimes.sort((a, b) {
      final matchStart = a.$1.compareTo(b.$1);
      if (matchStart != 0) return matchStart;
      final eventTime = a.$2.compareTo(b.$2);
      if (eventTime != 0) return eventTime;
      final matchId = a.$3.compareTo(b.$3);
      if (matchId != 0) return matchId;
      final frame = a.$4.compareTo(b.$4);
      if (frame != 0) return frame;
      return a.$5.compareTo(b.$5);
    });
    final sortedShotDurations = shotTimes.map((shot) => shot.$6).toList()
      ..sort();
    final medianShotMs = switch (sortedShotDurations.length) {
      0 => null,
      final count when count.isOdd =>
        sortedShotDurations[count ~/ 2].toDouble(),
      final count =>
        (sortedShotDurations[count ~/ 2 - 1] +
                sortedShotDurations[count ~/ 2]) /
            2,
    };
    final timingTrend = shotTimes.map((shot) => shot.$6).toList();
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
      medianShotMs: medianShotMs,
      fastestShotMs: sortedShotDurations.isEmpty
          ? null
          : sortedShotDurations.first,
      slowestShotMs: sortedShotDurations.isEmpty
          ? null
          : sortedShotDurations.last,
      timingTrendMs: List.unmodifiable(timingTrend),
      flukedPots: flukedPots,
      playedDuration: Duration(milliseconds: millis),
      snookersLaid: snookersLaid,
      timesSnookered: timesSnookered,
      escapeAttempts: escapeAttempts,
      successfulEscapes: successfulEscapes,
      failedEscapes: failedEscapes,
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
