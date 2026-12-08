import 'dart:math';

import '../../snooker/data/match_records.dart'
    show actionFromJson, actionToJson, newEntityId;
import '../../snooker/domain/snooker_actions.dart';
import '../../snooker/domain/snooker_ball.dart';
import '../../snooker/domain/snooker_engine.dart';
import '../../snooker/domain/snooker_state.dart';
import 'points_club_bill.dart';
import 'points_settlement.dart';

class PointsParticipant {
  const PointsParticipant({
    required this.id,
    required this.name,
    this.active = true,
  });
  final String id;
  final String name;
  final bool active;
  Map<String, Object?> toJson() => {'id': id, 'name': name, 'active': active};
  factory PointsParticipant.fromJson(Map<String, Object?> json) =>
      PointsParticipant(
        id: json['id']! as String,
        name: json['name']! as String,
        active: json['active'] != false,
      );
}

class PointsDeparture {
  const PointsDeparture({
    required this.playerId,
    required this.frameNumber,
    required this.pointsBalance,
    required this.moneyByCurrency,
  });
  final String playerId;
  final int frameNumber;
  final int pointsBalance;
  final Map<String, int> moneyByCurrency;
  Map<String, Object?> toJson() => {
    'playerId': playerId,
    'frameNumber': frameNumber,
    'pointsBalance': pointsBalance,
    'moneyByCurrency': moneyByCurrency,
  };
  factory PointsDeparture.fromJson(Map<String, Object?> json) =>
      PointsDeparture(
        playerId: json['playerId']! as String,
        frameNumber: json['frameNumber']! as int,
        pointsBalance: json['pointsBalance']! as int,
        moneyByCurrency: (json['moneyByCurrency'] as Map).map(
          (k, v) => MapEntry('$k', v as int),
        ),
      );
}

class PointsGameEvent {
  const PointsGameEvent({
    required this.id,
    required this.index,
    required this.frameNumber,
    required this.type,
    required this.playerId,
    required this.createdAt,
    required this.details,
    required this.snapshotAfter,
    this.action,
    this.shotDurationMs,
    this.undoesEventId,
  });
  final String id;
  final int index;
  final int frameNumber;
  final String type;
  final String? playerId;
  final DateTime createdAt;
  final Map<String, Object?> details;
  final Map<String, Object?> snapshotAfter;
  final SnookerAction? action;

  /// Elapsed scorer-entry time attached to one physical shot, when measured.
  final int? shotDurationMs;
  final String? undoesEventId;
  bool get isUndo => undoesEventId != null;
  Map<String, Object?> toJson() => {
    'id': id,
    'index': index,
    'frameNumber': frameNumber,
    'type': type,
    'playerId': playerId,
    'createdAt': createdAt.toIso8601String(),
    'details': details,
    'snapshotAfter': snapshotAfter,
    'action': action == null ? null : actionToJson(action!),
    'shotDurationMs': shotDurationMs,
    'undoesEventId': undoesEventId,
  };
  factory PointsGameEvent.fromJson(Map<String, Object?> json) =>
      PointsGameEvent(
        id: json['id']! as String,
        index: json['index']! as int,
        frameNumber: json['frameNumber']! as int,
        type: json['type']! as String,
        playerId: json['playerId'] as String?,
        createdAt: DateTime.parse(json['createdAt']! as String),
        details: _map(json['details']),
        snapshotAfter: _map(json['snapshotAfter']),
        action: json['action'] == null
            ? null
            : actionFromJson(_map(json['action'])),
        shotDurationMs: json['shotDurationMs'] as int?,
        undoesEventId: json['undoesEventId'] as String?,
      );
}

class PointsGameState {
  const PointsGameState({
    required this.id,
    required this.createdBy,
    required this.createdAt,
    required this.plannedFrames,
    required this.participants,
    required this.seatOrder,
    required this.seatNumbers,
    required this.settlement,
    required this.frameNumber,
    required this.frameScores,
    required this.turnOrder,
    required this.turnIndex,
    required this.table,
    required this.frameBoundary,
    required this.matchEnded,
    required this.currencyCode,
    required this.minorUnitsPerPoint,
    required this.tDeductionPerPlayer,
    required this.departures,
    required this.events,
    required this.initialSnapshot,
    this.replayPotterId,
    this.replayPotPoints = 0,
    this.replayGiverId,
    this.replayOffered = false,
    this.clubBillMinorUnits,
    this.clubBillCurrency,
    this.clubBillAllocation,
  });
  final String id;
  final String createdBy;
  final DateTime createdAt;
  final int plannedFrames;
  final List<PointsParticipant> participants;

  /// Randomized opening order, extended with later joiners and retained leavers.
  final List<String> seatOrder;

  /// Stable visible seats (01–12). A boundary join reuses the first vacant
  /// active seat; departed players retain their historical assignment.
  final Map<String, int> seatNumbers;
  final PointsSettlementState settlement;
  final int frameNumber;
  final Map<String, int> frameScores;
  final List<String> turnOrder;
  final int turnIndex;
  final FrameState table;
  final bool frameBoundary;
  final bool matchEnded;
  final String currencyCode;
  final int minorUnitsPerPoint;
  final int tDeductionPerPlayer;
  final List<PointsDeparture> departures;
  final List<PointsGameEvent> events;
  final Map<String, Object?> initialSnapshot;
  final String? replayPotterId;
  final int replayPotPoints;
  final String? replayGiverId;
  final bool replayOffered;
  String? get openingShotEventId {
    final undone = {
      for (final event in events)
        if (event.isUndo) event.undoesEventId!,
    };
    final shots = events.where((event) {
      if (event.frameNumber != frameNumber ||
          event.isUndo ||
          undone.contains(event.id)) {
        return false;
      }
      return switch (event.action) {
        PotBall() ||
        PotMultipleReds() ||
        SafetyShot() ||
        MissedPot() ||
        DeclareFoul() ||
        AccidentalMovement() => true,
        _ => false,
      };
    }).toList();
    return shots.length == 1 ? shots.single.id : null;
  }

