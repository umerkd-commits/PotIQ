import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';

enum DoublesMode { v1, v2 }

/// The scoring detail selected when a Doubles match is created.
/// Quick scoring keeps visit totals and the scorer-reported table state only.
enum DoublesScoringMethod { detailed, quick }

extension DoublesModeFacts on DoublesMode {
  String get label => switch (this) {
    DoublesMode.v1 => 'Doubles Snooker V1',
    DoublesMode.v2 => 'Doubles Snooker V2',
  };

  String get storageName => switch (this) {
    DoublesMode.v1 => 'doubles_v1',
    DoublesMode.v2 => 'doubles_v2',
  };

  String get databaseName => switch (this) {
    DoublesMode.v1 => 'snooker_doubles_v1',
    DoublesMode.v2 => 'snooker_doubles_v2',
  };
}

DoublesMode? doublesModeFromDatabase(String? value) {
  return switch (value) {
    'snooker_doubles_v1' => DoublesMode.v1,
    'snooker_doubles_v2' => DoublesMode.v2,
    _ => null,
  };
}

/// Slot 0 = A1, slot 1 = B1, slot 2 = A2, slot 3 = B2.
/// Team A is slots 0 and 2. Team B is slots 1 and 3.
/// Visits follow 0 → 1 → 2 → 3, which is A1 → B1 → A2 → B2.
class DoublesRotation {
  const DoublesRotation._();

  static const order = <int>[0, 1, 2, 3];

  static int teamOf(int slot) => slot.isEven ? 0 : 1;

  static int teammate(int slot) => (slot + 2) % 4;

  static String role(int slot) => switch (slot) {
    0 => 'A1',
    1 => 'B1',
    2 => 'A2',
    3 => 'B2',
    _ => 'Player',
  };

  static String teamName(int team) => team == 0 ? 'Team A' : 'Team B';

  static int next(int slot) {
    final index = order.indexOf(slot);
    return order[(index + 1) % order.length];
  }

  /// The next player in the fixed rotation who belongs to [team].
  static int nextOnTeam({required int after, required int team}) {
    var slot = after;
    for (var step = 0; step < order.length; step++) {
      slot = next(slot);
      if (teamOf(slot) == team) {
        return slot;
      }
    }
    throw StateError('The doubles rotation has no player for team $team.');
  }
}

class DoublesBreak {
  const DoublesBreak({
    required this.frameNumber,
    required this.playerSlot,
    required this.points,
  });

  final int frameNumber;
  final int playerSlot;
  final int points;
}

class DoublesFrameResult {
  const DoublesFrameResult({
    required this.frameNumber,
    required this.scores,
    required this.winnerTeam,
    required this.highestBreak,
    required this.endReason,
    required this.breakerSlot,
  });

  final int frameNumber;
  final List<int> scores;
  final int winnerTeam;
  final int highestBreak;
  final String endReason;
  final int breakerSlot;
}

class DoublesTableSnapshot {
  const DoublesTableSnapshot({
    required this.reds,
    required this.nextColourIndex,
    required this.coloursPhase,
    required this.awaitingColour,
    required this.respottedBlack,
    required this.blackOnTable,
    required this.striker,
    required this.visitStarter,
    required this.cueBallInHand,
    required this.touching,
    required this.freeBall,
    required this.nominated,
    required this.flukeArmed,
    required this.snookerInPlay,
  });

  final int reds;
  final int nextColourIndex;
  final bool coloursPhase;
  final bool awaitingColour;
  final bool respottedBlack;
  final bool blackOnTable;
  final int striker;
  final int visitStarter;
  final bool cueBallInHand;
  final SnookerBall? touching;
  final bool freeBall;
  final SnookerBall? nominated;
  final bool flukeArmed;
  final bool snookerInPlay;
}

class DoublesFrame {
  const DoublesFrame({
    required this.reds,
    required this.nextColourIndex,
    required this.coloursPhase,
    required this.awaitingColour,
    required this.respottedBlack,
    required this.blackOnTable,
    required this.striker,
    required this.visitStarter,
    required this.breaker,
    required this.scores,
    required this.contributions,
    required this.currentBreak,
    required this.frameHighestBreak,
    required this.cueBallInHand,
    required this.touching,
    required this.freeBall,
    required this.nominated,
    required this.flukeArmed,
    this.snookerInPlay = false,
    required this.pending,
    required this.frameOver,
    required this.frameWinner,
    required this.endReason,
    required this.replaceFrom,
    required this.offenderSlot,
  });

