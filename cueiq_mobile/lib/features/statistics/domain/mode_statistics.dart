import '../../century/domain/century_game.dart';
import '../../doubles/data/doubles_records.dart';
import '../../points/domain/points_game.dart';
import '../../shootout/domain/shootout_game.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_stats.dart';
import '../../team_century/domain/team_century_game.dart';

/// Event-derived personal statistics for modes whose records use independent
/// local engines. These values are descriptive only; they are not competitive
/// rankings or verified results.
class CenturyPersonalStatistics {
  const CenturyPersonalStatistics({
    required this.matchesPlayed,
    required this.targetsReached,
    required this.pointsScored,
    required this.pots,
    required this.fouls,
    required this.misses,
    required this.redMisses,
    required this.timedActions,
    required this.averageActionMs,
    required this.medianActionMs,
    required this.fastestActionMs,
    required this.longestActionMs,
    required this.actionDurationHistoryMs,
  });

  final int matchesPlayed;
  final int targetsReached;
  final int pointsScored;
  final int pots;
  final int fouls;
  final int misses;
  final int redMisses;
  final int timedActions;
  final double? averageActionMs;
  final double? medianActionMs;
  final int? fastestActionMs;
  final int? longestActionMs;
  final List<int> actionDurationHistoryMs;

  factory CenturyPersonalStatistics.fromMatches(
    Iterable<CenturyMatchState> matches,
    String playerId,
  ) {
    var played = 0;
    var targets = 0;
    var points = 0;
    var pots = 0;
    var fouls = 0;
    var misses = 0;
    var redMisses = 0;
    final timedEvents = <(DateTime, DateTime, String, int, int)>[];
    for (final match in matches.where(
      (item) => item.matchEnded && item.playerById(playerId) != null,
    )) {
      played++;
      final player = match.playerById(playerId)!;
      if (player.completed) targets++;
      for (final event in match.effectiveEvents.where(
        (item) => item.actorId == playerId,
      )) {
        if (event.shotDurationMs != null && event.shotDurationMs! >= 0) {
          timedEvents.add((
            match.createdAt,
            event.createdAt,
            match.id,
            event.index,
            event.shotDurationMs!,
          ));
        }
        if (event.action?['type'] == 'pot') {
          pots++;
          points += (event.details['points'] as int? ?? 0);
        } else if (event.type == 'foul') {
          fouls++;
        } else if (event.type == 'red_miss') {
          redMisses++;
        } else if (event.type == 'miss') {
          misses++;
        }
      }
    }
    timedEvents.sort(_compareTimedEvents);
    final timing = _timingSummary(timedEvents.map((event) => event.$5));
    return CenturyPersonalStatistics(
      matchesPlayed: played,
      targetsReached: targets,
      pointsScored: points,
      pots: pots,
      fouls: fouls,
      misses: misses,
      redMisses: redMisses,
      timedActions: timing.count,
      averageActionMs: timing.averageMs,
      medianActionMs: timing.medianMs,
      fastestActionMs: timing.fastestMs,
      longestActionMs: timing.longestMs,
      actionDurationHistoryMs: timing.historyMs,
    );
  }
}

class TeamCenturyPersonalStatistics {
  const TeamCenturyPersonalStatistics({
    required this.matchesPlayed,
    required this.teamWins,
    required this.pointsContributed,
    required this.pots,
    required this.fouls,
    required this.deductions,
    required this.timedActions,
    required this.averageActionMs,
    required this.medianActionMs,
    required this.fastestActionMs,
    required this.longestActionMs,
    required this.actionDurationHistoryMs,
  });

  final int matchesPlayed;
  final int teamWins;
  final int pointsContributed;
  final int pots;
  final int fouls;
  final int deductions;
  final int timedActions;
  final double? averageActionMs;
  final double? medianActionMs;
  final int? fastestActionMs;
  final int? longestActionMs;
  final List<int> actionDurationHistoryMs;