  bool get breakOffMarked => events.any(
    (event) =>
        event.frameNumber == frameNumber &&
        event.action is MarkBreakOff &&
        !event.isUndo,
  );
  final int? clubBillMinorUnits;
  final String? clubBillCurrency;

  /// Persisted actual-bill allocation, separate from gameplay money totals.
  final PointsClubBillAllocation? clubBillAllocation;

  bool get hasChangedTableBankRate {
    final undoneIds = {
      for (final event in events)
        if (event.isUndo) event.undoesEventId!,
    };
    var priorRate =
        initialSnapshot['tDeductionPerPlayer'] as int? ?? tDeductionPerPlayer;
    for (final event in events) {
      if (event.type != 'rates_changed' ||
          event.isUndo ||
          undoneIds.contains(event.id)) {
        continue;
      }
      final nextRate =
          event.details['tDeductionPerPlayer'] as int? ?? priorRate;
      if (nextRate != priorRate) return true;
      priorRate = nextRate;
    }
    return false;
  }

  PointsParticipant get currentPlayer =>
      participants.firstWhere((p) => p.id == turnOrder[turnIndex]);
  String get ballOn => SnookerEngine.ballOnLabel(table);
  Map<String, Map<String, int>> get moneyTotalsByCurrency {
    final totals = <String, Map<String, int>>{
      for (final entry in settlement.monetaryTotalsByCurrency.entries)
        entry.key: Map<String, int>.from(entry.value),
    };
    final undone = {
      for (final event in events)
        if (event.isUndo) event.undoesEventId!,
    };
    for (final event in events) {
      if (event.type == 'player_departed' &&
          event.playerId != null &&
          !undone.contains(event.id)) {
        final settled = (event.details['moneyByCurrency'] as Map).map(
          (key, value) => MapEntry('$key', value as int),
        );
        for (final entry in settled.entries) {
          final byPlayer = totals.putIfAbsent(entry.key, () => <String, int>{});
          byPlayer.update(
            event.playerId!,
            (value) => value - entry.value,
            ifAbsent: () => -entry.value,
          );
          byPlayer.update(
            '_departed_settlements',
            (value) => value + entry.value,
            ifAbsent: () => entry.value,
          );
        }
        continue;
      }
    }
    return {
      for (final entry in totals.entries)
        entry.key: Map.unmodifiable(entry.value),
    };
  }

  factory PointsGameState.start({
    required String id,
    required String createdBy,
    required List<(String id, String name)> players,
    required int plannedFrames,
    required String currencyCode,
    required int minorUnitsPerPoint,
    required int tDeductionPerPlayer,
    DateTime? now,
    Random? seatRandom,
  }) {
    if (players.length < 2 ||
        players.length > 12 ||
        players.map((p) => p.$1).toSet().length != players.length ||
        plannedFrames < 1 ||
        minorUnitsPerPoint <= 0 ||
        tDeductionPerPlayer < 0 ||
        currencyCode.trim().length != 3) {
      throw ArgumentError(
        'Points Mode needs 2–12 unique players, a planned frame count, and valid rates.',
      );
    }
    final participants = [
      for (final p in players) PointsParticipant(id: p.$1, name: p.$2),
    ];
    final seatOrder = [for (final participant in participants) participant.id];
    final random = seatRandom ?? Random.secure();
    for (var i = seatOrder.length - 1; i > 0; i--) {
      final swapIndex = random.nextInt(i + 1);
      final current = seatOrder[i];
      seatOrder[i] = seatOrder[swapIndex];
      seatOrder[swapIndex] = current;
    }
    final playerById = {
      for (final participant in participants) participant.id: participant,
    };
    final seatNumbers = {
      for (var index = 0; index < seatOrder.length; index++)
        seatOrder[index]: index + 1,
    };
    final ledger = PointsSettlementState.start(
      players: [
        for (final id in seatOrder)
          PointsPlayerBank(
            id: id,
            displayName: playerById[id]!.name,
            balance: 0,
          ),
      ],
    );
    final state = PointsGameState(
      id: id,
      createdBy: createdBy,
      createdAt: now ?? DateTime.now().toUtc(),
      plannedFrames: plannedFrames,
      participants: List.unmodifiable(participants),
      seatOrder: List.unmodifiable(seatOrder),
      seatNumbers: Map.unmodifiable(seatNumbers),
      settlement: ledger,
      frameNumber: 1,
      frameScores: {for (final p in participants) p.id: 0},
      turnOrder: List.unmodifiable(seatOrder),
      turnIndex: 0,
      table: FrameState.opening(breaker: 0),
      frameBoundary: false,
      matchEnded: false,
      currencyCode: currencyCode.toUpperCase(),
      minorUnitsPerPoint: minorUnitsPerPoint,
      tDeductionPerPlayer: tDeductionPerPlayer,
      departures: const [],
      events: const [],
      initialSnapshot: const {},
    );
    return state._copy(initialSnapshot: state._coreJson());
  }

