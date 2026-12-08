import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';
import 'doubles_state.dart';
import 'doubles_visit.dart';

/// Standard snooker table rules for a doubles frame.
///
/// Turn order is supplied by the visit policy. This is not the singles engine.
class DoublesTable {
  const DoublesTable._();

  static DoublesApplyResult apply(
    DoublesMatch match,
    SnookerAction action,
    DoublesVisitPolicy visit,
  ) {
    if (match.matchOver && action is! ConcedeFrame) {
      return const DoublesApplyRejected('This match is already complete.');
    }
    if (action is ConcedeFrame) {
      return _concede(match, action);
    }
    if (action is QuickAddPoints) {
      if (action.side < 0 || action.side > 1 || action.points <= 0) {
        return const DoublesApplyRejected(
          'Select a team and enter points above zero.',
        );
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const DoublesApplyRejected(
          'This frame is not accepting points.',
        );
      }
      final scores = [...match.frame.scores];
      scores[action.side] += action.points;
      return DoublesApplyOk(
        match.copy(frame: match.frame.copy(scores: scores, flukeArmed: false)),
      );
    }
    if (action is QuickFoul) {
      if (action.offenderSide < 0 ||
          action.offenderSide > 1 ||
          action.points < 4 ||
          action.points > 7) {
        return const DoublesApplyRejected(
          'A Quick Scoring foul must be from 4 to 7 points.',
        );
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const DoublesApplyRejected('This frame is not accepting fouls.');
      }
      final awardedTeam = 1 - action.offenderSide;
      final scores = [...match.frame.scores];
      scores[awardedTeam] += action.points;
      return DoublesApplyOk(
        match.copy(frame: match.frame.copy(scores: scores, flukeArmed: false)),
      );
    }
    if (action is EndQuickFrame) {
      if (action.winnerSide < 0 || action.winnerSide > 1) {
        return const DoublesApplyRejected('Choose a valid frame winner.');
      }
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none) {
        return const DoublesApplyRejected(
          'This frame cannot be ended right now.',
        );
      }
      return DoublesApplyOk(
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
        return const DoublesApplyRejected(
          'Resolve the current frame decision before marking a fluke.',
        );
      }
      return DoublesApplyOk(
        match.copy(frame: match.frame.copy(flukeArmed: action.enabled)),
      );
    }
    if (action is MarkBreakOff) {
      return DoublesApplyOk(match);
    }
    if (action is MarkSnookerLaid) {
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none ||
          match.frame.snookerInPlay) {
        return const DoublesApplyRejected(
          'Resolve the current snooker before recording another one.',
        );
      }
      return _plainVisitEnd(match, snookerLaid: true);
    }
    if (action is RecordEscapeAttempt) {
      if (match.frame.frameOver ||
          match.frame.pending != RefereeDecision.none ||
          !match.frame.snookerInPlay) {
        return const DoublesApplyRejected(
          'There is no active snooker to escape from.',
        );
      }
      if (!action.successful) {
        return const DoublesApplyRejected(
          'Record a failed escape through the foul decision.',
        );
      }
      return _plainVisitEnd(
        match.copy(frame: match.frame.copy(snookerInPlay: false)),
      );
    }
    if (match.frame.flukeArmed &&
        action is! PotBall &&
        action is! PotMultipleReds) {
      match = match.copy(frame: match.frame.copy(flukeArmed: false));
    }
    final pending = match.frame.pending;
    if (pending != RefereeDecision.none && !_resolves(pending, action)) {
      return const DoublesApplyRejected(
        'Resolve the referee decision before the next shot.',
      );
    }
    if (match.frame.frameOver) {
      return const DoublesApplyRejected('This frame is already complete.');
    }
    return switch (action) {
      PotBall() => _pot(match, action, visit),
      PotMultipleReds() => _potMultipleReds(match, action, visit),
      SetFlukeMarker() => DoublesApplyOk(match),
      MarkBreakOff() => DoublesApplyOk(match),
      MarkSnookerLaid() || RecordEscapeAttempt() => const DoublesApplyRejected(
        'Invalid tactical action state.',
      ),
      RecordQuickVisit() => _quickVisit(match, action, visit),
      SetQuickScoring() || QuickAddPoints() || QuickFoul() || EndQuickFrame() =>
        const DoublesApplyRejected('Invalid Quick Scoring action.'),
      SafetyShot() => _plainVisitEnd(match),
      MissedPot() => _plainVisitEnd(match),
      DeclareFoul() => _foul(match, action),
      ResolveMiss() => _resolveMiss(match, action),
      DecideFreeBall() => _decideFreeBall(match, action),
      NominateFreeBall() => _nominate(match, action),
      DeclareTouchingBall() => DoublesApplyOk(
        match.copy(frame: match.frame.copy(touching: action.ball)),
      ),
      AccidentalMovement() => _accidental(match, action),
      DeclareStalemate() => _stalemate(match),
      ChooseRespottedStriker() => _chooseStriker(match, action),
      ConcedeFrame() => _concede(match, action),
    };
  }

  static DoublesApplyResult _quickVisit(
    DoublesMatch match,
    RecordQuickVisit action,
    DoublesVisitPolicy visit,
  ) {
    if (visit.alternateAfterPot) {
      return _quickPot(match, action, visit);
    }
    final frame = match.frame;
    if (action.pottedBall != null) {
      return const DoublesApplyRejected(
        'Use one-pot acknowledgement actions only in Alternate Shot.',
      );
    }
    if (frame.freeBall ||
        frame.respottedBlack ||
        frame.cueBallInHand && !_isFreshOpeningFrame(frame)) {
      return const DoublesApplyRejected(
        'Use detailed scoring for free-ball, re-spotted black, or cue-ball-in-hand states.',
      );
    }
    if (action.points < 0 || action.points > 155) {
      return const DoublesApplyRejected(
        'A quick visit must be from 0 to 155 points.',
      );
    }
    switch (action.tableState) {
      case QuickVisitTableState.redsRemain:
        if (action.redsRemaining == null ||
            action.redsRemaining! < 1 ||
            action.redsRemaining! > frame.reds ||
            frame.coloursPhase) {
          return const DoublesApplyRejected(
            'Enter the actual reds remaining (1–15).',
          );
        }
        break;
      case QuickVisitTableState.redsAwaitColour:
        return const DoublesApplyRejected(
          'A red followed by a colour is recorded one pot at a time in Alternate Shot.',
        );
      case QuickVisitTableState.anyColour:
        if (action.redsRemaining != 0 || frame.coloursPhase) {
          return const DoublesApplyRejected(
            'Any-colour state requires zero reds before the colour clearance.',
          );
        }
        break;
      case QuickVisitTableState.colourClearance:
        if (action.redsRemaining != 0 ||
            action.nextColourIndex == null ||
            action.nextColourIndex! < 0 ||
            action.nextColourIndex! >= colourSequence.length) {
          return const DoublesApplyRejected(
            'Select the next colour in the actual clearance sequence.',
          );
        }
        break;
    }

    final scored = _addPoints(
      match,
      DoublesRotation.teamOf(frame.striker),
      action.points,
      player: frame.striker,
    );
    final updated = switch (action.tableState) {
      QuickVisitTableState.redsRemain => scored.frame.copy(
        reds: action.redsRemaining!,
        awaitingColour: false,
        coloursPhase: false,
      ),
      QuickVisitTableState.anyColour => scored.frame.copy(
        reds: 0,
        awaitingColour: true,
        coloursPhase: false,
      ),
      QuickVisitTableState.colourClearance => scored.frame.copy(
        reds: 0,
        awaitingColour: false,
        coloursPhase: true,
        nextColourIndex: action.nextColourIndex!,
      ),
      QuickVisitTableState.redsAwaitColour => scored.frame,
    };
    final closed = _closeBreak(scored.match, updated);
    final next = DoublesRotation.next(frame.visitStarter);
    return DoublesApplyOk(
      closed.copy(
        frame: closed.frame.copy(
          striker: next,
          visitStarter: next,
          cueBallInHand: false,
          touching: null,
          freeBall: false,
          nominated: null,
          flukeArmed: false,
        ),
      ),
    );
  }

  static List<SnookerBall> quickPotOptions(DoublesFrame frame) => [
    for (final ball in SnookerBall.values)
      if (_quickPotResult(frame, ball) != null) ball,
  ];

  static RecordQuickVisit quickPotAction(DoublesFrame frame, SnookerBall ball) {
    final result = _quickPotResult(frame, ball);
    if (result == null) {
      throw ArgumentError(
        'The selected ball cannot be recorded as a quick pot.',
      );
    }
    return RecordQuickVisit(
      points: ball.points,
      pottedBall: ball,
      tableState: result.tableState,
      redsRemaining: result.redsRemaining,
      nextColourIndex: result.nextColourIndex,
    );
  }

  static DoublesApplyResult _quickPot(
    DoublesMatch match,
    RecordQuickVisit action,
    DoublesVisitPolicy visit,
  ) {
    final frame = match.frame;
    final ball = action.pottedBall;
    if (ball == null || action.points != ball.points) {
      return const DoublesApplyRejected(
        'A Quick Alternate Shot action must identify one ball and its value.',
      );
    }
    final expected = _quickPotResult(frame, ball);
    if (expected == null ||
        action.tableState != expected.tableState ||
        action.redsRemaining != expected.redsRemaining ||
        action.nextColourIndex != expected.nextColourIndex) {
      return const DoublesApplyRejected(
        'The selected pot does not match the legal ball-on and next table state.',
      );
    }
    if (frame.coloursPhase && ball == SnookerBall.black) {
      return const DoublesApplyRejected(
        'Use Detailed scoring for the final black and frame completion.',
      );
    }
    final scored = _addPoints(
      match,
      DoublesRotation.teamOf(frame.striker),
      action.points,
      player: frame.striker,
    );
    final updated = _afterLegalPot(scored.frame, ball);
    return DoublesApplyOk(
      _afterPot(scored.match.copy(frame: updated), visit, ball),
    );
  }

  static ({
    QuickVisitTableState tableState,
    int? redsRemaining,
    int? nextColourIndex,
  })?
  _quickPotResult(DoublesFrame frame, SnookerBall ball) {
    if (frame.freeBall ||
        frame.respottedBlack ||
        frame.cueBallInHand && !_isFreshOpeningFrame(frame)) {
      return null;
    }
    if (frame.coloursPhase) {
      if (frame.nextColourIndex < 0 ||
          frame.nextColourIndex >= colourSequence.length) {
        return null;
      }
      final on = colourSequence[frame.nextColourIndex];
      if (on == SnookerBall.black || ball != on) {
        return null;
      }
      return (
        tableState: QuickVisitTableState.colourClearance,
        redsRemaining: 0,
        nextColourIndex: frame.nextColourIndex + 1,
      );
    }
    if (frame.awaitingColour) {
      if (!ball.isColour) return null;
      if (frame.reds > 0) {
        return (
          tableState: QuickVisitTableState.redsRemain,
          redsRemaining: frame.reds,
          nextColourIndex: null,
        );
      }
      return (
        tableState: QuickVisitTableState.colourClearance,
        redsRemaining: 0,
        nextColourIndex: 0,
      );
    }
    if (ball != SnookerBall.red || frame.reds < 1) return null;
    return (
      tableState: QuickVisitTableState.redsAwaitColour,
      redsRemaining: frame.reds - 1,
      nextColourIndex: null,
    );
  }

  static bool _isFreshOpeningFrame(DoublesFrame frame) =>
      frame.scores[0] == 0 &&
      frame.scores[1] == 0 &&
      frame.reds == 15 &&
      frame.currentBreak == 0 &&
      frame.striker == frame.breaker &&
      !frame.awaitingColour &&
      !frame.coloursPhase;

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
    return penalty > 7 ? 7 : penalty;
  }

  static int ballOnValue(DoublesFrame frame) {
    final ball = actualBallOn(frame);
    if (ball == null) {
      return 4;
    }
    return ball.points;
  }

  static SnookerBall? actualBallOn(DoublesFrame frame) {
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

  static String ballOnLabel(DoublesFrame frame) {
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
  static bool canPot(DoublesFrame frame, SnookerBall ball) {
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

  static int pointsRemaining(DoublesFrame frame) {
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

  static DoublesApplyResult _pot(
    DoublesMatch match,
    PotBall action,
    DoublesVisitPolicy visit,
  ) {
    if (match.frame.freeBall) {
      return _potFreeBall(match, action, visit);
    }
    if (action.alsoPottedBallOn) {
      return const DoublesApplyRejected(
        'Potting both balls only applies to a free-ball shot.',
      );
    }
    final error = _legalPotError(match.frame, action.ball);
    if (error != null) {
      return DoublesApplyRejected(error);
    }
    final scored = _addPoints(
      match,
      DoublesRotation.teamOf(match.frame.striker),
      action.ball.points,
      player: match.frame.striker,
    );
    final updated = _afterLegalPot(scored.frame, action.ball);
    return DoublesApplyOk(
      _afterPot(scored.match.copy(frame: updated), visit, action.ball),
    );
  }

  static DoublesApplyResult _potMultipleReds(
    DoublesMatch match,
    PotMultipleReds action,
    DoublesVisitPolicy visit,
  ) {
    final frame = match.frame;
    final count = action.annotations.length;
    if (frame.freeBall ||
        frame.respottedBlack ||
        frame.coloursPhase ||
        frame.awaitingColour) {
      return const DoublesApplyRejected(
        'Multiple reds can only be recorded when a red is on.',
      );
    }
    if (count < 2) {
      return const DoublesApplyRejected(
        'Select at least two reds for one shot.',
      );
    }
    if (count > frame.reds) {
      return const DoublesApplyRejected(
        'The shot cannot pot more reds than remain.',
      );
    }
    final scored = _addPoints(
      match,
      DoublesRotation.teamOf(frame.striker),
      count,
      player: frame.striker,
    );
    final updated = scored.frame.copy(
      reds: frame.reds - count,
      awaitingColour: true,
      snookerInPlay: false,
      cueBallInHand: false,
      touching: null,
      flukeArmed: false,
    );
    // One physical shot produces one rotation opportunity, even when it pots
    // several reds. The individual pots remain annotated in the event.
    return DoublesApplyOk(
      _afterPot(scored.match.copy(frame: updated), visit, SnookerBall.red),
    );
  }

  static String? _legalPotError(DoublesFrame frame, SnookerBall ball) {
    if (frame.respottedBlack) {
      return ball == SnookerBall.black
          ? null
          : 'Only the re-spotted black is on.';
    }
    if (frame.coloursPhase) {
      final on = colourSequence[frame.nextColourIndex];
      return ball == on ? null : 'The ball on is ${on.label}.';
    }
    if (frame.awaitingColour) {
      return ball.isColour ? null : 'A colour is on.';
    }
    if (ball != SnookerBall.red) {
      return 'A red is on.';
    }
    if (frame.reds == 0) {
      return 'There are no reds left.';
    }
    return null;
  }

  static DoublesFrame _afterLegalPot(DoublesFrame frame, SnookerBall ball) {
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

  static DoublesApplyResult _potFreeBall(
    DoublesMatch match,
    PotBall action,
    DoublesVisitPolicy visit,
  ) {
    final frame = match.frame;
    final nominated = frame.nominated;
    final on = actualBallOn(frame);
    if (nominated == null) {
      return const DoublesApplyRejected('Nominate the free ball first.');
    }
    final pottedNominated = action.ball == nominated || action.alsoPottedBallOn;
    final pottedOn =
        action.alsoPottedBallOn ||
        (on != null && action.ball == on && action.ball != nominated);
    if (on == null && action.ball != nominated) {
      return const DoublesApplyRejected('Pot the nominated free ball.');
    }
    if (!pottedNominated && !pottedOn) {
      return DoublesApplyRejected('Pot ${nominated.label} or the ball on.');
    }
    final points = on?.points ?? nominated.points;
    final scored = _addPoints(
      match,
      DoublesRotation.teamOf(frame.striker),
      points,
      player: frame.striker,
    );
    var next = scored.frame.copy(
      freeBall: false,
      nominated: null,
      cueBallInHand: false,
      touching: null,
      flukeArmed: false,
      snookerInPlay: false,
    );
    if (pottedOn && on == SnookerBall.red) {
      next = next.copy(reds: next.reds - 1, awaitingColour: true);
    } else if (pottedOn && on != null && on.isColour && frame.coloursPhase) {
      next = _afterLegalPot(next.copy(freeBall: false), on);
    } else if (pottedOn && on != null && on.isColour && frame.respottedBlack) {
      next = next.copy(blackOnTable: false);
    } else if (pottedNominated && on == SnookerBall.red) {
      next = next.copy(awaitingColour: true);
    } else if (pottedNominated && on == null) {
      next = next.copy(awaitingColour: false);
      if (next.reds == 0) {
        next = next.copy(coloursPhase: true, nextColourIndex: 0);
      }
    }
    return DoublesApplyOk(
      _afterPot(scored.match.copy(frame: next), visit, on ?? nominated),
    );
  }

  static DoublesMatch _afterPot(
    DoublesMatch match,
    DoublesVisitPolicy visit,
    SnookerBall ball,
  ) {
    final finished = _maybeFinishAfterPot(match, match.frame, ball);
    if (finished.frameNumber != match.frameNumber ||
        finished.matchOver ||
        finished.frame.pending != RefereeDecision.none) {
      return finished;
    }
    if (!visit.alternateAfterPot) {
      return finished;
    }
    final potter = finished.frame.striker;
    final closed = _closeBreak(finished, finished.frame);
    return closed.copy(
      frame: closed.frame.copy(striker: DoublesRotation.teammate(potter)),
    );
  }

  static DoublesMatch _maybeFinishAfterPot(
    DoublesMatch match,
    DoublesFrame frame,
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
      return match.copy(
        frame: frame.copy(
          respottedBlack: true,
          coloursPhase: false,
          blackOnTable: true,
          nextColourIndex: colourSequence.length - 1,
          cueBallInHand: true,
          pending: RefereeDecision.respottedStriker,
        ),
      );
    }
    return _completeFrame(
      match,
      frame,
      winner: frame.scores[0] > frame.scores[1] ? 0 : 1,
      reason: 'Black potted',
    );
  }

  static DoublesApplyResult _plainVisitEnd(
    DoublesMatch match, {
    bool snookerLaid = false,
  }) {
    final closed = _closeBreak(match, match.frame);
    final next = DoublesRotation.next(closed.frame.visitStarter);
    return DoublesApplyOk(
      closed.copy(
        frame: closed.frame.copy(
          striker: next,
          visitStarter: next,
          cueBallInHand: false,
          touching: null,
          freeBall: false,
          nominated: null,
          awaitingColour: closed.frame.awaitingColour && closed.frame.reds == 0,
          flukeArmed: false,
          snookerInPlay: snookerLaid || closed.frame.snookerInPlay,
        ),
      ),
    );
  }

  static DoublesApplyResult _foul(DoublesMatch match, DeclareFoul action) {
    if (action.escapeAttempt && !match.frame.snookerInPlay) {
      return const DoublesApplyRejected(
        'A failed escape requires an active snooker.',
      );
    }
    if (action.kind == FoulKind.wrongBall && action.ballInvolved == null) {
      return const DoublesApplyRejected('Select the ball that was played.');
    }
    if (action.kind == FoulKind.playedOutOfTurn && action.andMiss) {
      return const DoublesApplyRejected(
        'Foul and a miss does not apply to a shot played out of turn.',
      );
    }
    final before = match.frame.snapshot();
    final striker = match.frame.striker;
    final outOfTurn = action.kind == FoulKind.playedOutOfTurn;
    final offender = outOfTurn
        ? DoublesRotation.next(match.frame.visitStarter)
        : striker;
    final receiverTeam = outOfTurn
        ? DoublesRotation.teamOf(striker)
        : 1 - DoublesRotation.teamOf(offender);
    final incoming = DoublesRotation.next(match.frame.visitStarter);
    final involved = <int>[
      if (action.ballInvolved != null) action.ballInvolved!.points,
      for (final ball in action.objectBallsOff) ball.points,
      for (final ball in action.ballsPotted) ball.points,
    ];
    final penalty = foulPenalty(
      ballOnValue: ballOnValue(match.frame),
      involved: involved,
    );
    final scored = _addPoints(match, receiverTeam, penalty);
    var frame = _ballsLeaving(scored.frame, [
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
      freeBall: false,
      nominated: null,
      flukeArmed: false,
      offenderSlot: offender,
    );
    var nextMatch = outOfTurn
        ? scored.match.copy(frame: frame)
        : _closeBreak(scored.match.copy(frame: frame), frame);
    frame = nextMatch.frame;
    if (_blackFoulEndsOrRespots(frame, action)) {
      if (frame.scores[0] == frame.scores[1]) {
        return DoublesApplyOk(
          nextMatch.copy(
            frame: frame.copy(
              respottedBlack: true,
              coloursPhase: false,
              blackOnTable: true,
              cueBallInHand: true,
              striker: incoming,
              visitStarter: incoming,
              pending: RefereeDecision.none,
            ),
          ),
        );
      }
      return DoublesApplyOk(
        _completeFrame(
          nextMatch,
          frame.copy(blackOnTable: false),
          winner: frame.scores[0] > frame.scores[1] ? 0 : 1,
          reason: 'Foul on the black',
        ),
      );
    }
    if (action.andMiss) {
      return DoublesApplyOk(
        nextMatch.copy(
          frame: frame.copy(
            pending: RefereeDecision.missResolution,
            replaceFrom: before,
            cueBallInHand: cueOff,
            striker: striker,
          ),
        ),
      );
    }
    if (outOfTurn) {
      return DoublesApplyOk(
        nextMatch.copy(
          frame: frame.copy(
            striker: striker,
            cueBallInHand: cueOff,
            pending: RefereeDecision.freeBall,
          ),
        ),
      );
    }
    return DoublesApplyOk(
      nextMatch.copy(
        frame: frame.copy(
          striker: incoming,
          visitStarter: incoming,
          cueBallInHand: cueOff,
          pending: RefereeDecision.freeBall,
        ),
      ),
    );
  }

  static bool _blackFoulEndsOrRespots(DoublesFrame frame, DeclareFoul action) {
    final blackPotted =
        action.ballsPotted.contains(SnookerBall.black) ||
        action.objectBallsOff.contains(SnookerBall.black);
    if (!blackPotted) {
      return false;
    }
    return frame.respottedBlack ||
        (frame.coloursPhase &&
            frame.nextColourIndex < colourSequence.length &&
            colourSequence[frame.nextColourIndex] == SnookerBall.black);
  }

  static DoublesFrame _ballsLeaving(
    DoublesFrame frame,
    List<SnookerBall> balls,
  ) {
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

  static DoublesApplyResult _resolveMiss(
    DoublesMatch match,
    ResolveMiss action,
  ) {
    if (match.frame.pending != RefereeDecision.missResolution) {
      return const DoublesApplyRejected(
        'There is no foul and a miss to resolve.',
      );
    }
    final frame = match.frame;
    final offender = frame.offenderSlot ?? frame.striker;
    final incoming = DoublesRotation.next(frame.visitStarter);
    return switch (action.choice) {
      MissChoice.opponentPlaysLie => DoublesApplyOk(
        match.copy(
          frame: frame.copy(
            striker: incoming,
            visitStarter: incoming,
            pending: RefereeDecision.freeBall,
            replaceFrom: null,
          ),
        ),
      ),
      MissChoice.strikerPlaysAgain => DoublesApplyOk(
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

  static DoublesApplyResult _replace(DoublesMatch match, int offender) {
    final source = match.frame.replaceFrom;
    if (source == null) {
      return const DoublesApplyRejected(
        'The previous ball positions are not available.',
      );
    }
    return DoublesApplyOk(
      match.copy(
        frame: match.frame.copy(
          reds: source.reds,
          nextColourIndex: source.nextColourIndex,
          coloursPhase: source.coloursPhase,
          awaitingColour: source.awaitingColour,
          respottedBlack: source.respottedBlack,
          blackOnTable: source.blackOnTable,
          striker: offender,
          visitStarter: source.visitStarter,
          scores: match.frame.scores,
          contributions: match.frame.contributions,
          cueBallInHand: source.cueBallInHand,
          touching: source.touching,
          snookerInPlay: source.snookerInPlay,
          freeBall: false,
          nominated: null,
          pending: RefereeDecision.none,
          replaceFrom: null,
        ),
      ),
    );
  }

  static DoublesApplyResult _decideFreeBall(
    DoublesMatch match,
    DecideFreeBall action,
  ) {
    if (match.frame.pending != RefereeDecision.freeBall) {
      return const DoublesApplyRejected('A free ball has not been offered.');
    }
    if (!action.awarded) {
      return DoublesApplyOk(
        match.copy(
          frame: match.frame.copy(
            pending: RefereeDecision.none,
            freeBall: false,
          ),
        ),
      );
    }
    if (match.frame.awaitingColour && !match.frame.coloursPhase) {
      return const DoublesApplyRejected(
        'Every colour can be nominated in the normal way, so a free ball is not awarded.',
      );
    }
    return DoublesApplyOk(
      match.copy(
        frame: match.frame.copy(pending: RefereeDecision.nominateFreeBall),
      ),
    );
  }

  static DoublesApplyResult _nominate(
    DoublesMatch match,
    NominateFreeBall action,
  ) {
    if (match.frame.pending != RefereeDecision.nominateFreeBall) {
      return const DoublesApplyRejected(
        'Nominate a free ball only after the referee awards one.',
      );
    }
    if (!action.ball.isColour) {
      return const DoublesApplyRejected('A free ball is a nominated colour.');
    }
    final on = actualBallOn(match.frame);
    if (on != null && action.ball == on) {
      return DoublesApplyRejected(
        '${action.ball.label} is already the ball on.',
      );
    }
    if (match.frame.coloursPhase &&
        colourSequence.indexOf(action.ball) < match.frame.nextColourIndex) {
      return DoublesApplyRejected(
        '${action.ball.label} is no longer on the table.',
      );
    }
    return DoublesApplyOk(
      match.copy(
        frame: match.frame.copy(
          pending: RefereeDecision.none,
          freeBall: true,
          nominated: action.ball,
        ),
      ),
    );
  }

  static DoublesApplyResult _accidental(
    DoublesMatch match,
    AccidentalMovement action,
  ) {
    if (!action.isFoul) {
      return DoublesApplyOk(
        match.copy(frame: match.frame.copy(touching: null)),
      );
    }
    return _foul(
      match,
      DeclareFoul(kind: FoulKind.touchingBall, ballInvolved: action.ball),
    );
  }

  static DoublesApplyResult _stalemate(DoublesMatch match) {
    final closed = _closeBreak(match, match.frame);
    final frame = closed.frame;
    return DoublesApplyOk(
      closed.copy(
        frame: DoublesFrame.opening(breaker: frame.breaker).copy(
          scores: frame.scores,
          contributions: frame.contributions,
          frameHighestBreak: frame.frameHighestBreak,
        ),
      ),
    );
  }

  static DoublesApplyResult _chooseStriker(
    DoublesMatch match,
    ChooseRespottedStriker action,
  ) {
    if (match.frame.pending != RefereeDecision.respottedStriker) {
      return const DoublesApplyRejected(
        'The re-spotted black striker has not been offered.',
      );
    }
    if (action.slot < 0 || action.slot > 3) {
      return const DoublesApplyRejected('Choose one of the four players.');
    }
    var next = match;
    if (action.slot != match.frame.striker) {
      next = _closeBreak(match, match.frame);
    }
    return DoublesApplyOk(
      next.copy(
        frame: next.frame.copy(
          striker: action.slot,
          visitStarter: action.slot,
          pending: RefereeDecision.none,
          cueBallInHand: true,
        ),
      ),
    );
  }

  static DoublesApplyResult _concede(DoublesMatch match, ConcedeFrame action) {
    if (match.matchOver) {
      return const DoublesApplyRejected('This match is already complete.');
    }
    final team = action.slot ?? DoublesRotation.teamOf(match.frame.striker);
    if (team != 0 && team != 1) {
      return const DoublesApplyRejected('Choose the team that is conceding.');
    }
    return DoublesApplyOk(
      _completeFrame(
        match,
        match.frame,
        winner: 1 - team,
        reason: 'Frame conceded',
      ),
    );
  }

  static DoublesMatch _completeFrame(
    DoublesMatch match,
    DoublesFrame frame, {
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
    final result = DoublesFrameResult(
      frameNumber: match.frameNumber,
      scores: finished.scores,
      winnerTeam: winner,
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
    final loser = 1 - winner;
    final breaker = DoublesRotation.nextOnTeam(
      after: finished.breaker,
      team: loser,
    );
    return closed.copy(
      frameNumber: match.frameNumber + 1,
      frame: DoublesFrame.opening(breaker: breaker),
      framesWon: framesWon,
      completedFrames: completed,
    );
  }

  static DoublesMatch _closeBreak(DoublesMatch match, DoublesFrame frame) {
    if (frame.currentBreak <= 0) {
      return match.copy(frame: frame.copy(currentBreak: 0));
    }
    final entry = DoublesBreak(
      frameNumber: match.frameNumber,
      playerSlot: frame.striker,
      points: frame.currentBreak,
    );
    final highest = [...match.highestBreaks];
    if (frame.currentBreak > highest[frame.striker]) {
      highest[frame.striker] = frame.currentBreak;
    }
    final frameHighest = frame.currentBreak > frame.frameHighestBreak
        ? frame.currentBreak
        : frame.frameHighestBreak;
    return match.copy(
      breaks: [...match.breaks, entry],
      highestBreaks: highest,
      lastBreak: frame.currentBreak,
      lastBreakPlayer: frame.striker,
      frame: frame.copy(currentBreak: 0, frameHighestBreak: frameHighest),
    );
  }

  static ({DoublesMatch match, DoublesFrame frame}) _addPoints(
    DoublesMatch match,
    int team,
    int points, {
    int? player,
  }) {
    final scores = [match.frame.scores[0], match.frame.scores[1]];
    scores[team] += points;
    final frameContributions = [...match.frame.contributions];
    final matchContributions = [...match.contributions];
    var current = match.frame.currentBreak;
    if (player != null) {
      frameContributions[player] += points;
      matchContributions[player] += points;
      current += points;
    }
    final frameHighest = current > match.frame.frameHighestBreak
        ? current
        : match.frame.frameHighestBreak;
    final frame = match.frame.copy(
      scores: scores,
      contributions: frameContributions,
      currentBreak: current,
      frameHighestBreak: frameHighest,
    );
    return (
      match: match.copy(frame: frame, contributions: matchContributions),
      frame: frame,
    );
  }
}