  factory DoublesFrame.opening({required int breaker}) {
    return DoublesFrame(
      reds: 15,
      nextColourIndex: 0,
      coloursPhase: false,
      awaitingColour: false,
      respottedBlack: false,
      blackOnTable: true,
      striker: breaker,
      visitStarter: breaker,
      breaker: breaker,
      scores: const [0, 0],
      contributions: const [0, 0, 0, 0],
      currentBreak: 0,
      frameHighestBreak: 0,
      cueBallInHand: true,
      touching: null,
      freeBall: false,
      nominated: null,
      flukeArmed: false,
      snookerInPlay: false,
      pending: RefereeDecision.none,
      frameOver: false,
      frameWinner: null,
      endReason: null,
      replaceFrom: null,
      offenderSlot: null,
    );
  }

  final int reds;
  final int nextColourIndex;
  final bool coloursPhase;
  final bool awaitingColour;
  final bool respottedBlack;
  final bool blackOnTable;
  final int striker;
  final int visitStarter;
  final int breaker;
  final List<int> scores;
  final List<int> contributions;
  final int currentBreak;
  final int frameHighestBreak;
  final bool cueBallInHand;
  final SnookerBall? touching;
  final bool freeBall;
  final SnookerBall? nominated;
  final bool flukeArmed;
  final bool snookerInPlay;
  final RefereeDecision pending;
  final bool frameOver;
  final int? frameWinner;
  final String? endReason;
  final DoublesTableSnapshot? replaceFrom;
  final int? offenderSlot;

  int get ballsRemaining {
    if (frameOver) {
      return 0;
    }
    if (respottedBlack) {
      return blackOnTable ? 1 : 0;
    }
    if (coloursPhase) {
      return colourSequence.length - nextColourIndex;
    }
    return reds + colourSequence.length;
  }

  DoublesFrame copy({
    int? reds,
    int? nextColourIndex,
    bool? coloursPhase,
    bool? awaitingColour,
    bool? respottedBlack,
    bool? blackOnTable,
    int? striker,
    int? visitStarter,
    int? breaker,
    List<int>? scores,
    List<int>? contributions,
    int? currentBreak,
    int? frameHighestBreak,
    bool? cueBallInHand,
    Object? touching = _keep,
    bool? freeBall,
    bool? flukeArmed,
    Object? nominated = _keep,
    bool? snookerInPlay,
    RefereeDecision? pending,
    bool? frameOver,
    Object? frameWinner = _keep,
    Object? endReason = _keep,
    Object? replaceFrom = _keep,
    Object? offenderSlot = _keep,
  }) {
    return DoublesFrame(
      reds: reds ?? this.reds,
      nextColourIndex: nextColourIndex ?? this.nextColourIndex,
      coloursPhase: coloursPhase ?? this.coloursPhase,
      awaitingColour: awaitingColour ?? this.awaitingColour,
      respottedBlack: respottedBlack ?? this.respottedBlack,
      blackOnTable: blackOnTable ?? this.blackOnTable,
      striker: striker ?? this.striker,
      visitStarter: visitStarter ?? this.visitStarter,
      breaker: breaker ?? this.breaker,
      scores: scores ?? this.scores,
      contributions: contributions ?? this.contributions,
      currentBreak: currentBreak ?? this.currentBreak,
      frameHighestBreak: frameHighestBreak ?? this.frameHighestBreak,
      cueBallInHand: cueBallInHand ?? this.cueBallInHand,
      touching: identical(touching, _keep)
          ? this.touching
          : touching as SnookerBall?,
      freeBall: freeBall ?? this.freeBall,
      flukeArmed: flukeArmed ?? this.flukeArmed,
      snookerInPlay: snookerInPlay ?? this.snookerInPlay,
      nominated: identical(nominated, _keep)
          ? this.nominated
          : nominated as SnookerBall?,
      pending: pending ?? this.pending,
      frameOver: frameOver ?? this.frameOver,
      frameWinner: identical(frameWinner, _keep)
          ? this.frameWinner
          : frameWinner as int?,
      endReason: identical(endReason, _keep)
          ? this.endReason
          : endReason as String?,
      replaceFrom: identical(replaceFrom, _keep)
          ? this.replaceFrom
          : replaceFrom as DoublesTableSnapshot?,
      offenderSlot: identical(offenderSlot, _keep)
          ? this.offenderSlot
          : offenderSlot as int?,
    );
  }

