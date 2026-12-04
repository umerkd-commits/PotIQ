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
  });

  final int matchesPlayed;
  final int matchesWon;
  final int framesWon;
  final int pointsScored;
  final int highestBreak;
  final int pots;
  final int fouls;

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
      for (final event in match.events) {
        if (event.isUndo ||
            undone.contains(event.id) ||
            event.playerSlot != slot) {
          continue;
        }
        if (event.action is PotBall) {
          pots += 1;
        } else if (event.action case PotMultipleReds(:final annotations)) {
          pots += annotations.length;
        }
        if (event.action is DeclareFoul) {
          fouls += 1;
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