  Map<String, Object?> _coreJson() => {
    'id': id,
    'createdBy': createdBy,
    'createdAt': createdAt.toIso8601String(),
    'plannedFrames': plannedFrames,
    'participants': [for (final p in participants) p.toJson()],
    'seatOrder': seatOrder,
    'seatNumbers': seatNumbers,
    'settlement': settlement.toJson(),
    'frameNumber': frameNumber,
    'frameScores': frameScores,
    'turnOrder': turnOrder,
    'turnIndex': turnIndex,
    'table': _frameToJson(table),
    'frameBoundary': frameBoundary,
    'matchEnded': matchEnded,
    'currencyCode': currencyCode,
    'minorUnitsPerPoint': minorUnitsPerPoint,
    'tDeductionPerPlayer': tDeductionPerPlayer,
    'departures': [for (final d in departures) d.toJson()],
    'replayPotterId': replayPotterId,
    'replayPotPoints': replayPotPoints,
    'replayGiverId': replayGiverId,
    'replayOffered': replayOffered,
    'clubBillMinorUnits': clubBillMinorUnits,
    'clubBillCurrency': clubBillCurrency,
    'clubBillAllocation': clubBillAllocation?.toJson(),
  };
  Map<String, Object?> toJson() => {
    ..._coreJson(),
    'events': [for (final e in events) e.toJson()],
    'initialSnapshot': initialSnapshot,
  };
  factory PointsGameState.fromJson(Map<String, Object?> json) {
    final participants = [
      for (final p in json['participants'] as List)
        PointsParticipant.fromJson(_map(p)),
    ];
    final state = _fromCore(
      json,
      events: [
        for (final e in json['events'] as List? ?? const [])
          PointsGameEvent.fromJson(_map(e)),
      ],
      initialSnapshot: _map(json['initialSnapshot']),
    );
    final ids = participants.map((p) => p.id).toSet();
    if (state.seatOrder.length != participants.length ||
        state.seatOrder.toSet().length != state.seatOrder.length ||
        state.seatOrder.any((id) => !ids.contains(id)) ||
        state.seatNumbers.length != participants.length ||
        state.seatNumbers.keys.toSet().length != participants.length ||
        !state.seatNumbers.keys.toSet().containsAll(ids) ||
        state.seatNumbers.values.any((seat) => seat < 1 || seat > 12) ||
        state.participants
                .where((participant) => participant.active)
                .map((participant) => state.seatNumbers[participant.id])
                .toSet()
                .length !=
            state.participants
                .where((participant) => participant.active)
                .length) {
      throw const FormatException('Invalid Points Mode seat order.');
    }
    return state;
  }

  PointsGameState _copy({
    String? id,
    int? frameNumber,
    Map<String, int>? frameScores,
    List<String>? turnOrder,
    int? turnIndex,
    FrameState? table,
    bool? frameBoundary,
    bool? matchEnded,
    String? currencyCode,
    int? minorUnitsPerPoint,
    int? tDeductionPerPlayer,
    PointsSettlementState? settlement,
    List<PointsParticipant>? participants,
    List<String>? seatOrder,
    Map<String, int>? seatNumbers,
    List<PointsDeparture>? departures,
    List<PointsGameEvent>? events,
    Map<String, Object?>? initialSnapshot,
    Object? replayPotterId = _keep,
    int? replayPotPoints,
    Object? replayGiverId = _keep,
    bool? replayOffered,
    Object? clubBillMinorUnits = _keep,
    Object? clubBillCurrency = _keep,
    Object? clubBillAllocation = _keep,
  }) => PointsGameState(
    id: id ?? this.id,
    createdBy: createdBy,
    createdAt: createdAt,
    plannedFrames: plannedFrames,
    participants: participants ?? this.participants,
    seatOrder: seatOrder == null
        ? this.seatOrder
        : List.unmodifiable(seatOrder),
    seatNumbers: seatNumbers == null
        ? this.seatNumbers
        : Map.unmodifiable(seatNumbers),
    settlement: settlement ?? this.settlement,
    frameNumber: frameNumber ?? this.frameNumber,
    frameScores: frameScores ?? this.frameScores,
    turnOrder: turnOrder ?? this.turnOrder,
    turnIndex: turnIndex ?? this.turnIndex,
    table: table ?? this.table,
    frameBoundary: frameBoundary ?? this.frameBoundary,
    matchEnded: matchEnded ?? this.matchEnded,
    currencyCode: currencyCode ?? this.currencyCode,
    minorUnitsPerPoint: minorUnitsPerPoint ?? this.minorUnitsPerPoint,
    tDeductionPerPlayer: tDeductionPerPlayer ?? this.tDeductionPerPlayer,
    departures: departures ?? this.departures,
    events: events ?? this.events,
    initialSnapshot: initialSnapshot ?? this.initialSnapshot,
    replayPotterId: identical(replayPotterId, _keep)
        ? this.replayPotterId
        : replayPotterId as String?,
    replayPotPoints: replayPotPoints ?? this.replayPotPoints,
    replayGiverId: identical(replayGiverId, _keep)
        ? this.replayGiverId
        : replayGiverId as String?,
    replayOffered: replayOffered ?? this.replayOffered,
    clubBillMinorUnits: identical(clubBillMinorUnits, _keep)
        ? this.clubBillMinorUnits
        : clubBillMinorUnits as int?,
    clubBillCurrency: identical(clubBillCurrency, _keep)
        ? this.clubBillCurrency
        : clubBillCurrency as String?,
    clubBillAllocation: identical(clubBillAllocation, _keep)
        ? this.clubBillAllocation
        : clubBillAllocation as PointsClubBillAllocation?,
  );
}

sealed class PointsGameResult {
  const PointsGameResult();
}

class PointsGameAccepted extends PointsGameResult {
  const PointsGameAccepted(this.state);
  final PointsGameState state;
}

class PointsGameRejected extends PointsGameResult {
  const PointsGameRejected(this.reason);
  final String reason;
}

class PointsGameEngine {
  const PointsGameEngine._();

