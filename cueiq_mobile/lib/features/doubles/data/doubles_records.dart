import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../domain/doubles_state.dart';
import '../domain/doubles_v1_engine.dart';
import '../domain/doubles_v2_engine.dart';

class DoublesPlayer {
  const DoublesPlayer({
    required this.slot,
    required this.displayName,
    required this.isGuest,
    this.userId,
    this.guestId,
    this.avatarId = 'cue_01',
  });

  final int slot;
  final String displayName;
  final bool isGuest;
  final String? userId;
  final String? guestId;
  final String avatarId;

  String get identityKey => !isGuest && userId != null
      ? 'user:$userId'
      : 'guest:${guestId ?? displayName.toLowerCase()}';
}

class DoublesEvent {
  const DoublesEvent({
    required this.id,
    required this.matchId,
    required this.frameId,
    required this.frameNumber,
    required this.eventIndex,
    required this.type,
    required this.action,
    required this.createdAt,
    this.playerSlot,
    this.userId,
    this.guestPlayerId,
    this.pointsAwarded = 0,
    this.awardedToTeam,
    this.shotDurationMs,
    this.undoesEventId,
  });

  final String id;
  final String matchId;
  final String frameId;
  final int frameNumber;
  final int eventIndex;
  final String type;
  final SnookerAction action;
  final DateTime createdAt;
  final int? playerSlot;
  final String? userId;
  final String? guestPlayerId;
  final int pointsAwarded;
  final int? awardedToTeam;
  final int? shotDurationMs;
  final String? undoesEventId;

  bool get isUndo => undoesEventId != null;
}

class DoublesMatchRecord {
  const DoublesMatchRecord({
    required this.id,
    required this.createdBy,
    required this.mode,
    this.scoringMethod = DoublesScoringMethod.detailed,
    required this.bestOf,
    required this.players,
    required this.startedAt,
    required this.state,
    required this.events,
    required this.frameIds,
    this.endedAt,
  });

  final String id;
  final String createdBy;
  final DoublesMode mode;
  final DoublesScoringMethod scoringMethod;
  final int bestOf;
  final List<DoublesPlayer> players;
  final DateTime startedAt;
  final DateTime? endedAt;
  final DoublesMatch state;
  final List<DoublesEvent> events;
  final Map<int, String> frameIds;

  String frameIdFor(int frameNumber) =>
      frameIds[frameNumber] ?? frameIds.values.last;

  DoublesPlayer player(int slot) =>
      players.firstWhere((player) => player.slot == slot);

  String title() {
    return '${player(0).displayName} & ${player(2).displayName} v ${player(1).displayName} & ${player(3).displayName}';
  }
}

class DoublesCommit {
  const DoublesCommit._({this.match, this.error, this.notice});

  const DoublesCommit.ok(DoublesMatchRecord match, {String? notice})
    : this._(match: match, notice: notice);

  const DoublesCommit.rejected(String error) : this._(error: error);

  final DoublesMatchRecord? match;
  final String? error;
  final String? notice;
}

class DoublesBook {
  const DoublesBook._();

  static DoublesApplyResult apply(DoublesMatch state, SnookerAction action) {
    return switch (state.mode) {
      DoublesMode.v1 => DoublesV1Engine.apply(state, action),
      DoublesMode.v2 => DoublesV2Engine.apply(state, action),
    };
  }

  static DoublesMatchRecord start({
    required String id,
    required String createdBy,
    required DoublesMode mode,
    DoublesScoringMethod scoringMethod = DoublesScoringMethod.detailed,
    required int bestOf,
    required List<DoublesPlayer> players,
    required String frameId,
    required DateTime startedAt,
  }) {
    if (players.length != 4 ||
        players.map((player) => player.slot).toSet().length != 4) {
      throw ArgumentError('Doubles needs four players in slots 0 to 3.');
    }
    return DoublesMatchRecord(
      id: id,
      createdBy: createdBy,
      mode: mode,
      scoringMethod: scoringMethod,
      bestOf: bestOf,
      players: players,
      startedAt: startedAt,
      state: DoublesMatch.start(mode: mode, bestOf: bestOf),
      events: const [],
      frameIds: {1: frameId},
    );
  }

  static DoublesCommit commit(
    DoublesMatchRecord match,
    SnookerAction action, {
    DateTime? now,
    int? shotDurationMs,
  }) {
    if ((action is RecordQuickVisit ||
            action is QuickAddPoints ||
            action is QuickFoul ||
            action is EndQuickFrame) &&
        match.scoringMethod != DoublesScoringMethod.quick) {
      return const DoublesCommit.rejected(
        'Select Quick scoring when setting up the match.',
      );
    }
    if (action is MarkBreakOff) {
      final validation = _breakOffError(match, action);
      if (validation != null) {
        return DoublesCommit.rejected(validation);
      }
    }
    final recordedAction = _annotateFluke(match.state.frame, action);
    final applied = apply(match.state, recordedAction);
    if (applied is DoublesApplyRejected) {
      return DoublesCommit.rejected(applied.reason);
    }
    final nextState = (applied as DoublesApplyOk).state;
    final before = match.state;
    final striker = before.frame.striker;
    final eventPlayerSlot = recordedAction is MarkBreakOff
        ? match.events
              .firstWhere((event) => event.id == recordedAction.openingEventId)
              .playerSlot!
        : striker;
    final participant = match.player(eventPlayerSlot);
    final event = DoublesEvent(
      id: newEntityId(),
      matchId: match.id,
      frameId: match.frameIdFor(before.frameNumber),
      frameNumber: before.frameNumber,
      eventIndex: match.events.length,
      type: actionToJson(recordedAction)['type']! as String,
      action: recordedAction,
      createdAt: now ?? DateTime.now().toUtc(),
      playerSlot: eventPlayerSlot,
      userId: participant.isGuest ? null : participant.userId,
      guestPlayerId: participant.isGuest ? participant.guestId : null,
      pointsAwarded: recordedAction is EndQuickFrame
          ? 0
          : _points(before, nextState).points,
      awardedToTeam: recordedAction is EndQuickFrame
          ? null
          : _points(before, nextState).team,
      shotDurationMs: _recordsShotTime(action) ? shotDurationMs : null,
    );
    final frameIds = Map<int, String>.from(match.frameIds);
    if (nextState.frameNumber != before.frameNumber &&
        !frameIds.containsKey(nextState.frameNumber)) {
      frameIds[nextState.frameNumber] = newEntityId();
    }
    return DoublesCommit.ok(
      DoublesMatchRecord(
        id: match.id,
        createdBy: match.createdBy,
        mode: match.mode,
        scoringMethod: match.scoringMethod,
        bestOf: match.bestOf,
        players: match.players,
        startedAt: match.startedAt,
        endedAt: nextState.matchOver
            ? (now ?? DateTime.now().toUtc())
            : match.endedAt,
        state: nextState,
        events: [...match.events, event],
        frameIds: frameIds,
      ),
    );
  }

