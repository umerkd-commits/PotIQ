import '../../snooker/domain/snooker_actions.dart';
import '../data/doubles_records.dart';
import 'doubles_state.dart';

/// Statistics for one doubles mode. These numbers are not an Elo rating.
class DoublesStatistics {
  const DoublesStatistics({
    required this.matchesPlayed,
    required this.matchesWon,
    required this.framesWon,
    required this.pointsScored,
    required this.highestBreak,
    required this.pots,
    required this.fouls,
    required this.snookersLaid,
    required this.timesSnookered,
    required this.escapeAttempts,
    required this.successfulEscapes,
    required this.failedEscapes,
  });

  final int matchesPlayed;
  final int matchesWon;
  final int framesWon;
  final int pointsScored;
  final int highestBreak;
  final int pots;
  final int fouls;
  final int snookersLaid;
  final int timesSnookered;
  final int escapeAttempts;
  final int successfulEscapes;
  final int failedEscapes;

  static DoublesStatistics fromMatches(
    List<DoublesMatchRecord> matches,
    String userId,
  ) {
    var played = 0;
    var won = 0;
    var frames = 0;
    var points = 0;
    var highest = 0;
    var pots = 0;
    var fouls = 0;
    var snookersLaid = 0;
    var timesSnookered = 0;
    var escapeAttempts = 0;
    var successfulEscapes = 0;
    var failedEscapes = 0;
    for (final match in matches) {
      final slot = _slot(match, userId);
      if (slot == null) {
        continue;
      }
      final team = DoublesRotation.teamOf(slot);
      played += 1;
      if (match.state.matchWinner == team) {
        won += 1;
      }
      frames += match.state.framesWon[team];
      points += match.state.contributions[slot];
      if (match.state.highestFor(slot) > highest) {
        highest = match.state.highestFor(slot);
      }
      final undone = {
        for (final event in match.events)
          if (event.undoesEventId != null) event.undoesEventId!,
      };
      final snookeredBefore = <String, bool>{};
      var replayState = DoublesMatch.start(
        mode: match.mode,
        bestOf: match.bestOf,
      );
      for (final replayEvent in match.events) {
        if (replayEvent.isUndo || undone.contains(replayEvent.id)) continue;
        snookeredBefore[replayEvent.id] = replayState.frame.snookerInPlay;
        final replay = DoublesBook.apply(replayState, replayEvent.action);
        if (replay is DoublesApplyOk) replayState = replay.state;
      }
      for (final event in match.events) {
        if (event.isUndo || undone.contains(event.id)) {
          continue;
        }
        if (event.action is MarkSnookerLaid) {
          if (event.playerSlot == slot) snookersLaid += 1;
          if (event.playerSlot != null &&
              DoublesRotation.next(event.playerSlot!) == slot) {
            timesSnookered += 1;
          }
          continue;
        }
        if (event.playerSlot != slot) continue;
        if (event.action is PotBall) {
          if (snookeredBefore[event.id] == true) {
            escapeAttempts += 1;
            successfulEscapes += 1;
          }
          pots += 1;
        } else if (event.action case PotMultipleReds(:final annotations)) {
          if (snookeredBefore[event.id] == true) {
            escapeAttempts += 1;
            successfulEscapes += 1;
          }
          pots += annotations.length;
        }
        if (event.action is DeclareFoul) {
          fouls += 1;
          if ((event.action as DeclareFoul).escapeAttempt) {
            escapeAttempts += 1;
            failedEscapes += 1;
          }
        } else if (event.action case RecordEscapeAttempt(:final successful)) {
          escapeAttempts += 1;
          if (successful) {
            successfulEscapes += 1;
          } else {
            failedEscapes += 1;
          }
        }
      }
    }
    return DoublesStatistics(
      matchesPlayed: played,
      matchesWon: won,
      framesWon: frames,
      pointsScored: points,
      highestBreak: highest,
      pots: pots,
      fouls: fouls,
      snookersLaid: snookersLaid,
      timesSnookered: timesSnookered,
      escapeAttempts: escapeAttempts,
      successfulEscapes: successfulEscapes,
      failedEscapes: failedEscapes,
    );
  }

  static int? _slot(DoublesMatchRecord match, String userId) {
    for (final player in match.players) {
      if (player.userId == userId) {
        return player.slot;
      }
    }
    return null;
  }
}
