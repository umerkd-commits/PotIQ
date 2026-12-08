import 'dart:math';

import '../domain/snooker_actions.dart';
import '../domain/snooker_ball.dart';
import '../domain/snooker_engine.dart';
import '../domain/snooker_state.dart';

class PlayerProfile {
  const PlayerProfile({
    required this.id,
    required this.displayName,
    required this.username,
    this.avatarUrl,
    this.avatarId = 'cue_01',
  });

  final String id;
  final String displayName;
  final String username;
  final String? avatarUrl;
  final String avatarId;
}

class MatchParticipant {
  const MatchParticipant({
    required this.slot,
    required this.displayName,
    required this.isGuest,
    this.userId,
    this.guestId,
    this.avatarUrl,
    this.avatarId = 'cue_01',
  });

  final int slot;
  final String displayName;
  final bool isGuest;
  final String? userId;
  final String? guestId;
  final String? avatarUrl;
  final String avatarId;

  bool get hasAccount => userId != null && !isGuest;

  String get identityKey => hasAccount
      ? 'user:$userId'
      : 'guest:${guestId ?? displayName.toLowerCase()}';
}

class StoredEvent {
  const StoredEvent({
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
    this.awardedToSlot,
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
  final int? awardedToSlot;
  final int? shotDurationMs;
  final String? undoesEventId;

  bool get isUndo => undoesEventId != null;
}

class SnookerMatch {
  const SnookerMatch({
    required this.id,
    required this.createdBy,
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
  final int bestOf;
  final List<MatchParticipant> players;
  final DateTime startedAt;
  final DateTime? endedAt;
  final MatchState state;
  final List<StoredEvent> events;
  final Map<int, String> frameIds;

  String frameIdFor(int frameNumber) =>
      frameIds[frameNumber] ?? frameIds.values.last;

  bool get usesQuickScoring =>
      state.quickScoring ||
      events.any(
        (event) =>
            event.action is QuickAddPoints ||
            event.action is QuickFoul ||
            event.action is EndQuickFrame ||
            event.action is RecordQuickVisit,
      );

  MatchParticipant player(int slot) =>
      players.firstWhere((item) => item.slot == slot);
}

/// Postgres unique_violation. The scoring event id is the stable identity.
bool isExistingEventConflict(String? code) => code == '23505';

class CommitResult {
  const CommitResult._({this.match, this.error});

  const CommitResult.ok(SnookerMatch match) : this._(match: match);

  const CommitResult.rejected(String error) : this._(error: error);

  /// The shot is durable on this phone, and the server copy still needs another try.
  const CommitResult.savedLocally(SnookerMatch match, String notice)
    : this._(match: match, error: notice);

  final SnookerMatch? match;
  final String? error;
}

String newEntityId() {
  final random = Random.secure();
  final bytes = List<int>.generate(16, (_) => random.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int value) => value.toRadixString(16).padLeft(2, '0');
  final text = bytes.map(hex).join();
  return '${text.substring(0, 8)}-${text.substring(8, 12)}-${text.substring(12, 16)}-${text.substring(16, 20)}-${text.substring(20)}';
}

Map<String, Object?> actionToJson(SnookerAction action) {
  return switch (action) {
    PotBall(:final ball, :final alsoPottedBallOn, :final isFluke) => {
      'type': 'pot',
      'ball': ball.name,
      'also_potted_ball_on': alsoPottedBallOn,
      'is_fluke': isFluke,
    },
    PotMultipleReds(:final annotations) => {
      'type': 'multiple_reds',
      'annotations': annotations.map((annotation) => annotation.name).toList(),
    },
    SetFlukeMarker(:final enabled) => {
      'type': 'fluke_marker',
      'enabled': enabled,
    },
    MarkBreakOff(:final openingEventId) => {
      'type': 'break_off',
      'opening_event_id': openingEventId,
    },
    MarkSnookerLaid() => {'type': 'snooker_laid'},
    RecordEscapeAttempt(:final successful) => {
      'type': 'escape_attempt',
      'successful': successful,
    },
    RecordQuickVisit(
      :final points,
      :final tableState,
      :final redsRemaining,
      :final nextColourIndex,
      :final pottedBall,
    ) =>
      {
        'type': 'quick_visit',
        'points': points,
        'table_state': tableState.name,
        'reds_remaining': redsRemaining,
        'next_colour_index': nextColourIndex,
        'potted_ball': pottedBall?.name,
      },
    SetQuickScoring(:final enabled) => {
      'type': 'quick_scoring_mode',
      'enabled': enabled,
    },
    QuickAddPoints(:final side, :final points) => {
      'type': 'quick_add_points',
      'side': side,
      'points': points,
    },
    QuickFoul(:final offenderSide, :final points) => {
      'type': 'quick_foul',
      'offender_side': offenderSide,
      'points': points,
    },
    EndQuickFrame(:final winnerSide) => {
      'type': 'quick_end_frame',
      'winner_side': winnerSide,
    },
    SafetyShot() => {'type': 'safety'},
    MissedPot() => {'type': 'miss'},
    DeclareFoul(
      :final kind,
      :final ballInvolved,
      :final cueBallOff,
      :final objectBallsOff,
      :final ballsPotted,
      :final andMiss,
      :final automaticPenalty,
      :final confirmedPenalty,
      :final freeBallTaken,
      :final escapeAttempt,
    ) =>
      {
        'type': andMiss ? 'foul_and_miss' : 'foul',
        'kind': kind.name,
        'ball_involved': ballInvolved?.name,
        'cue_ball_off': cueBallOff,
        'object_balls_off': objectBallsOff.map((ball) => ball.name).toList(),
        'balls_potted': ballsPotted.map((ball) => ball.name).toList(),
        'and_miss': andMiss,
        'automatic_penalty': automaticPenalty,
        'confirmed_penalty': confirmedPenalty,
        'free_ball_taken': freeBallTaken,
        'escape_attempt': escapeAttempt,
      },
    ResolveMiss(:final choice) => {
      'type': 'miss_resolution',
      'choice': choice.name,
    },
    DecideFreeBall(:final awarded) => {
      'type': 'free_ball_decision',
      'awarded': awarded,
    },
    NominateFreeBall(:final ball) => {
      'type': 'free_ball_nomination',
      'ball': ball.name,
    },
    DeclareTouchingBall(:final ball) => {
      'type': 'touching_ball',
      'ball': ball.name,
    },
    AccidentalMovement(:final isFoul, :final ball) => {
      'type': 'accidental_movement',
      'is_foul': isFoul,
      'ball': ball?.name,
    },
    DeclareStalemate() => {'type': 'stalemate'},
    ConcedeFrame(:final slot) => {'type': 'concede_frame', 'slot': slot},
    ChooseRespottedStriker(:final slot) => {
      'type': 'respotted_striker',
      'slot': slot,
    },
  };
}

SnookerAction actionFromJson(Map<String, Object?> json) {
  final type = json['type'];
  SnookerBall ballOf(Object? name) =>
      SnookerBall.values.firstWhere((ball) => ball.name == name);
  List<SnookerBall> ballsOf(Object? raw) {
    final names = raw is List ? raw : const [];
    return [for (final name in names) ballOf(name)];
  }

  return switch (type) {
    'pot' => PotBall(
      ballOf(json['ball']),
      alsoPottedBallOn: json['also_potted_ball_on'] == true,
      isFluke: json['is_fluke'] == true,
    ),
    'multiple_reds' => PotMultipleReds([
      for (final annotation in json['annotations'] as List? ?? const [])
        PotAnnotation.values.firstWhere((value) => value.name == annotation),
    ]),
    'fluke_marker' => SetFlukeMarker(json['enabled'] == true),
    'break_off' => MarkBreakOff(json['opening_event_id']! as String),
    'snooker_laid' => const MarkSnookerLaid(),
    'escape_attempt' => RecordEscapeAttempt(
      successful: json['successful'] == true,
    ),
    'quick_visit' => RecordQuickVisit(
      points: json['points'] as int,
      tableState: QuickVisitTableState.values.firstWhere(
        (value) => value.name == json['table_state'],
      ),
      redsRemaining: json['reds_remaining'] as int?,
      nextColourIndex: json['next_colour_index'] as int?,
      pottedBall: json['potted_ball'] == null
          ? null
          : ballOf(json['potted_ball']),
    ),
    'quick_scoring_mode' => SetQuickScoring(json['enabled'] == true),
    'quick_add_points' => QuickAddPoints(
      side: json['side'] as int,
      points: json['points'] as int,
    ),
    'quick_foul' => QuickFoul(
      offenderSide: json['offender_side'] as int,
      points: json['points'] as int,
    ),
    'quick_end_frame' => EndQuickFrame(json['winner_side'] as int),
    'safety' => const SafetyShot(),
    'miss' => const MissedPot(),
    'foul' || 'foul_and_miss' => DeclareFoul(
      kind: FoulKind.values.firstWhere((kind) => kind.name == json['kind']),
      ballInvolved: json['ball_involved'] == null
          ? null
          : ballOf(json['ball_involved']),
      cueBallOff: json['cue_ball_off'] == true,
      objectBallsOff: ballsOf(json['object_balls_off']),
      ballsPotted: ballsOf(json['balls_potted']),
      andMiss: json['and_miss'] == true || type == 'foul_and_miss',
      automaticPenalty: json['automatic_penalty'] as int?,
      confirmedPenalty: json['confirmed_penalty'] as int?,
      freeBallTaken: json['free_ball_taken'] as bool?,
      escapeAttempt: json['escape_attempt'] == true,
    ),
    'miss_resolution' => ResolveMiss(
      MissChoice.values.firstWhere((choice) => choice.name == json['choice']),
    ),
    'free_ball_decision' => DecideFreeBall(awarded: json['awarded'] == true),
    'free_ball_nomination' => NominateFreeBall(ballOf(json['ball'])),
    'touching_ball' => DeclareTouchingBall(ballOf(json['ball'])),
    'accidental_movement' => AccidentalMovement(
      isFoul: json['is_foul'] == true,
      ball: json['ball'] == null ? null : ballOf(json['ball']),
    ),
    'stalemate' => const DeclareStalemate(),
    'concede_frame' => ConcedeFrame(
      slot: json['slot'] is int ? json['slot'] as int : null,
    ),
    'respotted_striker' => ChooseRespottedStriker(json['slot'] as int),
    _ => throw FormatException('Unknown scoring action $type'),
  };
}

Map<String, Object?> scoringEventRow(StoredEvent event) {
  return {
    'id': event.id,
    'match_id': event.matchId,
    'frame_id': event.frameId,
    'frame_number': event.frameNumber,
    'event_index': event.eventIndex,
    'player_slot': event.playerSlot,
    'user_id': event.userId,
    'guest_player_id': event.guestPlayerId,
    'event_type': event.type,
    'points_awarded': event.pointsAwarded,
    'awarded_to_slot': event.awardedToSlot,
    'shot_duration_ms': event.shotDurationMs,
    'undoes_event_id': event.undoesEventId,
    'metadata': actionToJson(event.action),
    'created_at': event.createdAt.toIso8601String(),
  };
}

String describeAction(SnookerAction action) {
  return switch (action) {
    PotBall(:final ball, :final alsoPottedBallOn, :final isFluke) =>
      '${alsoPottedBallOn ? 'Potted ${ball.label} and the ball on' : 'Potted ${ball.label}'}${isFluke ? ' · Fluke' : ''}',
    PotMultipleReds(:final annotations) =>
      'Potted ${annotations.length} reds (${annotations.where((value) => value == PotAnnotation.fluke).length} fluked)',
    SetFlukeMarker(:final enabled) =>
      enabled ? 'Fluke marker armed' : 'Fluke marker cleared',
    MarkBreakOff() => 'Opening break-off marked',
    MarkSnookerLaid() => 'Snooker laid',
    RecordEscapeAttempt(:final successful) =>
      successful ? 'Snooker escape successful' : 'Snooker escape failed',
    RecordQuickVisit(:final points, :final tableState, :final pottedBall) =>
      pottedBall == null
          ? 'Quick visit · $points points · ${tableState.name}'
          : 'Quick pot · ${pottedBall.label} · $points points',
    SetQuickScoring(:final enabled) =>
      enabled ? 'Quick Scoring enabled' : 'Detailed scoring enabled',
    QuickAddPoints(:final side, :final points) =>
      'Added $points points to Player ${side + 1}',
    QuickFoul(:final offenderSide, :final points) =>
      'Foul by Player ${offenderSide + 1} · $points awarded to Player ${2 - offenderSide}',
    EndQuickFrame(:final winnerSide) =>
      'Quick Scoring frame · Player ${winnerSide + 1} wins',
    SafetyShot() => 'Safety',
    MissedPot() => 'Missed pot',
    DeclareFoul(:final kind, :final andMiss, :final escapeAttempt) =>
      escapeAttempt
          ? 'Failed escape · foul (${_foulLabel(kind)})'
          : andMiss
          ? 'Foul and a miss'
          : 'Foul (${_foulLabel(kind)})',
    ResolveMiss(:final choice) => switch (choice) {
      MissChoice.opponentPlaysLie => 'Opponent plays the balls as they lie',
      MissChoice.strikerPlaysAgain => 'Striker plays again',
      MissChoice.replaceAndStrikerPlaysAgain =>
        'Balls replaced and striker plays again',
    },
    DecideFreeBall(:final awarded) =>
      awarded ? 'Free ball awarded' : 'Free ball declined',
    NominateFreeBall(:final ball) => 'Nominated ${ball.label} as the free ball',
    DeclareTouchingBall(:final ball) => 'Touching ball: ${ball.label}',
    AccidentalMovement(:final isFoul) =>
      isFoul
          ? 'Accidental movement called as a foul'
          : 'Balls replaced after accidental movement',
    DeclareStalemate() => 'Stalemate, frame re-racked',
    ConcedeFrame() => 'Frame conceded',
    ChooseRespottedStriker() => 'Player chosen for the re-spotted black',
  };
}

String _foulLabel(FoulKind kind) {
  return switch (kind) {
    FoulKind.failedToHitBallOn => 'failed to hit the ball on',
    FoulKind.inOff => 'in-off',
    FoulKind.wrongBall => 'wrong ball',
    FoulKind.ballNotOnPotted => 'ball not on potted',
    FoulKind.ballOffTable => 'ball off the table',
    FoulKind.cueBallOffTable => 'cue ball off the table',
    FoulKind.pushStroke => 'push stroke',
    FoulKind.doubleHit => 'double hit',
    FoulKind.jumpShot => 'jump shot',
    FoulKind.feetOffFloor => 'both feet off the floor',
    FoulKind.ballNotAtRest => 'ball not at rest',
    FoulKind.touchingBall => 'touching ball moved',
    FoulKind.playedOutOfTurn => 'played out of turn',
  };
}

class MatchBook {
  const MatchBook._();

  /// Standard Snooker uses an odd positive frame target. The persisted
  /// `smallint` schema sets the practical upper bound.
  static const maximumBestOf = 32767;
  static bool validStandardBestOf(int value) =>
      value > 0 && value <= maximumBestOf && value.isOdd;

  static SnookerMatch start({
    required String id,
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
    required String frameId,
    required DateTime startedAt,
  }) {
    if (!validStandardBestOf(bestOf)) {
      throw ArgumentError(
        'Best of must be a positive odd number up to $maximumBestOf.',
      );
    }
    if (players.length != 2) {
      throw ArgumentError('A snooker singles match needs two players.');
    }
    return SnookerMatch(
      id: id,
      createdBy: createdBy,
      bestOf: bestOf,
      players: players,
      startedAt: startedAt,
      state: MatchState.start(bestOf),
      events: const [],
      frameIds: {1: frameId},
    );
  }

  static CommitResult commit(
    SnookerMatch match,
    SnookerAction action, {
    DateTime? now,
    int? shotDurationMs,
  }) {
    if (action is MarkBreakOff) {
      final validation = _breakOffError(match, action);
      if (validation != null) {
        return CommitResult.rejected(validation);
      }
    }
    final recordedAction = _annotateFluke(match.state.frame, action);
    final applied = SnookerEngine.apply(match.state, recordedAction);
    if (applied is ApplyRejected) {
      return CommitResult.rejected(applied.reason);
    }
    final nextState = (applied as ApplyOk).state;
    final before = match.state;
    final striker = before.frame.striker;
    final eventPlayerSlot = recordedAction is MarkBreakOff
        ? match.events
              .firstWhere((event) => event.id == recordedAction.openingEventId)
              .playerSlot!
        : recordedAction is QuickAddPoints
        ? recordedAction.side
        : striker;
    final participant = match.player(eventPlayerSlot);
    final points = recordedAction is EndQuickFrame
        ? (points: 0, slot: null)
        : _points(before, nextState, recordedAction);
    final event = StoredEvent(
      id: newEntityId(),
      matchId: match.id,
      frameId: match.frameIdFor(before.frameNumber),
      frameNumber: before.frameNumber,
      eventIndex: match.events.length,
      type: actionToJson(recordedAction)['type']! as String,
      action: recordedAction,
      createdAt: now ?? DateTime.now().toUtc(),
      playerSlot: eventPlayerSlot,
      userId: participant.hasAccount ? participant.userId : null,
      guestPlayerId: participant.isGuest ? participant.guestId : null,
      pointsAwarded: points.points,
      awardedToSlot: points.slot,
      shotDurationMs: _timed(action) ? shotDurationMs : null,
    );
    final frameIds = Map<int, String>.from(match.frameIds);
    if (nextState.frameNumber != before.frameNumber &&
        !frameIds.containsKey(nextState.frameNumber)) {
      frameIds[nextState.frameNumber] = newEntityId();
    }
    return CommitResult.ok(
      SnookerMatch(
        id: match.id,
        createdBy: match.createdBy,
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

  static CommitResult undo(SnookerMatch match, {DateTime? now}) {
    final undone = _undoneIds(match.events);
    StoredEvent? target;
    for (final event in match.events.reversed) {
      if (event.isUndo || undone.contains(event.id)) {
        continue;
      }
      target = event;
      break;
    }
    if (target == null) {
      return const CommitResult.rejected('There is nothing to undo.');
    }
    final undo = StoredEvent(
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
    final state = replay(match.bestOf, events);
    return CommitResult.ok(
      SnookerMatch(
        id: match.id,
        createdBy: match.createdBy,
        bestOf: match.bestOf,
        players: match.players,
        startedAt: match.startedAt,
        endedAt: state.matchOver ? match.endedAt : null,
        state: state,
        events: events,
        frameIds: match.frameIds,
      ),
    );
  }

  static MatchState replay(int bestOf, List<StoredEvent> events) {
    final undone = _undoneIds(events);
    var state = MatchState.start(bestOf);
    for (final event in events) {
      if (event.isUndo || undone.contains(event.id)) {
        continue;
      }
      final applied = SnookerEngine.apply(state, event.action);
      if (applied is! ApplyOk) {
        throw StateError(
          applied is ApplyRejected
              ? applied.reason
              : 'Could not replay the match.',
        );
      }
      state = applied.state;
    }
    return state;
  }

  static Set<String> _undoneIds(List<StoredEvent> events) {
    return {
      for (final event in events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
  }

  static bool _timed(SnookerAction action) {
    return action is PotBall ||
        action is PotMultipleReds ||
        action is SafetyShot ||
        action is MissedPot ||
        action is DeclareFoul ||
        action is AccidentalMovement ||
        action is MarkSnookerLaid ||
        action is RecordEscapeAttempt;
  }

  static SnookerAction _annotateFluke(FrameState frame, SnookerAction action) {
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

  static String? _breakOffError(SnookerMatch match, MarkBreakOff action) {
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
      action is RecordQuickVisit ||
      action is SafetyShot ||
      action is MissedPot ||
      action is DeclareFoul ||
      action is AccidentalMovement;

  static ({int points, int? slot}) _points(
    MatchState before,
    MatchState after,
    SnookerAction action,
  ) {
    if (before.frameNumber != after.frameNumber ||
        after.matchOver && after.frame.frameOver) {
      final finished = after.completedFrames.last;
      return (
        points: _scoreDelta(before.frame.scores, finished.scores),
        slot: _deltaSlot(before.frame.scores, finished.scores),
      );
    }
    return (
      points: _scoreDelta(before.frame.scores, after.frame.scores),
      slot: _deltaSlot(before.frame.scores, after.frame.scores),
    );
  }

  static int _scoreDelta(List<int> before, List<int> after) {
    final first = after[0] - before[0];
    final second = after[1] - before[1];
    return first > second ? first : second;
  }

  static int? _deltaSlot(List<int> before, List<int> after) {
    final first = after[0] - before[0];
    final second = after[1] - before[1];
    if (first == 0 && second == 0) {
      return null;
    }
    return first >= second ? 0 : 1;
  }
}