  factory TeamCenturyPersonalStatistics.fromMatches(
    Iterable<TeamCenturyMatch> matches,
    String playerId,
  ) {
    var played = 0;
    var wins = 0;
    var points = 0;
    var pots = 0;
    var fouls = 0;
    var deductions = 0;
    final timedEvents = <(DateTime, DateTime, String, int, int)>[];
    for (final match in matches.where(
      (item) => item.matchEnded && item.playerById(playerId) != null,
    )) {
      played++;
      final player = match.playerById(playerId)!;
      if (match.winner == player.team) wins++;
      points += player.score;
      pots += player.pots.values.fold<int>(0, (sum, count) => sum + count);
      fouls += player.fouls;
      deductions += player.deductions;
      for (final event in match.effectiveEvents.where(
        (item) => item.actorId == playerId,
      )) {
        if (event.shotDurationMs != null && event.shotDurationMs! >= 0) {
          timedEvents.add((
            match.createdAt,
            event.createdAt,
            match.id,
            event.index,
            event.shotDurationMs!,
          ));
        }
      }
    }
    timedEvents.sort(_compareTimedEvents);
    final timing = _timingSummary(timedEvents.map((event) => event.$5));
    return TeamCenturyPersonalStatistics(
      matchesPlayed: played,
      teamWins: wins,
      pointsContributed: points,
      pots: pots,
      fouls: fouls,
      deductions: deductions,
      timedActions: timing.count,
      averageActionMs: timing.averageMs,
      medianActionMs: timing.medianMs,
      fastestActionMs: timing.fastestMs,
      longestActionMs: timing.longestMs,
      actionDurationHistoryMs: timing.historyMs,
    );
  }
}

int _compareTimedEvents(
  (DateTime, DateTime, String, int, int) left,
  (DateTime, DateTime, String, int, int) right,
) {
  final start = left.$1.compareTo(right.$1);
  if (start != 0) return start;
  final occurred = left.$2.compareTo(right.$2);
  if (occurred != 0) return occurred;
  final match = left.$3.compareTo(right.$3);
  if (match != 0) return match;
  return left.$4.compareTo(right.$4);
}

class _TimingSummary {
  const _TimingSummary({
    required this.count,
    required this.averageMs,
    required this.medianMs,
    required this.fastestMs,
    required this.longestMs,
    required this.historyMs,
  });

  final int count;
  final double? averageMs;
  final double? medianMs;
  final int? fastestMs;
  final int? longestMs;
  final List<int> historyMs;
}

_TimingSummary _timingSummary(Iterable<int> source) {
  final history = source.toList(growable: false);
  final ordered = [...history]..sort();
  final median = switch (ordered.length) {
    0 => null,
    final count when count.isOdd => ordered[count ~/ 2].toDouble(),
    final count => (ordered[count ~/ 2 - 1] + ordered[count ~/ 2]) / 2,
  };
  return _TimingSummary(
    count: history.length,
    averageMs: history.isEmpty
        ? null
        : history.fold<int>(0, (sum, value) => sum + value) / history.length,
    medianMs: median,
    fastestMs: ordered.firstOrNull,
    longestMs: ordered.lastOrNull,
    historyMs: List.unmodifiable(history),
  );
}

/// Scorer-entered Doubles event statistics. Timing values describe elapsed
/// time attached to recorded actions, not precision physical-shot timing.
class DoublesEventInsights {
  const DoublesEventInsights({
    required this.pots,
    required this.flukedPots,
    required this.safeties,
    required this.timedActionCount,
    required this.averageActionDurationMs,
    required this.medianActionDurationMs,
    required this.fastestActionDurationMs,
    required this.longestActionDurationMs,
    required this.actionDurationHistoryMs,
  });

  final int pots;
  final int flukedPots;
  final int safeties;
  final int timedActionCount;
  final double? averageActionDurationMs;
  final double? medianActionDurationMs;
  final int? fastestActionDurationMs;
  final int? longestActionDurationMs;
  final List<int> actionDurationHistoryMs;