  static PointsGameResult commit(
    PointsGameState state,
    SnookerAction action, {
    String? eventId,
    DateTime? now,
    int? shotDurationMs,
  }) {
    if (shotDurationMs != null &&
        (shotDurationMs < 0 || !isPointsTimedShotAction(action))) {
      return const PointsGameRejected(
        'Shot duration must be non-negative and attached to a physical shot.',
      );
    }
    if (state.frameBoundary || state.matchEnded) {
      return const PointsGameRejected('Start the next frame before scoring.');
    }
    final id = eventId ?? newEntityId();
    if (state.events.any((e) => e.id == id)) {
      return const PointsGameRejected('This event was already recorded.');
    }
    if (action case MarkBreakOff(:final openingEventId)) {
      if (state.openingShotEventId != openingEventId || state.breakOffMarked) {
        return const PointsGameRejected(
          'Break-off can only mark the opening physical shot once.',
        );
      }
    }
    final actor = state.currentPlayer.id;
    final recordedAction =
        state.table.flukeArmed && action is PotBall && !action.isFluke
        ? PotBall(
            action.ball,
            alsoPottedBallOn: action.alsoPottedBallOn,
            isFluke: true,
          )
        : action;
    final nextId =
        state.turnOrder[(state.turnIndex + 1) % state.turnOrder.length];
    final engineState = MatchState.start(99).copy(
      frame: state.table.copy(striker: 0, breaker: 0, scores: const [0, 0]),
    );
    final engineAction =
        recordedAction is ResolveMiss &&
            recordedAction.choice == MissChoice.replaceAndStrikerPlaysAgain
        ? const ResolveMiss(MissChoice.strikerPlaysAgain)
        : recordedAction;
    final applied = SnookerEngine.apply(engineState, engineAction);
    if (applied is ApplyRejected) return PointsGameRejected(applied.reason);
    var result = (applied as ApplyOk).state;
    var table = result.frame;
    final shotPoints = List<int>.from(table.scores);
    final scores = Map<String, int>.from(state.frameScores);
    var ledger = state.settlement;
    final foul =
        recordedAction is DeclareFoul ||
        (recordedAction is AccidentalMovement && recordedAction.isFoul);
    var foulPenalty = 0;
    var automaticPenalty = 0;
    final foulOffenderId =
        recordedAction is DeclareFoul &&
            recordedAction.kind == FoulKind.playedOutOfTurn
        ? nextId
        : actor;
    if (foul) {
      final involved = <int>[
        if (recordedAction is DeclareFoul &&
            recordedAction.ballInvolved != null)
          recordedAction.ballInvolved!.points,
        if (recordedAction is AccidentalMovement && recordedAction.ball != null)
          recordedAction.ball!.points,
        if (recordedAction is DeclareFoul)
          ...recordedAction.objectBallsOff.map((b) => b.points),
        if (recordedAction is DeclareFoul)
          ...recordedAction.ballsPotted.map((b) => b.points),
      ];
      automaticPenalty = SnookerEngine.foulPenalty(
        ballOnValue: SnookerEngine.ballOnValue(state.table),
        involved: involved,
      );
      foulPenalty = recordedAction is DeclareFoul
          ? recordedAction.confirmedPenalty ?? automaticPenalty
          : automaticPenalty;
      if (recordedAction is DeclareFoul &&
          recordedAction.automaticPenalty != null &&
          recordedAction.automaticPenalty != automaticPenalty) {
        return const PointsGameRejected(
          'The recorded automatic foul value does not match the incident.',
        );
      }
      if (foulPenalty < 4 || foulPenalty > 7) {
        return const PointsGameRejected(
          'A confirmed foul value must be from 4 to 7.',
        );
      }
    }
    final wasReplay =
        state.replayPotterId == actor && state.replayGiverId != null;
    var replayPotter = state.replayPotterId;
    var replayPoints = state.replayPotPoints;
    var replayGiver = state.replayGiverId;
    var replayOffered = false;
    final replayFoul = foul && wasReplay;
    if (foul) {
      if (replayFoul) {
        scores[replayGiver!] = scores[replayGiver]! + foulPenalty;
      } else {
        scores[foulOffenderId] = scores[foulOffenderId]! - foulPenalty;
      }
      replayPotter = null;
      replayPoints = 0;
      replayGiver = null;
    } else if (recordedAction is ResolveMiss) {
      if (recordedAction.choice == MissChoice.replaceAndStrikerPlaysAgain) {
        replayPotter = actor;
        replayPoints = 0;
        replayGiver = nextId;
      } else {
        replayPotter = null;
        replayPoints = 0;
        replayGiver = null;
      }
    } else if (wasReplay &&
        (recordedAction is PotBall || recordedAction is PotMultipleReds)) {
      replayPoints += table.scores[0];
    } else if (wasReplay && recordedAction is MissedPot) {
      scores[replayGiver!] = scores[replayGiver]! - replayPoints;
      replayPotter = null;
      replayPoints = 0;
      replayGiver = null;
    } else if (recordedAction is PotBall || recordedAction is PotMultipleReds) {
      scores[actor] = scores[actor]! + table.scores[0];
    } else if (wasReplay &&
        (recordedAction is SafetyShot || result.completedFrames.isNotEmpty)) {
      // A replay attempt ends without a miss; no replay pot is awarded to the
      // replay taker, and the relationship ends with that visit.
      replayPotter = null;
      replayPoints = 0;
      replayGiver = null;
    }
    var index = table.striker == 0
        ? state.turnIndex
        : (state.turnIndex + 1) % state.turnOrder.length;
    if (recordedAction is ResolveMiss &&
        recordedAction.choice != MissChoice.opponentPlaysLie) {
      index = state.turnIndex;
    }
    if (recordedAction is ResolveMiss &&
        recordedAction.choice == MissChoice.opponentPlaysLie) {
      index = (state.turnIndex + 1) % state.turnOrder.length;
    }
    if (result.completedFrames.isNotEmpty) {
      final settled = PointsSettlementEngine.settleFrame(
        ledger,
        frameScores: scores,
        tDeductionPerPlayer: state.tDeductionPerPlayer,
        currencyCode: state.currencyCode,
        minorUnitsPerPoint: state.minorUnitsPerPoint,
      );
      if (settled is! PointsSettlementAccepted) {
        return PointsGameRejected((settled as PointsSettlementRejected).reason);
      }
      ledger = settled.state;
      table = FrameState.opening(breaker: 0);
    }
    final intermediate = state._copy(
      settlement: ledger,
      frameScores: scores,
      turnIndex: index,
      table: table,
      frameBoundary: state.table.frameOver || result.completedFrames.isNotEmpty,
      replayPotterId: replayPotter,
      replayPotPoints: replayPoints,
      replayGiverId: replayGiver,
      replayOffered: replayOffered,
    );
    final eventType = switch (recordedAction) {
      MarkBreakOff() => 'break_off',
      ResolveMiss() => 'foul_decision',
      _ => 'shot',
    };
    final eventPlayerId = recordedAction is MarkBreakOff
        ? state.events
              .firstWhere((event) => event.id == recordedAction.openingEventId)
              .playerId
        : recordedAction is ResolveMiss
        ? nextId
        : (foul ? foulOffenderId : actor);
    return _record(
      intermediate,
      eventType,
      eventPlayerId,
      action: recordedAction,
      details: {
        'pointsToStriker': shotPoints[0],
        'pointsToNext': shotPoints[1],
        'foulPenaltyPoints': foulPenalty,
        'foulPenaltyMinorUnits': foulPenalty * state.minorUnitsPerPoint,
        'automaticFoulValue': automaticPenalty,
        'confirmedFoulValue': foulPenalty,
        'freeBallTaken': recordedAction is DeclareFoul
            ? recordedAction.freeBallTaken
            : false,
        'currencyCode': state.currencyCode,
        'replayFoul': replayFoul,
        'replayGiverId': state.replayGiverId,
        'replayTakerId': wasReplay ? actor : null,
        'foulOffenderId': foul ? foulOffenderId : null,
        'replayDecision': recordedAction is ResolveMiss
            ? recordedAction.choice.name
            : null,
        'replayGiverForAttempt': replayGiver,
        'replayTakerForAttempt': replayPotter,
        'originalTableSnapshot':
            recordedAction is ResolveMiss &&
                recordedAction.choice ==
                    MissChoice.replaceAndStrikerPlaysAgain &&
                state.table.replaceFrom != null
            ? _tableSnapshotToJson(state.table.replaceFrom!)
            : null,
        'incomingDecision': recordedAction is DeclareFoul
            ? (recordedAction.andMiss ? 'replay' : 'current_position')
            : null,
        'replayPotPoints': recordedAction is MissedPot && wasReplay
            ? state.replayPotPoints
            : 0,
        'frameScoreChanges': {
          for (final entry in scores.entries)
            if (entry.value != state.frameScores[entry.key])
              entry.key: entry.value - state.frameScores[entry.key]!,
        },
      },
      eventId: id,
      now: now,
      shotDurationMs: shotDurationMs,
    );
  }

