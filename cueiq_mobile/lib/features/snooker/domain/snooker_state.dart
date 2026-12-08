import 'snooker_actions.dart';
import 'snooker_ball.dart';

class ClosedBreak {
  const ClosedBreak({
    required this.frameNumber,
    required this.playerSlot,
    required this.points,
  });

  final int frameNumber;
  final int playerSlot;
  final int points;
}

class FrameResult {
  const FrameResult({
    required this.frameNumber,
    required this.scores,
    required this.winnerSlot,
    required this.highestBreak,
    required this.endReason,
    required this.breakerSlot,
  });

  final int frameNumber;
  final List<int> scores;
  final int winnerSlot;
  final int highestBreak;
  final String endReason;
  final int breakerSlot;
}

class TableSnapshot {
  const TableSnapshot({
    required this.reds,
    required this.nextColourIndex,
    required this.coloursPhase,
    required this.awaitingColour,
    required this.respottedBlack,
    required this.blackOnTable,
    required this.striker,
    required this.cueBallInHand,
    required this.touching,
    required this.freeBall,
    required this.nominated,
    required this.flukeArmed,
    this.snookerInPlay = false,
  });

  final int reds;
  final int nextColourIndex;
  final bool coloursPhase;
  final bool awaitingColour;
  final bool respottedBlack;
  final bool blackOnTable;
  final int striker;
  final bool cueBallInHand;
  final SnookerBall? touching;
  final bool freeBall;
  final SnookerBall? nominated;
  final bool flukeArmed;
  final bool snookerInPlay;
}

class FrameState {
  const FrameState({
    required this.reds,
    required this.nextColourIndex,
    required this.coloursPhase,
    required this.awaitingColour,
    required this.respottedBlack,
    required this.blackOnTable,
    required this.striker,
    required this.breaker,
    required this.scores,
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

  factory FrameState.opening({required int breaker}) {
    return FrameState(
      reds: 15,
      nextColourIndex: 0,
      coloursPhase: false,
      awaitingColour: false,
      respottedBlack: false,
      blackOnTable: true,
      striker: breaker,
      breaker: breaker,
      scores: const [0, 0],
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
  final int breaker;
  final List<int> scores;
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
  final TableSnapshot? replaceFrom;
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

  FrameState copy({
    int? reds,
    int? nextColourIndex,
    bool? coloursPhase,
    bool? awaitingColour,
    bool? respottedBlack,
    bool? blackOnTable,
    int? striker,
    int? breaker,
    List<int>? scores,
    int? currentBreak,
    int? frameHighestBreak,
    bool? cueBallInHand,
    Object? touching = _keep,
    bool? freeBall,
    bool? flukeArmed,
    bool? snookerInPlay,
    Object? nominated = _keep,
    RefereeDecision? pending,
    bool? frameOver,
    Object? frameWinner = _keep,
    Object? endReason = _keep,
    Object? replaceFrom = _keep,
    Object? offenderSlot = _keep,
  }) {
    return FrameState(
      reds: reds ?? this.reds,
      nextColourIndex: nextColourIndex ?? this.nextColourIndex,
      coloursPhase: coloursPhase ?? this.coloursPhase,
      awaitingColour: awaitingColour ?? this.awaitingColour,
      respottedBlack: respottedBlack ?? this.respottedBlack,
      blackOnTable: blackOnTable ?? this.blackOnTable,
      striker: striker ?? this.striker,
      breaker: breaker ?? this.breaker,
      scores: scores ?? this.scores,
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
          : replaceFrom as TableSnapshot?,
      offenderSlot: identical(offenderSlot, _keep)
          ? this.offenderSlot
          : offenderSlot as int?,
    );
  }

  TableSnapshot snapshot() {
    return TableSnapshot(
      reds: reds,
      nextColourIndex: nextColourIndex,
      coloursPhase: coloursPhase,
      awaitingColour: awaitingColour,
      respottedBlack: respottedBlack,
      blackOnTable: blackOnTable,
      striker: striker,
      cueBallInHand: cueBallInHand,
      touching: touching,
      freeBall: freeBall,
      nominated: nominated,
      flukeArmed: flukeArmed,
      snookerInPlay: snookerInPlay,
    );
  }
}

class MatchState {
  const MatchState({
    required this.bestOf,
    required this.frameNumber,
    required this.framesWon,
    required this.completedFrames,
    required this.frame,
    required this.breaks,
    required this.lastBreak,
    required this.lastBreakPlayer,
    required this.matchOver,
    required this.matchWinner,
    this.quickScoring = false,
  });

  factory MatchState.start(int bestOf) {
    return MatchState(
      bestOf: bestOf,
      frameNumber: 1,
      framesWon: const [0, 0],
      completedFrames: const [],
      frame: FrameState.opening(breaker: 0),
      breaks: const [],
      lastBreak: null,
      lastBreakPlayer: null,
      matchOver: false,
      matchWinner: null,
      quickScoring: false,
    );
  }

  final int bestOf;
  final int frameNumber;
  final List<int> framesWon;
  final List<FrameResult> completedFrames;
  final FrameState frame;
  final List<ClosedBreak> breaks;
  final int? lastBreak;
  final int? lastBreakPlayer;
  final bool matchOver;
  final int? matchWinner;
  final bool quickScoring;

  int get framesNeeded => bestOf ~/ 2 + 1;

  int get highestBreak {
    var highest = frame.currentBreak;
    for (final entry in breaks) {
      if (entry.points > highest) {
        highest = entry.points;
      }
    }
    return highest;
  }

  double? get averageBreak {
    if (breaks.isEmpty) {
      return null;
    }
    final total = breaks.fold<int>(0, (sum, entry) => sum + entry.points);
    return total / breaks.length;
  }

  MatchState copy({
    int? bestOf,
    int? frameNumber,
    List<int>? framesWon,
    List<FrameResult>? completedFrames,
    FrameState? frame,
    List<ClosedBreak>? breaks,
    Object? lastBreak = _keep,
    Object? lastBreakPlayer = _keep,
    bool? matchOver,
    Object? matchWinner = _keep,
    bool? quickScoring,
  }) {
    return MatchState(
      bestOf: bestOf ?? this.bestOf,
      frameNumber: frameNumber ?? this.frameNumber,
      framesWon: framesWon ?? this.framesWon,
      completedFrames: completedFrames ?? this.completedFrames,
      frame: frame ?? this.frame,
      breaks: breaks ?? this.breaks,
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
      quickScoring: quickScoring ?? this.quickScoring,
    );
  }
}

const _keep = Object();

sealed class ApplyResult {
  const ApplyResult();
}

class ApplyOk extends ApplyResult {
  const ApplyOk(this.state);

  final MatchState state;
}

class ApplyRejected extends ApplyResult {
  const ApplyRejected(this.reason);

  final String reason;
}