  double? get flukeRate => pots == 0 ? null : flukedPots / pots;

  factory DoublesEventInsights.fromMatches(
    Iterable<DoublesMatchRecord> matches,
    String userId,
  ) {
    var pots = 0;
    var flukes = 0;
    var safeties = 0;
    final timedActions = <(DateTime, DateTime, String, int, int, int)>[];
    for (final match in matches) {
      final slot = match.players
          .where((player) => player.userId == userId)
          .map((player) => player.slot)
          .firstOrNull;
      if (slot == null) continue;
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
        if (event.shotDurationMs != null) {
          timedActions.add((
            match.startedAt,
            event.createdAt,
            match.id,
            event.frameNumber,
            event.eventIndex,
            event.shotDurationMs!,
          ));
        }
        switch (event.action) {
          case PotBall(:final isFluke):
            pots++;
            if (isFluke) flukes++;
          case PotMultipleReds(:final annotations):
            pots += annotations.length;
            flukes += annotations
                .where((annotation) => annotation == PotAnnotation.fluke)
                .length;
          case SafetyShot():
            safeties++;
          default:
            break;
        }
      }
    }
    timedActions.sort((a, b) {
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
    final sortedDurations = timedActions.map((item) => item.$6).toList()
      ..sort();
    final median = switch (sortedDurations.length) {
      0 => null,
      final count when count.isOdd => sortedDurations[count ~/ 2].toDouble(),
      final count =>
        (sortedDurations[count ~/ 2 - 1] + sortedDurations[count ~/ 2]) / 2,
    };
    return DoublesEventInsights(
      pots: pots,
      flukedPots: flukes,
      safeties: safeties,
      timedActionCount: timedActions.length,
      averageActionDurationMs: timedActions.isEmpty
          ? null
          : timedActions.fold<int>(0, (sum, item) => sum + item.$6) /
                timedActions.length,
      medianActionDurationMs: median,
      fastestActionDurationMs: sortedDurations.isEmpty
          ? null
          : sortedDurations.first,
      longestActionDurationMs: sortedDurations.isEmpty
          ? null
          : sortedDurations.last,
      actionDurationHistoryMs: List.unmodifiable(
        timedActions.map((item) => item.$6),
      ),
    );
  }
}

class PointsPersonalStatistics {
  const PointsPersonalStatistics({
    required this.matchesPlayed,
    required this.framesSettled,
    required this.pots,
    required this.flukedPots,
    required this.safeties,
    required this.snookersLaid,
    required this.fouls,
    required this.replayPointsDeducted,
    required this.timedShots,
    required this.averageShotMs,
    required this.medianShotMs,
    required this.fastestShotMs,
    required this.slowestShotMs,
    required this.timingTrendMs,
  });

  final int matchesPlayed;
  final int framesSettled;
  final int pots;
  final int flukedPots;
  final int safeties;
  final int snookersLaid;
  final int fouls;
  final int replayPointsDeducted;
  final int timedShots;
  final double? averageShotMs;
  final double? medianShotMs;
  final int? fastestShotMs;
  final int? slowestShotMs;
  final List<int> timingTrendMs;