  static PointsGameResult changeRates(
    PointsGameState state, {
    required String currencyCode,
    required int minorUnitsPerPoint,
    required int tDeductionPerPlayer,
    String? eventId,
    DateTime? now,
  }) {
    final initialCurrencyCode =
        state.initialSnapshot['currencyCode'] as String? ?? state.currencyCode;
    if (state.matchEnded ||
        !state.frameBoundary ||
        currencyCode.trim().length != 3 ||
        currencyCode.trim().toUpperCase() !=
            initialCurrencyCode.trim().toUpperCase() ||
        minorUnitsPerPoint <= 0 ||
        tDeductionPerPlayer < 0) {
      return const PointsGameRejected(
        'Rates can change only between frames; the match currency is fixed.',
      );
    }
    if (tDeductionPerPlayer != state.tDeductionPerPlayer &&
        state.hasChangedTableBankRate) {
      return const PointsGameRejected(
        'The Table Bank rate can be changed prospectively only once per match.',
      );
    }
    final next = state._copy(
      currencyCode: initialCurrencyCode.toUpperCase(),
      minorUnitsPerPoint: minorUnitsPerPoint,
      tDeductionPerPlayer: tDeductionPerPlayer,
    );
    return _record(
      next,
      'rates_changed',
      null,
      details: {
        'currencyCode': next.currencyCode,
        'minorUnitsPerPoint': minorUnitsPerPoint,
        'tDeductionPerPlayer': tDeductionPerPlayer,
      },
      eventId: eventId,
      now: now,
    );
  }

  static PointsGameResult join(
    PointsGameState state, {
    required String id,
    required String name,
    String? eventId,
    DateTime? now,
  }) {
    if (state.matchEnded ||
        !state.frameBoundary ||
        name.trim().isEmpty ||
        state.participants.any((p) => p.id == id)) {
      return const PointsGameRejected(
        'Players can join only at a frame boundary with a unique identity.',
      );
    }
    final result = PointsSettlementEngine.joinPlayer(
      state.settlement,
      PointsPlayerBank(id: id, displayName: name.trim(), balance: 0),
    );
    if (result is! PointsSettlementAccepted) {
      return PointsGameRejected((result as PointsSettlementRejected).reason);
    }
    final occupiedSeats = {
      for (final participant in state.participants.where((p) => p.active))
        state.seatNumbers[participant.id]!,
    };
    final seatNumber = List<int>.generate(
      12,
      (index) => index + 1,
    ).firstWhere((seat) => !occupiedSeats.contains(seat));
    final next = state._copy(
      settlement: result.state,
      participants: [
        ...state.participants,
        PointsParticipant(id: id, name: name.trim()),
      ],
      seatOrder: [...state.seatOrder, id],
      seatNumbers: {...state.seatNumbers, id: seatNumber},
      frameScores: {...state.frameScores, id: 0},
      turnOrder: [...state.turnOrder, id],
    );
    return _record(
      next,
      'player_joined',
      id,
      details: {'name': name.trim()},
      eventId: eventId,
      now: now,
    );
  }