  static bool _recordsShotTime(SnookerAction action) => switch (action) {
    PotBall() ||
    PotMultipleReds() ||
    SafetyShot() ||
    MissedPot() ||
    DeclareFoul() ||
    AccidentalMovement() ||
    RecordEscapeAttempt() => true,
    RecordQuickVisit(:final pottedBall) => pottedBall != null,
    _ => false,
  };

  static DoublesCommit undo(DoublesMatchRecord match, {DateTime? now}) {
    final undone = _undoneIds(match.events);
    DoublesEvent? target;
    for (final event in match.events.reversed) {
      if (event.isUndo || undone.contains(event.id)) {
        continue;
      }
      target = event;
      break;
    }
    if (target == null) {
      return const DoublesCommit.rejected('There is nothing to undo.');
    }
    final undo = DoublesEvent(
      id: newEntityId(),
      matchId: match.id,
      frameId: target.frameId,
      frameNumber: target.frameNumber,
      eventIndex: match.events.length,
      type: 'undo',
      action: target.action,
      createdAt: now ?? DateTime.now().toUtc(),
      undoesEventId: target.id,
    );
    final events = [...match.events, undo];
    return DoublesCommit.ok(
      DoublesMatchRecord(
        id: match.id,
        createdBy: match.createdBy,
        mode: match.mode,
        scoringMethod: match.scoringMethod,
        bestOf: match.bestOf,
        players: match.players,
        startedAt: match.startedAt,
        endedAt: null,
        state: replay(match.mode, match.bestOf, events),
        events: events,
        frameIds: match.frameIds,
      ),
    );
  }

  static DoublesMatch replay(
    DoublesMode mode,
    int bestOf,
    List<DoublesEvent> events,
  ) {
    final undone = _undoneIds(events);
    var state = DoublesMatch.start(mode: mode, bestOf: bestOf);
    for (final event in events) {
      if (event.isUndo || undone.contains(event.id)) {
        continue;
      }
      final applied = apply(state, event.action);
      if (applied is! DoublesApplyOk) {
        throw StateError(
          applied is DoublesApplyRejected
              ? applied.reason
              : 'Could not replay the doubles match.',
        );
      }
      state = applied.state;
    }
    return state;
  }

  static Set<String> _undoneIds(List<DoublesEvent> events) {
    return {
      for (final event in events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
  }

  static SnookerAction _annotateFluke(
    DoublesFrame frame,
    SnookerAction action,
  ) {
    if (!frame.flukeArmed) {
      return action;
    }
    if (action case PotBall(:final ball, :final alsoPottedBallOn)) {
      return PotBall(ball, alsoPottedBallOn: alsoPottedBallOn, isFluke: true);
    }
    if (action case PotMultipleReds(:final annotations)) {
      if (annotations.any((annotation) => annotation == PotAnnotation.fluke)) {
        return action;
      }
      return PotMultipleReds([PotAnnotation.fluke, ...annotations.skip(1)]);
    }
    return action;
  }

  static String? _breakOffError(DoublesMatchRecord match, MarkBreakOff action) {
    final undone = _undoneIds(match.events);
    if (match.events.any(
      (event) => event.action is MarkBreakOff && !undone.contains(event.id),
    )) {
      return 'The opening break-off is already marked.';
    }
    final shots = match.events
        .where(
          (event) =>
              !undone.contains(event.id) && _isPhysicalShot(event.action),
        )
        .toList();
    if (shots.length != 1 ||
        shots.single.id != action.openingEventId ||
        shots.single.playerSlot == null) {
      return 'Break-off can only mark the opening player’s first physical shot.';
    }
    return null;
  }

  static bool _isPhysicalShot(SnookerAction action) =>
      action is PotBall ||
      action is PotMultipleReds ||
      action is SafetyShot ||
      action is MissedPot ||
      action is DeclareFoul ||
      action is AccidentalMovement;

  static ({int points, int? team}) _points(
    DoublesMatch before,
    DoublesMatch after,
  ) {
    final scores = after.frameNumber == before.frameNumber
        ? after.frame.scores
        : after.completedFrames.last.scores;
    final first = scores[0] - before.frame.scores[0];
    final second = scores[1] - before.frame.scores[1];
    if (first == 0 && second == 0) {
      return (points: 0, team: null);
    }
    return first >= second
        ? (points: first, team: 0)
        : (points: second, team: 1);
  }
}
