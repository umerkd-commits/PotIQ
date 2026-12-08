import 'snooker_actions.dart';
import 'snooker_ball.dart';
import 'snooker_state.dart';

/// Standard snooker scoring from the WPBSA rules.
///
/// The scorer declares what happened on the table. This engine calculates
/// points, the ball on, re-spots, turn changes, and frame results. A free ball
/// is awarded only when the scorer confirms the referee's call.
class SnookerEngine {
  const SnookerEngine._();

  static ApplyResult apply(MatchState match, SnookerAction action) {
    if (match.matchOver && action is! ConcedeFrame) {
      return const ApplyRejected('This match is already complete.');
    }
    if (action is ConcedeFrame) {
      return _concede(match, action);
    }
    if (action is SetQuickScoring) {
      if (match.frame.frameOver) {
        return const ApplyRejected('This frame is already complete.');
      }
      return ApplyOk(
        match.copy(
          quickScoring: action.enabled,
          frame: match.frame.copy(flukeArmed: false),
        ),
      );
    }
    if (action is QuickAddPoints) {
      if (!match.quickScoring) {
        return const ApplyRejected(
          'Enable Quick Scoring for this match first.',
        );
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const ApplyRejected(
          'This frame is not accepting Quick Scoring.',
        );
      }
      if (action.side < 0 || action.side > 1 || action.points <= 0) {
        return const ApplyRejected(
          'Select a player and enter points above zero.',
        );
      }
      return ApplyOk(
        match.copy(
          frame: match.frame.copy(
            scores: [
              match.frame.scores[0] + (action.side == 0 ? action.points : 0),
              match.frame.scores[1] + (action.side == 1 ? action.points : 0),
            ],
            flukeArmed: false,
          ),
        ),
      );
    }
    if (action is QuickFoul) {
      if (!match.quickScoring) {
        return const ApplyRejected(
          'Enable Quick Scoring for this match first.',
        );
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const ApplyRejected(
          'This frame is not accepting Quick Scoring.',
        );
      }
      if (action.offenderSide < 0 ||
          action.offenderSide > 1 ||
          action.points < 4 ||
          action.points > 7) {
        return const ApplyRejected(
          'A Quick Scoring foul must be from 4 to 7 points.',
        );
      }
      final awardedSide = 1 - action.offenderSide;
      return ApplyOk(
        match.copy(
          frame: match.frame.copy(
            scores: [
              match.frame.scores[0] + (awardedSide == 0 ? action.points : 0),
              match.frame.scores[1] + (awardedSide == 1 ? action.points : 0),
            ],
            flukeArmed: false,
          ),
        ),
      );
    }
    if (action is EndQuickFrame) {
      if (!match.quickScoring) {
        return const ApplyRejected(
          'Enable Quick Scoring for this match first.',
        );
      }
      if (action.winnerSide < 0 || action.winnerSide > 1) {
        return const ApplyRejected('Choose a valid frame winner.');
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const ApplyRejected('This frame cannot be ended right now.');
      }
      return ApplyOk(
        _completeFrame(
          match,
          match.frame.copy(currentBreak: 0),
          winner: action.winnerSide,
          reason: 'Quick Scoring result',
        ),
      );
    }
    if (action is SetFlukeMarker) {
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const ApplyRejected(
          'Resolve the current frame decision before marking a fluke.',
        );
      }
      return ApplyOk(
        match.copy(frame: match.frame.copy(flukeArmed: action.enabled)),
      );
    }
    if (action is MarkBreakOff) {
      return ApplyOk(match);
    }
    if (action is MarkSnookerLaid) {
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none ||
          match.frame.snookerInPlay) {
        return const ApplyRejected(
          'Resolve the current snooker before recording another one.',
        );
      }
      return _plainVisitEnd(match, snookerLaid: true);
    }
    if (action is RecordEscapeAttempt) {
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none ||
          !match.frame.snookerInPlay) {
        return const ApplyRejected(
          'There is no active snooker to escape from.',
        );
      }
      if (!action.successful) {
        // A failed escape is represented by DeclareFoul so its penalty and
        // the scorer's referee decisions are recorded exactly once.
        return const ApplyRejected(
          'Record a failed escape through the foul decision.',
        );
      }
      // A successful escape with no pot ends the visit. If a legal ball was
      // potted, the normal pot action already clears the snooker and keeps
      // the striker at the table.
      return _plainVisitEnd(
        match.copy(frame: match.frame.copy(snookerInPlay: false)),
      );
    }
    if (action is RecordQuickVisit) {
      return _recordQuickVisit(match, action);
    }
    if (match.frame.flukeArmed &&
        action is! PotBall &&
        action is! PotMultipleReds) {
      match = match.copy(frame: match.frame.copy(flukeArmed: false));
    }
    final pending = match.frame.pending;
    if (pending != RefereeDecision.none && !_resolves(pending, action)) {
      return const ApplyRejected(
        'Resolve the referee decision before the next shot.',
      );
    }
    if (match.frame.frameOver) {
      return const ApplyRejected('This frame is already complete.');
    }
    return switch (action) {
      PotBall() => _pot(match, action),
      PotMultipleReds() => _potMultipleReds(match, action),
      SetFlukeMarker() => ApplyOk(match),
      MarkBreakOff() => ApplyOk(match),
      MarkSnookerLaid() => ApplyOk(match),
      RecordEscapeAttempt() => ApplyOk(match),
      RecordQuickVisit() => _recordQuickVisit(match, action),
      SetQuickScoring() ||
      QuickAddPoints() ||
      QuickFoul() ||
      EndQuickFrame() => const ApplyRejected('Invalid Quick Scoring action.'),
      SafetyShot() => _plainVisitEnd(match),
      MissedPot() => _plainVisitEnd(match),
      DeclareFoul() => _foul(match, action),
      ResolveMiss() => _resolveMiss(match, action),
      DecideFreeBall() => _decideFreeBall(match, action),
      NominateFreeBall() => _nominate(match, action),
      DeclareTouchingBall() => _touching(match, action),
      AccidentalMovement() => _accidental(match, action),
      DeclareStalemate() => _stalemate(match),
      ChooseRespottedStriker() => _chooseStriker(match, action),
      ConcedeFrame action => _concede(match, action),
    };
  }

  static bool _resolves(RefereeDecision pending, SnookerAction action) {
    return switch (pending) {
      RefereeDecision.missResolution => action is ResolveMiss,
      RefereeDecision.freeBall => action is DecideFreeBall,
      RefereeDecision.nominateFreeBall => action is NominateFreeBall,
      RefereeDecision.respottedStriker => action is ChooseRespottedStriker,
      RefereeDecision.none => false,
    };
  }

  static int foulPenalty({
    required int ballOnValue,
    required List<int> involved,
  }) {
    var penalty = ballOnValue < 4 ? 4 : ballOnValue;
    for (final value in involved) {
      if (value > penalty) {
        penalty = value;
      }
    }
    if (penalty > 7) {
      return 7;
    }
    return penalty;
  }

  static int ballOnValue(FrameState frame) {
    final ball = actualBallOn(frame);
    // After a red, any colour may be chosen. Until the scorer names the ball
    // involved, the minimum foul of 4 applies.
    if (ball == null) {
      return 4;
    }
    return ball.points;
  }

  /// The specific ball on, or null when any colour may be chosen.
  static SnookerBall? actualBallOn(FrameState frame) {
    if (frame.respottedBlack) {
      return SnookerBall.black;
    }
    if (frame.coloursPhase) {
      return colourSequence[frame.nextColourIndex];
    }
    if (frame.awaitingColour) {
      return null;
    }
    return SnookerBall.red;
  }

  static String ballOnLabel(FrameState frame) {
    if (frame.frameOver) {
      return 'Frame complete';
    }
    if (frame.freeBall && frame.nominated != null) {
      final on = actualBallOn(frame);
      final value = on?.label ?? 'a colour';
      return 'Free ball ${frame.nominated!.label} (value of $value)';
    }
    if (frame.respottedBlack) {
      return 'Re-spotted black';
    }
    if (frame.coloursPhase) {
      return colourSequence[frame.nextColourIndex].label;
    }
    if (frame.awaitingColour) {
      return 'Any colour';
    }
    return 'Red';
  }

  /// Whether the scorer's main pot button can accept [ball] in this state.
  static bool canPot(FrameState frame, SnookerBall ball) {
    if (frame.frameOver || frame.pending != RefereeDecision.none) {
      return false;
    }
    if (!frame.freeBall) {
      return _legalPotError(frame, ball) == null;
    }
    final nominated = frame.nominated;
    if (nominated == null) {
      return false;
    }
    final on = actualBallOn(frame);
    return ball == nominated || (on != null && ball == on && ball != nominated);
  }

  static int pointsRemaining(FrameState frame) {
    if (frame.frameOver || !frame.blackOnTable && frame.respottedBlack) {
      return 0;
    }
    if (frame.respottedBlack) {
      return SnookerBall.black.points;
    }
    if (frame.coloursPhase) {
      var total = 0;
      for (
        var index = frame.nextColourIndex;
        index < colourSequence.length;
        index++
      ) {
        total += colourSequence[index].points;
      }
      return total;
    }
    const finalColours = 27;
    if (frame.awaitingColour) {
      return SnookerBall.black.points + frame.reds * 8 + finalColours;
    }
    return frame.reds * 8 + finalColours;
  }

  static ApplyResult _pot(MatchState match, PotBall action) {
    final frame = match.frame;
    if (frame.freeBall) {
      return _potFreeBall(match, action);
    }
    if (action.alsoPottedBallOn) {
      return const ApplyRejected(
        'Potting both balls only applies to a free-ball shot.',
      );
    }
    final error = _legalPotError(frame, action.ball);
    if (error != null) {
      return ApplyRejected(error);
    }
    final scored = _addPoints(frame, frame.striker, action.ball.points);
    final updated = _afterLegalPot(scored, action.ball);
    return ApplyOk(_maybeFinishAfterPot(match, updated, action.ball));
  }

  static ApplyResult _recordQuickVisit(
    MatchState match,
    RecordQuickVisit action,
  ) {
    if (action.pottedBall != null) {
      return const ApplyRejected(
        'Single-pot quick scoring is available in Doubles Alternate Shot only.',
      );
    }
    final frame = match.frame;
    if (frame.frameOver || frame.pending != RefereeDecision.none) {
      return const ApplyRejected('Resolve the current frame decision first.');
    }
    if (frame.freeBall || frame.respottedBlack || frame.cueBallInHand) {
      return const ApplyRejected(
        'Use detailed scoring for this referee-dependent table state.',
      );
    }
    if (action.points < 0 || action.points > 155) {
      return const ApplyRejected('A quick visit must be from 0 to 155 points.');
    }
    switch (action.tableState) {
      case QuickVisitTableState.redsRemain:
        if (action.redsRemaining == null ||
            action.redsRemaining! < 1 ||
            action.redsRemaining! > frame.reds ||
            frame.coloursPhase) {
          return const ApplyRejected('Enter the actual reds remaining (1–15).');
        }
        break;
      case QuickVisitTableState.redsAwaitColour:
        return const ApplyRejected(
          'This table state is only supported by Doubles Alternate Shot Quick scoring.',
        );
      case QuickVisitTableState.anyColour:
        if (action.redsRemaining != 0 || frame.coloursPhase) {
          return const ApplyRejected(
            'Any-colour state requires zero reds before the colour clearance.',
          );
        }
        break;
      case QuickVisitTableState.colourClearance:
        if (action.redsRemaining != 0 ||
            action.nextColourIndex == null ||
            action.nextColourIndex! < 0 ||
            action.nextColourIndex! >= colourSequence.length) {
          return const ApplyRejected(
            'Select the next colour in the actual clearance sequence.',
          );
        }
        break;
    }

    var scored = _addPoints(frame, frame.striker, action.points);
    scored = switch (action.tableState) {
      QuickVisitTableState.redsRemain => scored.copy(
        reds: action.redsRemaining!,
        awaitingColour: false,
        coloursPhase: false,
      ),
      QuickVisitTableState.redsAwaitColour => scored,
      QuickVisitTableState.anyColour => scored.copy(
        reds: 0,
        awaitingColour: true,
        coloursPhase: false,
      ),
      QuickVisitTableState.colourClearance => scored.copy(
        reds: 0,
        awaitingColour: false,
        coloursPhase: true,
        nextColourIndex: action.nextColourIndex!,
      ),
    };
    final closed = _closeBreak(match, scored);
    return ApplyOk(
      closed.copy(
        frame: closed.frame.copy(
          striker: 1 - frame.striker,
          cueBallInHand: false,
          touching: null,
          freeBall: false,
          nominated: null,
          flukeArmed: false,
        ),
      ),
    );
  }

  static ApplyResult _potMultipleReds(
    MatchState match,
    PotMultipleReds action,
  ) {
    final frame = match.frame;
    final count = action.annotations.length;
    if (frame.freeBall ||
        frame.respottedBlack ||
        frame.coloursPhase ||
        frame.awaitingColour) {
      return const ApplyRejected(
        'Multiple reds can only be recorded when a red is on.',
      );
    }
    if (count < 2) {
      return const ApplyRejected('Select at least two reds for one shot.');
    }
    if (count > frame.reds) {
      return const ApplyRejected('The shot cannot pot more reds than remain.');
    }
    final scored = _addPoints(frame, frame.striker, count);
    return ApplyOk(
      match.copy(
        frame: scored.copy(
          reds: frame.reds - count,
          awaitingColour: true,
          snookerInPlay: false,
          cueBallInHand: false,
          touching: null,
          flukeArmed: false,
        ),
      ),
    );
  }

  static String? _legalPotError(FrameState frame, SnookerBall ball) {
    if (frame.respottedBlack) {
      if (ball != SnookerBall.black) {
        return 'Only the re-spotted black is on.';
      }
      return null;
    }
    if (frame.coloursPhase) {
      final on = colourSequence[frame.nextColourIndex];
      if (ball != on) {
        return 'The ball on is ${on.label}.';
      }
      return null;
    }
    if (frame.awaitingColour) {
      if (!ball.isColour) {
        return 'A colour is on.';
      }
      return null;
    }
    if (ball != SnookerBall.red) {
      return 'A red is on.';
    }
    if (frame.reds == 0) {
      return 'There are no reds left.';
    }
    return null;
  }

  static FrameState _afterLegalPot(FrameState frame, SnookerBall ball) {
    var next = frame.copy(
      cueBallInHand: false,
      touching: null,
      flukeArmed: false,
      snookerInPlay: false,
    );
    if (next.respottedBlack) {
      return next.copy(blackOnTable: false);
    }
    if (next.coloursPhase) {
      if (ball == SnookerBall.black) {
        return next.copy(
          blackOnTable: false,
          nextColourIndex: colourSequence.length,
        );
      }
      return next.copy(nextColourIndex: next.nextColourIndex + 1);
    }
    if (ball == SnookerBall.red) {
      return next.copy(reds: next.reds - 1, awaitingColour: true);
    }
    next = next.copy(awaitingColour: false);
    if (next.reds == 0) {
      return next.copy(coloursPhase: true, nextColourIndex: 0);
    }
    return next;
  }

  static ApplyResult _potFreeBall(MatchState match, PotBall action) {
    final frame = match.frame;
    final nominated = frame.nominated;
    final on = actualBallOn(frame);
    if (nominated == null) {
      return const ApplyRejected('Nominate the free ball first.');
    }
    final pottedNominated = action.ball == nominated || action.alsoPottedBallOn;
    final pottedOn =
        action.alsoPottedBallOn ||
        (on != null && action.ball == on && action.ball != nominated);
    if (on == null && action.ball != nominated) {
      return const ApplyRejected('Pot the nominated free ball.');
    }
    if (!pottedNominated && !pottedOn) {
      return ApplyRejected('Pot ${nominated.label} or the ball on.');
    }
    final points = on?.points ?? nominated.points;
    var scored = _addPoints(frame, frame.striker, points);
    scored = scored.copy(
      freeBall: false,
      nominated: null,
      cueBallInHand: false,
      touching: null,
      flukeArmed: false,
      snookerInPlay: false,
    );
    if (pottedOn && on == SnookerBall.red) {
      scored = scored.copy(reds: scored.reds - 1, awaitingColour: true);
    } else if (pottedOn && on != null && on.isColour && frame.coloursPhase) {
      scored = _afterLegalPot(scored.copy(freeBall: false), on);
    } else if (pottedOn && on != null && on.isColour && frame.respottedBlack) {
      scored = scored.copy(blackOnTable: false);
    } else if (pottedNominated && on == SnookerBall.red) {
      scored = scored.copy(awaitingColour: true);
    } else if (pottedNominated && on == null) {
      scored = scored.copy(awaitingColour: false);
      if (scored.reds == 0) {
        scored = scored.copy(coloursPhase: true, nextColourIndex: 0);
      }
    } else if (pottedNominated && frame.coloursPhase) {
      // The free ball stands in for the colour on and is re-spotted.
      // The colour on stays until it is the ball that was potted.
    }
    return ApplyOk(_maybeFinishAfterPot(match, scored, on ?? nominated));
  }

  static MatchState _maybeFinishAfterPot(
    MatchState match,
    FrameState frame,
    SnookerBall ball,
  ) {
    final blackFinished =
        (frame.respottedBlack && !frame.blackOnTable) ||
        (ball == SnookerBall.black &&
            frame.coloursPhase &&
            !frame.blackOnTable);
    if (!blackFinished) {
      return match.copy(frame: frame);
    }
    if (frame.scores[0] == frame.scores[1]) {
      final respotted = frame.copy(
        respottedBlack: true,
        coloursPhase: false,
        blackOnTable: true,
        nextColourIndex: colourSequence.length - 1,
        cueBallInHand: true,
        pending: RefereeDecision.respottedStriker,
        currentBreak: frame.currentBreak,
      );
      return match.copy(frame: respotted);
    }
    return _completeFrame(
      match,
      frame,
      winner: frame.scores[0] > frame.scores[1] ? 0 : 1,
      reason: 'Black potted',
    );
  }

  static ApplyResult _plainVisitEnd(
    MatchState match, {
    bool snookerLaid = false,
  }) {
    final closed = _closeBreak(match, match.frame);
    final frame = closed.frame.copy(
      striker: 1 - closed.frame.striker,
      cueBallInHand: false,
      touching: null,
      freeBall: false,
      nominated: null,
      flukeArmed: false,
      snookerInPlay: snookerLaid || closed.frame.snookerInPlay,
      // The next player is on a red after a missed/safety colour while reds
      // remain. After the final red, any colour stays on for the clearance.
      awaitingColour: closed.frame.awaitingColour && closed.frame.reds == 0,
    );
    return ApplyOk(closed.copy(frame: frame));
  }

  static ApplyResult _foul(MatchState match, DeclareFoul action) {
    if (action.escapeAttempt && !match.frame.snookerInPlay) {
      return const ApplyRejected('A failed escape requires an active snooker.');
    }
    if (action.kind == FoulKind.wrongBall && action.ballInvolved == null) {
      return const ApplyRejected('Select the ball that was played.');
    }
    if (action.kind == FoulKind.playedOutOfTurn && action.andMiss) {
      return const ApplyRejected(
        'Foul and a miss does not apply to a shot played out of turn.',
      );
    }
    final before = match.frame.snapshot();
    final striker = match.frame.striker;
    final outOfTurn = action.kind == FoulKind.playedOutOfTurn;
    final offender = outOfTurn ? 1 - striker : striker;
    final receiver = 1 - offender;
    final involved = <int>[
      if (action.ballInvolved != null) action.ballInvolved!.points,
      for (final ball in action.objectBallsOff) ball.points,
      for (final ball in action.ballsPotted) ball.points,
    ];
    final calculatedPenalty = foulPenalty(
      ballOnValue: ballOnValue(match.frame),
      involved: involved,
    );
    if (action.automaticPenalty != null &&
        action.automaticPenalty != calculatedPenalty) {
      return const ApplyRejected(
        'The recorded automatic foul value does not match the incident.',
      );
    }
    final penalty = action.confirmedPenalty ?? calculatedPenalty;
    if (penalty < 4 || penalty > 7) {
      return const ApplyRejected('A confirmed foul value must be from 4 to 7.');
    }
    var frame = _addPoints(
      match.frame,
      receiver,
      penalty,
      countsAsBreak: false,
    );
    frame = _ballsLeaving(frame, [
      ...action.objectBallsOff,
      ...action.ballsPotted,
    ]);
    final cueOff =
        action.cueBallOff ||
        action.kind == FoulKind.inOff ||
        action.kind == FoulKind.cueBallOffTable;
    frame = frame.copy(
      cueBallInHand: false,
      touching: null,
      freeBall: action.freeBallTaken ?? action.andMiss,
      nominated: null,
      offenderSlot: offender,
    );
    var nextMatch = outOfTurn
        ? match.copy(frame: frame)
        : _closeBreak(match.copy(frame: frame), frame);
    frame = nextMatch.frame;
    if (_blackFoulEndsOrRespots(frame, action)) {
      if (frame.scores[0] == frame.scores[1]) {
        frame = frame.copy(
          respottedBlack: true,
          coloursPhase: false,
          blackOnTable: true,
          cueBallInHand: true,
          striker: receiver,
          pending: RefereeDecision.none,
        );
        return ApplyOk(nextMatch.copy(frame: frame));
      }
      return ApplyOk(
        _completeFrame(
          nextMatch,
          frame.copy(blackOnTable: false),
          winner: frame.scores[0] > frame.scores[1] ? 0 : 1,
          reason: 'Foul on the black',
        ),
      );
    }
    if (action.andMiss) {
      frame = frame.copy(
        pending: RefereeDecision.missResolution,
        replaceFrom: before,
        cueBallInHand: cueOff,
        striker: striker,
        freeBall: action.freeBallTaken ?? true,
      );
      return ApplyOk(nextMatch.copy(frame: frame));
    }
    if (action.kind == FoulKind.playedOutOfTurn) {
      frame = frame.copy(
        striker: striker,
        cueBallInHand: cueOff,
        pending: action.freeBallTaken == null
            ? RefereeDecision.freeBall
            : action.freeBallTaken!
            ? RefereeDecision.nominateFreeBall
            : RefereeDecision.none,
      );
      return ApplyOk(nextMatch.copy(frame: frame));
    }
    frame = frame.copy(
      striker: receiver,
      cueBallInHand: cueOff,
      pending: action.freeBallTaken == null
          ? RefereeDecision.freeBall
          : action.freeBallTaken!
          ? RefereeDecision.nominateFreeBall
          : RefereeDecision.none,
    );
    return ApplyOk(nextMatch.copy(frame: frame));
  }

  static bool _blackFoulEndsOrRespots(FrameState frame, DeclareFoul action) {
    final blackPotted =
        action.ballsPotted.contains(SnookerBall.black) ||
        action.objectBallsOff.contains(SnookerBall.black);
    if (!blackPotted) {
      return false;
    }
    final blackWasOn =
        frame.respottedBlack ||
        (frame.coloursPhase &&
            frame.nextColourIndex < colourSequence.length &&
            colourSequence[frame.nextColourIndex] == SnookerBall.black);
    return blackWasOn;
  }

  static FrameState _ballsLeaving(FrameState frame, List<SnookerBall> balls) {
    var reds = frame.reds;
    for (final ball in balls) {
      if (ball == SnookerBall.red && reds > 0) {
        reds--;
      }
    }
    var next = frame.copy(reds: reds);
    if (!next.coloursPhase &&
        !next.respottedBlack &&
        !next.awaitingColour &&
        reds == 0) {
      next = next.copy(coloursPhase: true, nextColourIndex: 0);
    }
    return next;
  }

  static ApplyResult _resolveMiss(MatchState match, ResolveMiss action) {
    if (match.frame.pending != RefereeDecision.missResolution) {
      return const ApplyRejected('There is no foul and a miss to resolve.');
    }
    final frame = match.frame;
    final offender = frame.offenderSlot ?? frame.striker;
    return switch (action.choice) {
      MissChoice.opponentPlaysLie => ApplyOk(
        match.copy(
          frame: frame.copy(
            striker: 1 - offender,
            pending: frame.freeBall
                ? RefereeDecision.freeBall
                : RefereeDecision.none,
            replaceFrom: null,
            freeBall: false,
          ),
        ),
      ),
      MissChoice.strikerPlaysAgain => ApplyOk(
        match.copy(
          frame: frame.copy(
            striker: offender,
            pending: RefereeDecision.none,
            replaceFrom: null,
          ),
        ),
      ),
      MissChoice.replaceAndStrikerPlaysAgain => _replace(match, offender),
    };
  }

  static ApplyResult _replace(MatchState match, int offender) {
    final source = match.frame.replaceFrom;
    if (source == null) {
      return const ApplyRejected(
        'The previous ball positions are not available.',
      );
    }
    final scores = match.frame.scores;
    final highest = match.frame.frameHighestBreak;
    final restored = match.frame.copy(
      reds: source.reds,
      nextColourIndex: source.nextColourIndex,
      coloursPhase: source.coloursPhase,
      awaitingColour: source.awaitingColour,
      respottedBlack: source.respottedBlack,
      blackOnTable: source.blackOnTable,
      striker: offender,
      scores: scores,
      snookerInPlay: source.snookerInPlay,
      cueBallInHand: source.cueBallInHand,
      touching: source.touching,
      freeBall: false,
      nominated: null,
      pending: RefereeDecision.none,
      frameHighestBreak: highest,
      replaceFrom: null,
    );
    return ApplyOk(match.copy(frame: restored));
  }

  static ApplyResult _decideFreeBall(MatchState match, DecideFreeBall action) {
    if (match.frame.pending != RefereeDecision.freeBall) {
      return const ApplyRejected('A free ball has not been offered.');
    }
    if (!action.awarded) {
      return ApplyOk(
        match.copy(
          frame: match.frame.copy(
            pending: RefereeDecision.none,
            freeBall: false,
          ),
        ),
      );
    }
    if (match.frame.awaitingColour && !match.frame.coloursPhase) {
      return const ApplyRejected(
        'Every colour can be nominated in the normal way, so a free ball is not awarded.',
      );
    }
    return ApplyOk(
      match.copy(
        frame: match.frame.copy(pending: RefereeDecision.nominateFreeBall),
      ),
    );
  }

  static ApplyResult _nominate(MatchState match, NominateFreeBall action) {
    if (match.frame.pending != RefereeDecision.nominateFreeBall) {
      return const ApplyRejected(
        'Nominate a free ball only after the referee awards one.',
      );
    }
    if (!action.ball.isColour) {
      return const ApplyRejected('A free ball is a nominated colour.');
    }
    final on = actualBallOn(match.frame);
    if (on != null && action.ball == on) {
      return ApplyRejected('${action.ball.label} is already the ball on.');
    }
    if (match.frame.coloursPhase &&
        colourSequence.indexOf(action.ball) < match.frame.nextColourIndex) {
      return ApplyRejected('${action.ball.label} is no longer on the table.');
    }
    return ApplyOk(
      match.copy(
        frame: match.frame.copy(
          pending: RefereeDecision.none,
          freeBall: true,
          nominated: action.ball,
        ),
      ),
    );
  }

  static ApplyResult _touching(MatchState match, DeclareTouchingBall action) {
    return ApplyOk(match.copy(frame: match.frame.copy(touching: action.ball)));
  }

  static ApplyResult _accidental(MatchState match, AccidentalMovement action) {
    if (!action.isFoul) {
      return ApplyOk(match.copy(frame: match.frame.copy(touching: null)));
    }
    return _foul(
      match,
      DeclareFoul(kind: FoulKind.touchingBall, ballInvolved: action.ball),
    );
  }

  static ApplyResult _stalemate(MatchState match) {
    final closed = _closeBreak(match, match.frame);
    final frame = closed.frame;
    final reracked = FrameState.opening(breaker: frame.breaker).copy(
      scores: frame.scores,
      frameHighestBreak: frame.frameHighestBreak,
      striker: frame.breaker,
    );
    return ApplyOk(closed.copy(frame: reracked));
  }

  static ApplyResult _chooseStriker(
    MatchState match,
    ChooseRespottedStriker action,
  ) {
    if (match.frame.pending != RefereeDecision.respottedStriker) {
      return const ApplyRejected(
        'The re-spotted black striker has not been offered.',
      );
    }
    if (action.slot != 0 && action.slot != 1) {
      return const ApplyRejected('Choose one of the two players.');
    }
    var next = match;
    if (action.slot != match.frame.striker) {
      next = _closeBreak(match, match.frame);
    }
    return ApplyOk(
      next.copy(
        frame: next.frame.copy(
          striker: action.slot,
          pending: RefereeDecision.none,
          cueBallInHand: true,
        ),
      ),
    );
  }

  static ApplyResult _concede(MatchState match, ConcedeFrame action) {
    if (match.matchOver) {
      return const ApplyRejected('This match is already complete.');
    }
    final slot = action.slot ?? match.frame.striker;
    if (slot != 0 && slot != 1) {
      return const ApplyRejected('Choose the player who is conceding.');
    }
    return ApplyOk(
      _completeFrame(
        match,
        match.frame,
        winner: 1 - slot,
        reason: 'Frame conceded',
      ),
    );
  }

  static MatchState _completeFrame(
    MatchState match,
    FrameState frame, {
    required int winner,
    required String reason,
  }) {
    final closed = _closeBreak(match, frame);
    final finished = closed.frame.copy(
      frameOver: true,
      frameWinner: winner,
      endReason: reason,
      pending: RefereeDecision.none,
      currentBreak: 0,
    );
    final result = FrameResult(
      frameNumber: match.frameNumber,
      scores: finished.scores,
      winnerSlot: winner,
      highestBreak: finished.frameHighestBreak,
      endReason: reason,
      breakerSlot: finished.breaker,
    );
    final framesWon = [match.framesWon[0], match.framesWon[1]];
    framesWon[winner] += 1;
    final completed = [...match.completedFrames, result];
    if (framesWon[winner] >= match.framesNeeded) {
      return closed.copy(
        frame: finished,
        framesWon: framesWon,
        completedFrames: completed,
        matchOver: true,
        matchWinner: winner,
      );
    }
    final nextBreaker = 1 - finished.breaker;
    return closed.copy(
      frameNumber: match.frameNumber + 1,
      frame: FrameState.opening(breaker: nextBreaker),
      framesWon: framesWon,
      completedFrames: completed,
    );
  }

  static MatchState _closeBreak(MatchState match, FrameState frame) {
    if (frame.currentBreak <= 0) {
      return match.copy(frame: frame.copy(currentBreak: 0));
    }
    final entry = ClosedBreak(
      frameNumber: match.frameNumber,
      playerSlot: frame.striker,
      points: frame.currentBreak,
    );
    final highest = frame.currentBreak > frame.frameHighestBreak
        ? frame.currentBreak
        : frame.frameHighestBreak;
    return match.copy(
      breaks: [...match.breaks, entry],
      lastBreak: frame.currentBreak,
      lastBreakPlayer: frame.striker,
      frame: frame.copy(currentBreak: 0, frameHighestBreak: highest),
    );
  }

  static FrameState _addPoints(
    FrameState frame,
    int slot,
    int points, {
    bool countsAsBreak = true,
  }) {
    final scores = [frame.scores[0], frame.scores[1]];
    scores[slot] += points;
    final onBreak = countsAsBreak && slot == frame.striker;
    final current = onBreak ? frame.currentBreak + points : frame.currentBreak;
    final highest = current > frame.frameHighestBreak
        ? current
        : frame.frameHighestBreak;
    return frame.copy(
      scores: scores,
      currentBreak: current,
      frameHighestBreak: highest,
    );
  }
}