  static PointsGameResult leave(
    PointsGameState state, {
    required String playerId,
    String? eventId,
    DateTime? now,
  }) {
    if (state.matchEnded ||
        !state.frameBoundary ||
        state.settlement.activePlayers.length <= 2) {
      return const PointsGameRejected(
        'A player may leave only at a frame boundary while at least two players remain.',
      );
    }
    final player = state.settlement.activePlayers
        .where((p) => p.id == playerId)
        .firstOrNull;
    if (player == null) {
      return const PointsGameRejected('The player is not active.');
    }
    final removed = PointsSettlementEngine.departPlayer(
      state.settlement,
      playerId: playerId,
    );
    if (removed is! PointsSettlementAccepted) {
      return PointsGameRejected((removed as PointsSettlementRejected).reason);
    }
    final totals = <String, int>{};
    for (final entry in state.moneyTotalsByCurrency.entries) {
      totals[entry.key] = entry.value[playerId] ?? 0;
    }
    final departure = PointsDeparture(
      playerId: playerId,
      frameNumber: state.frameNumber,
      pointsBalance: player.balance,
      moneyByCurrency: Map.unmodifiable(totals),
    );
    final participants = [
      for (final p in state.participants)
        if (p.id == playerId)
          PointsParticipant(id: p.id, name: p.name, active: false)
        else
          p,
    ];
    final order = state.turnOrder.where((id) => id != playerId).toList();
    final next = state._copy(
      settlement: removed.state,
      participants: participants,
      departures: [...state.departures, departure],
      frameScores: Map.fromEntries(
        state.frameScores.entries.where((e) => e.key != playerId),
      ),
      turnOrder: order,
      turnIndex: 0,
    );
    return _record(
      next,
      'player_departed',
      playerId,
      details: departure.toJson(),
      eventId: eventId,
      now: now,
    );
  }

  static PointsGameResult startNextFrame(
    PointsGameState state, {
    String? eventId,
    DateTime? now,
  }) {
    if (!state.frameBoundary || state.matchEnded) {
      return const PointsGameRejected(
        'A frame must be complete before starting the next one.',
      );
    }
    final nextOrder = state.settlement.activePlayers.map((p) => p.id).toList();
    // The previous frame's highest scorer leads the next frame. Settlement
    // order ranks active players high-to-low, with ties stable.
    const breakerIndex = 0;
    final scores = {for (final p in nextOrder) p: 0};
    final next = state._copy(
      frameNumber: state.frameNumber + 1,
      frameScores: scores,
      turnOrder: nextOrder,
      turnIndex: breakerIndex,
      table: FrameState.opening(breaker: 0),
      frameBoundary: false,
      replayPotterId: null,
      replayPotPoints: 0,
      replayGiverId: null,
      replayOffered: false,
    );
    return _record(
      next,
      'frame_started',
      null,
      details: {'frameNumber': next.frameNumber},
      eventId: eventId,
      now: now,
    );
  }

  static PointsGameResult endMatch(
    PointsGameState state, {
    required int clubBillMinorUnits,
    required String currencyCode,
    String? eventId,
    DateTime? now,
  }) {
    if (!state.frameBoundary ||
        state.matchEnded ||
        clubBillMinorUnits < 0 ||
        currencyCode.trim().length != 3 ||
        currencyCode.trim().toUpperCase() != state.currencyCode.toUpperCase()) {
      return const PointsGameRejected(
        'End the match at a frame boundary and enter a valid club bill.',
      );
    }
    final allocation = const PointsClubBillAllocator().allocate(
      PointsClubBillInput(
        currencyCode: currencyCode.toUpperCase(),
        billMinorUnits: clubBillMinorUnits,
        playerMoneyBalances: {
          for (final player in state.settlement.activePlayers)
            player.id:
                state.moneyTotalsByCurrency[currencyCode
                    .toUpperCase()]?[player.id] ??
                0,
        },
      ),
    );
    if (allocation is PointsClubBillAllocationPending) {
      return PointsGameRejected(allocation.reason);
    }
    final next = state._copy(
      matchEnded: true,
      clubBillMinorUnits: clubBillMinorUnits,
      clubBillCurrency: currencyCode.toUpperCase(),
      clubBillAllocation: allocation,
    );
    return _record(
      next,
      'match_ended',
      null,
      details: {
        'clubBillMinorUnits': clubBillMinorUnits,
        'currencyCode': currencyCode.toUpperCase(),
        'allocation': allocation.toJson(),
      },
      eventId: eventId,
      now: now,
    );
  }

  static PointsGameResult undo(
    PointsGameState state, {
    String? eventId,
    DateTime? now,
  }) {
    final undone = {
      for (final e in state.events)
        if (e.isUndo) e.undoesEventId!,
    };
    final target = state.events.reversed
        .where((e) => !e.isUndo && !undone.contains(e.id))
        .firstOrNull;
    if (target == null) {
      return const PointsGameRejected('There is nothing to undo.');
    }
    final priorUndos = {...undone, target.id};
    var core = state.initialSnapshot;
    for (final event in state.events) {
      if (event.isUndo) {
        core = event.snapshotAfter;
      } else if (!priorUndos.contains(event.id)) {
        core = event.snapshotAfter;
      }
    }
    final restored = _fromCore(
      core,
      events: state.events,
      initialSnapshot: state.initialSnapshot,
    );
    return _record(
      restored,
      'undo',
      target.playerId,
      details: {'undoesEventId': target.id},
      eventId: eventId,
      now: now,
      undoesEventId: target.id,
    );
  }