  DoublesTableSnapshot snapshot() {
    return DoublesTableSnapshot(
      reds: reds,
      nextColourIndex: nextColourIndex,
      coloursPhase: coloursPhase,
      awaitingColour: awaitingColour,
      respottedBlack: respottedBlack,
      blackOnTable: blackOnTable,
      striker: striker,
      visitStarter: visitStarter,
      cueBallInHand: cueBallInHand,
      touching: touching,
      freeBall: freeBall,
      nominated: nominated,
      flukeArmed: flukeArmed,
      snookerInPlay: snookerInPlay,
    );
  }
}

class DoublesMatch {
  const DoublesMatch({
    required this.mode,
    required this.bestOf,
    required this.frameNumber,
    required this.framesWon,
    required this.completedFrames,
    required this.frame,
    required this.breaks,
    required this.contributions,
    required this.highestBreaks,
    required this.lastBreak,
    required this.lastBreakPlayer,
    required this.matchOver,
    required this.matchWinner,
  });

  factory DoublesMatch.start({required DoublesMode mode, required int bestOf}) {
    if (!_allowedLengths.contains(bestOf)) {
      throw ArgumentError('Doubles best of must be 1, 3, 5, 7, 9, 11, or 13.');
    }
    return DoublesMatch(
      mode: mode,
      bestOf: bestOf,
      frameNumber: 1,
      framesWon: const [0, 0],
      completedFrames: const [],
      frame: DoublesFrame.opening(breaker: 0),
      breaks: const [],
      contributions: const [0, 0, 0, 0],
      highestBreaks: const [0, 0, 0, 0],
      lastBreak: null,
      lastBreakPlayer: null,
      matchOver: false,
      matchWinner: null,
    );
  }

  static const _allowedLengths = {1, 3, 5, 7, 9, 11, 13};

  final DoublesMode mode;
  final int bestOf;
  final int frameNumber;
  final List<int> framesWon;
  final List<DoublesFrameResult> completedFrames;
  final DoublesFrame frame;
  final List<DoublesBreak> breaks;
  final List<int> contributions;
  final List<int> highestBreaks;
  final int? lastBreak;
  final int? lastBreakPlayer;
  final bool matchOver;
  final int? matchWinner;

  int get framesNeeded => bestOf ~/ 2 + 1;

  int highestFor(int slot) {
    final closed = highestBreaks[slot];
    if (frame.striker == slot && frame.currentBreak > closed) {
      return frame.currentBreak;
    }
    return closed;
  }

  DoublesMatch copy({
    DoublesMode? mode,
    int? bestOf,
    int? frameNumber,
    List<int>? framesWon,
    List<DoublesFrameResult>? completedFrames,
    DoublesFrame? frame,
    List<DoublesBreak>? breaks,
    List<int>? contributions,
    List<int>? highestBreaks,
    Object? lastBreak = _keep,
    Object? lastBreakPlayer = _keep,
    bool? matchOver,
    Object? matchWinner = _keep,
  }) {
    return DoublesMatch(
      mode: mode ?? this.mode,
      bestOf: bestOf ?? this.bestOf,
      frameNumber: frameNumber ?? this.frameNumber,
      framesWon: framesWon ?? this.framesWon,
      completedFrames: completedFrames ?? this.completedFrames,
      frame: frame ?? this.frame,
      breaks: breaks ?? this.breaks,
      contributions: contributions ?? this.contributions,
      highestBreaks: highestBreaks ?? this.highestBreaks,
      lastBreak: identical(lastBreak, _keep)
          ? this.lastBreak
          : lastBreak as int?,
      lastBreakPlayer: identical(lastBreakPlayer, _keep)
          ? this.lastBreakPlayer
          : lastBreakPlayer as int?,
      matchOver: matchOver ?? this.matchOver,
      matchWinner: identical(matchWinner, _keep)
          ? this.matchWinner
          : matchWinner as int?,
    );
  }
}

const _keep = Object();

sealed class DoublesApplyResult {
  const DoublesApplyResult();
}

class DoublesApplyOk extends DoublesApplyResult {
  const DoublesApplyOk(this.state);

  final DoublesMatch state;
}

class DoublesApplyRejected extends DoublesApplyResult {
  const DoublesApplyRejected(this.reason);

  final String reason;
}