  factory PointsPersonalStatistics.fromMatches(
    Iterable<PointsGameState> matches,
    String playerId,
  ) {
    var played = 0;
    var frames = 0;
    var pots = 0;
    var flukedPots = 0;
    var safeties = 0;
    var snookersLaid = 0;
    var fouls = 0;
    var replayDeductions = 0;
    final timedActions = <(DateTime, DateTime, int, String, int)>[];
    for (final match in matches.where(
      (item) =>
          item.matchEnded &&
          item.participants.any((participant) => participant.id == playerId),
    )) {
      played++;
      frames += match.settlement.history.length;
      final undone = {
        for (final event in match.events)
          if (event.isUndo) event.undoesEventId!,
      };
      for (final event in match.events) {
        if (event.isUndo || undone.contains(event.id)) continue;
        final action = event.action;
        if (event.playerId == playerId &&
            (action is PotBall || action is PotMultipleReds)) {
          pots += action is PotMultipleReds ? action.annotations.length : 1;
          if (action is PotBall && action.isFluke) flukedPots++;
          if (action is PotMultipleReds) {
            flukedPots += action.annotations
                .where((annotation) => annotation == PotAnnotation.fluke)
                .length;
          }
        }
        if (event.playerId == playerId && action is SafetyShot) {
          safeties++;
        }
        if (event.playerId == playerId && action is MarkSnookerLaid) {
          snookersLaid++;
        }
        if (event.details['foulOffenderId'] == playerId) fouls++;
        if (event.details['replayGiverForAttempt'] == playerId) {
          replayDeductions += event.details['replayPotPoints'] as int? ?? 0;
        }
        final duration = event.shotDurationMs;
        if (event.playerId == playerId && duration != null && duration >= 0) {
          timedActions.add((
            match.createdAt,
            event.createdAt,
            event.frameNumber,
            match.id,
            duration,
          ));
        }
      }
    }
    timedActions.sort((a, b) {
      final started = a.$1.compareTo(b.$1);
      if (started != 0) return started;
      final occurred = a.$2.compareTo(b.$2);
      if (occurred != 0) return occurred;
      final matchId = a.$4.compareTo(b.$4);
      if (matchId != 0) return matchId;
      return a.$3.compareTo(b.$3);
    });
    final durations = timedActions.map((entry) => entry.$5).toList();
    final sortedDurations = [...durations]..sort();
    final median = switch (sortedDurations.length) {
      0 => null,
      final count when count.isOdd => sortedDurations[count ~/ 2].toDouble(),
      final count =>
        (sortedDurations[count ~/ 2 - 1] + sortedDurations[count ~/ 2]) / 2,
    };
    return PointsPersonalStatistics(
      matchesPlayed: played,
      framesSettled: frames,
      pots: pots,
      flukedPots: flukedPots,
      safeties: safeties,
      snookersLaid: snookersLaid,
      fouls: fouls,
      replayPointsDeducted: replayDeductions,
      timedShots: durations.length,
      averageShotMs: durations.isEmpty
          ? null
          : durations.fold<int>(0, (sum, value) => sum + value) /
                durations.length,
      medianShotMs: median,
      fastestShotMs: sortedDurations.isEmpty ? null : sortedDurations.first,
      slowestShotMs: sortedDurations.isEmpty ? null : sortedDurations.last,
      timingTrendMs: List.unmodifiable(durations),
    );
  }
}

class ShootoutPersonalStatistics {
  const ShootoutPersonalStatistics({
    required this.snooker,
    required this.timeouts,
  });

  final PlayerStatistics snooker;
  final int timeouts;

  factory ShootoutPersonalStatistics.fromGames(
    Iterable<ShootoutGame> games,
    String identityKey,
  ) {
    final completed = games.where((game) => game.isComplete).toList();
    final snooker = PlayerStatistics.fromMatches([
      for (final game in completed)
        SnookerMatch(
          id: game.match.id,
          createdBy: game.match.createdBy,
          bestOf: game.match.bestOf,
          players: game.match.players,
          startedAt: game.match.startedAt,
          endedAt: game.match.endedAt ?? game.completedAt,
          state: game.match.state.copy(
            matchOver: true,
            matchWinner: game.resultWinnerSlot,
          ),
          events: game.match.events,
          frameIds: game.match.frameIds,
        ),
    ], identityKey);
    var timeouts = 0;
    for (final game in completed) {
      final slot = game.match.players
          .where((player) => player.identityKey == identityKey)
          .firstOrNull
          ?.slot;
      if (slot == null) continue;
      timeouts += game.match.events
          .where(
            (event) =>
                event.playerSlot == slot &&
                game.timeoutEventIds.contains(event.id) &&
                !event.isUndo,
          )
          .length;
    }
    return ShootoutPersonalStatistics(snooker: snooker, timeouts: timeouts);
  }
}