  static PointsGameState replayEvents(PointsGameState source) {
    if (source.events.isEmpty) return source;
    var replayed = _fromCore(
      source.initialSnapshot,
      events: const [],
      initialSnapshot: source.initialSnapshot,
    );
    for (final event in source.events) {
      final result = switch (event.type) {
        ('shot' || 'break_off' || 'foul_decision') when event.action != null =>
          commit(
            replayed,
            event.action!,
            eventId: event.id,
            now: event.createdAt,
            shotDurationMs: event.shotDurationMs,
          ),
        'rates_changed' => changeRates(
          replayed,
          currencyCode: event.details['currencyCode']! as String,
          minorUnitsPerPoint: event.details['minorUnitsPerPoint']! as int,
          tDeductionPerPlayer: event.details['tDeductionPerPlayer']! as int,
          eventId: event.id,
          now: event.createdAt,
        ),
        'player_joined' => join(
          replayed,
          id: event.playerId!,
          name: event.details['name']! as String,
          eventId: event.id,
          now: event.createdAt,
        ),
        'player_departed' => leave(
          replayed,
          playerId: event.playerId!,
          eventId: event.id,
          now: event.createdAt,
        ),
        'frame_started' => startNextFrame(
          replayed,
          eventId: event.id,
          now: event.createdAt,
        ),
        'match_ended' => endMatch(
          replayed,
          clubBillMinorUnits: event.details['clubBillMinorUnits']! as int,
          currencyCode: event.details['currencyCode']! as String,
          eventId: event.id,
          now: event.createdAt,
        ),
        'undo' => undo(replayed, eventId: event.id, now: event.createdAt),
        _ => PointsGameRejected('Unsupported Points Mode event ${event.type}.'),
      };
      if (result is! PointsGameAccepted) {
        throw StateError(
          result is PointsGameRejected
              ? 'Points Mode event replay failed: ${result.reason}'
              : 'Points Mode event replay failed.',
        );
      }
      replayed = result.state;
    }
    return replayed;
  }

  static PointsGameResult _record(
    PointsGameState next,
    String type,
    String? playerId, {
    required Map<String, Object?> details,
    SnookerAction? action,
    String? eventId,
    DateTime? now,
    String? undoesEventId,
    int? shotDurationMs,
  }) {
    final id = eventId ?? newEntityId();
    if (next.events.any((e) => e.id == id)) {
      return const PointsGameRejected('This event was already recorded.');
    }
    final event = PointsGameEvent(
      id: id,
      index: next.events.length,
      frameNumber: next.frameNumber,
      type: type,
      playerId: playerId,
      createdAt: now ?? DateTime.now().toUtc(),
      details: Map.unmodifiable(details),
      snapshotAfter: Map.unmodifiable(next._coreJson()),
      action: action,
      shotDurationMs: shotDurationMs,
      undoesEventId: undoesEventId,
    );
    return PointsGameAccepted(next._copy(events: [...next.events, event]));
  }
}

PointsGameState _fromCore(
  Map<String, Object?> json, {
  required List<PointsGameEvent> events,
  required Map<String, Object?> initialSnapshot,
}) => PointsGameState(
  id: json['id']! as String,
  createdBy: json['createdBy']! as String,
  createdAt: DateTime.parse(json['createdAt']! as String),
  plannedFrames: json['plannedFrames']! as int,
  participants: [
    for (final p in json['participants'] as List)
      PointsParticipant.fromJson(_map(p)),
  ],
  seatOrder: List.unmodifiable([
    for (final id
        in json['seatOrder'] as List? ??
            [for (final p in json['participants'] as List) _map(p)['id']])
      id as String,
  ]),
  seatNumbers: _seatNumberMap(json),
  settlement: PointsSettlementState.fromJson(_map(json['settlement'])),
  frameNumber: json['frameNumber']! as int,
  frameScores: (json['frameScores'] as Map).map(
    (k, v) => MapEntry('$k', v as int),
  ),
  turnOrder: [for (final id in json['turnOrder'] as List) id as String],
  turnIndex: json['turnIndex']! as int,
  table: _frameFromJson(_map(json['table'])),
  frameBoundary: json['frameBoundary'] == true,
  matchEnded: json['matchEnded'] == true,
  currencyCode: json['currencyCode']! as String,
  minorUnitsPerPoint: json['minorUnitsPerPoint']! as int,
  tDeductionPerPlayer: json['tDeductionPerPlayer']! as int,
  departures: [
    for (final d in json['departures'] as List? ?? const [])
      PointsDeparture.fromJson(_map(d)),
  ],
  events: events,
  initialSnapshot: initialSnapshot,
  replayPotterId: json['replayPotterId'] as String?,
  replayPotPoints: json['replayPotPoints'] as int? ?? 0,
  replayGiverId: json['replayGiverId'] as String?,
  replayOffered: json['replayOffered'] == true,
  clubBillMinorUnits: json['clubBillMinorUnits'] as int?,
  clubBillCurrency: json['clubBillCurrency'] as String?,
  clubBillAllocation: json['clubBillAllocation'] == null
      ? null
      : PointsClubBillAllocation.fromJson(_map(json['clubBillAllocation'])),
);

Map<String, int> _seatNumberMap(Map<String, Object?> json) {
  final existing = json['seatNumbers'];
  if (existing is Map) {
    return Map.unmodifiable(
      existing.map((key, value) => MapEntry('$key', value as int)),
    );
  }
  final order =
      json['seatOrder'] as List? ??
      [for (final p in json['participants'] as List) _map(p)['id']];
  final participantRows = [
    for (final participant in json['participants'] as List)
      PointsParticipant.fromJson(_map(participant)),
  ];
  final byId = {
    for (final participant in participantRows) participant.id: participant,
  };
  final assigned = <String, int>{};
  final occupiedByActive = <int>{};
  for (var index = 0; index < order.length; index++) {
    final id = order[index] as String;
    final participant = byId[id];
    if (participant == null) continue;
    final preferred = index + 1;
    if (!participant.active) {
      assigned[id] = preferred <= 12 ? preferred : 1;
      continue;
    }
    final seat = preferred <= 12 && !occupiedByActive.contains(preferred)
        ? preferred
        : List<int>.generate(
            12,
            (seatIndex) => seatIndex + 1,
          ).firstWhere((candidate) => !occupiedByActive.contains(candidate));
    assigned[id] = seat;
    occupiedByActive.add(seat);
  }
  for (final participant in participantRows) {
    assigned.putIfAbsent(participant.id, () => 1);
  }
  return Map.unmodifiable(assigned);
}

Map<String, Object?> _map(Object? raw) =>
    (raw as Map).map((k, v) => MapEntry('$k', v));

/// Actions representing physical attempts whose scorer-entry elapsed time may
/// be recorded. Referee decisions and administrative markers are excluded.
bool isPointsTimedShotAction(SnookerAction action) => switch (action) {
  PotBall() ||
  PotMultipleReds() ||
  SafetyShot() ||
  MissedPot() ||
  DeclareFoul() ||
  AccidentalMovement() ||
  MarkSnookerLaid() ||
  RecordEscapeAttempt() => true,
  _ => false,
};

Map<String, Object?> _frameToJson(FrameState f) => {
  'reds': f.reds,
  'nextColourIndex': f.nextColourIndex,
  'coloursPhase': f.coloursPhase,
  'awaitingColour': f.awaitingColour,
  'respottedBlack': f.respottedBlack,
  'blackOnTable': f.blackOnTable,
  'striker': f.striker,
  'breaker': f.breaker,
  'scores': f.scores,
  'currentBreak': f.currentBreak,
  'frameHighestBreak': f.frameHighestBreak,
  'cueBallInHand': f.cueBallInHand,
  'touching': f.touching?.name,
  'freeBall': f.freeBall,
  'nominated': f.nominated?.name,
  'flukeArmed': f.flukeArmed,
  'snookerInPlay': f.snookerInPlay,
  'pending': f.pending.name,
  'frameOver': f.frameOver,
  'frameWinner': f.frameWinner,
  'endReason': f.endReason,
  'replaceFrom': f.replaceFrom == null
      ? null
      : _tableSnapshotToJson(f.replaceFrom!),
  'offenderSlot': f.offenderSlot,
};
FrameState _frameFromJson(Map<String, Object?> j) =>
    FrameState.opening(breaker: j['breaker'] as int? ?? 0).copy(
      reds: j['reds'] as int? ?? 15,
      nextColourIndex: j['nextColourIndex'] as int? ?? 0,
      coloursPhase: j['coloursPhase'] == true,
      awaitingColour: j['awaitingColour'] == true,
      respottedBlack: j['respottedBlack'] == true,
      blackOnTable: j['blackOnTable'] != false,
      striker: j['striker'] as int? ?? 0,
      scores: [
        for (final s in j['scores'] as List? ?? const [0, 0]) s as int,
      ],
      currentBreak: j['currentBreak'] as int? ?? 0,
      frameHighestBreak: j['frameHighestBreak'] as int? ?? 0,
      cueBallInHand: j['cueBallInHand'] == true,
      touching: j['touching'] == null
          ? null
          : SnookerBall.values.byName(j['touching']! as String),
      freeBall: j['freeBall'] == true,
      nominated: j['nominated'] == null
          ? null
          : SnookerBall.values.byName(j['nominated']! as String),
      flukeArmed: j['flukeArmed'] == true,
      snookerInPlay: j['snookerInPlay'] == true,
      pending: RefereeDecision.values.byName(j['pending'] as String? ?? 'none'),
      frameOver: j['frameOver'] == true,
      frameWinner: j['frameWinner'] as int?,
      endReason: j['endReason'] as String?,
      replaceFrom: j['replaceFrom'] == null
          ? null
          : _tableSnapshotFromJson(_map(j['replaceFrom'])),
      offenderSlot: j['offenderSlot'] as int?,
    );
Map<String, Object?> _tableSnapshotToJson(TableSnapshot t) => {
  'reds': t.reds,
  'nextColourIndex': t.nextColourIndex,
  'coloursPhase': t.coloursPhase,
  'awaitingColour': t.awaitingColour,
  'respottedBlack': t.respottedBlack,
  'blackOnTable': t.blackOnTable,
  'striker': t.striker,
  'cueBallInHand': t.cueBallInHand,
  'touching': t.touching?.name,
  'freeBall': t.freeBall,
  'nominated': t.nominated?.name,
  'flukeArmed': t.flukeArmed,
  'snookerInPlay': t.snookerInPlay,
};
TableSnapshot _tableSnapshotFromJson(Map<String, Object?> j) => TableSnapshot(
  reds: j['reds']! as int,
  nextColourIndex: j['nextColourIndex']! as int,
  coloursPhase: j['coloursPhase'] == true,
  awaitingColour: j['awaitingColour'] == true,
  respottedBlack: j['respottedBlack'] == true,
  blackOnTable: j['blackOnTable'] == true,
  striker: j['striker']! as int,
  cueBallInHand: j['cueBallInHand'] == true,
  touching: j['touching'] == null
      ? null
      : SnookerBall.values.byName(j['touching']! as String),
  freeBall: j['freeBall'] == true,
  nominated: j['nominated'] == null
      ? null
      : SnookerBall.values.byName(j['nominated']! as String),
  flukeArmed: j['flukeArmed'] == true,
  snookerInPlay: j['snookerInPlay'] == true,
);
const _keep = Object();
