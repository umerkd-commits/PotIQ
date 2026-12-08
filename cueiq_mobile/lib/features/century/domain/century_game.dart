import 'dart:math';

enum CenturyBall { yellow, green, brown, blue, pink, black, red }

extension CenturyBallValue on CenturyBall {
  int get points => switch (this) {
    CenturyBall.yellow => 2,
    CenturyBall.green => 3,
    CenturyBall.brown => 4,
    CenturyBall.blue => 5,
    CenturyBall.pink => 6,
    CenturyBall.black => 7,
    CenturyBall.red => 10,
  };

  String get label => switch (this) {
    CenturyBall.yellow => 'Yellow',
    CenturyBall.green => 'Green',
    CenturyBall.brown => 'Brown',
    CenturyBall.blue => 'Blue',
    CenturyBall.pink => 'Pink',
    CenturyBall.black => 'Black',
    CenturyBall.red => 'Red',
  };

  bool get isColour => this != CenturyBall.red;
}

enum CenturyTargetMode { common, individual }

class CenturyPlayerState {
  const CenturyPlayerState({
    required this.id,
    required this.name,
    required this.target,
    this.score = 0,
    this.completed = false,
  });

  final String id;
  final String name;
  final int target;
  final int score;
  final bool completed;
  int get pointsRemaining => target - score;

  CenturyPlayerState copyWith({int? score, bool? completed}) =>
      CenturyPlayerState(
        id: id,
        name: name,
        target: target,
        score: score ?? this.score,
        completed: completed ?? this.completed,
      );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'target': target,
    'score': score,
    'completed': completed,
  };

  factory CenturyPlayerState.fromJson(Map<String, Object?> json) =>
      CenturyPlayerState(
        id: json['id']! as String,
        name: json['name']! as String,
        target: json['target']! as int,
        score: json['score']! as int,
        completed: json['completed'] == true,
      );
}

class CenturyEvent {
  CenturyEvent({
    required this.id,
    required this.index,
    required this.type,
    required this.createdAt,
    required this.actorId,
    required Map<String, Object?> details,
    Map<String, Object?>? action,
    this.undoesEventId,
    this.shotDurationMs,
    Map<String, Object?> snapshotAfter = const {},
  }) : details = _immutableMap(details),
       action = action == null ? null : _immutableMap(action),
       snapshotAfter = _immutableMap(snapshotAfter);

  final String id;
  final int index;
  final String type;
  final DateTime createdAt;
  final String? actorId;
  final Map<String, Object?> details;
  final Map<String, Object?>? action;
  final String? undoesEventId;

  /// Event-entry elapsed time for one physical pot, miss, or foul action.
  final int? shotDurationMs;
  final Map<String, Object?> snapshotAfter;
  bool get isUndo => undoesEventId != null;

  Map<String, Object?> toJson() => {
    'id': id,
    'index': index,
    'type': type,
    'createdAt': createdAt.toIso8601String(),
    'actorId': actorId,
    'details': details,
    'action': action,
    'undoesEventId': undoesEventId,
    'shotDurationMs': shotDurationMs,
    'snapshotAfter': snapshotAfter,
  };

  factory CenturyEvent.fromJson(Map<String, Object?> json) => CenturyEvent(
    id: json['id']! as String,
    index: json['index']! as int,
    type: json['type']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
    actorId: json['actorId'] as String?,
    details: _map(json['details']),
    action: json['action'] == null ? null : _map(json['action']),
    undoesEventId: json['undoesEventId'] as String?,
    shotDurationMs: json['shotDurationMs'] as int?,
    snapshotAfter: _map(json['snapshotAfter']),
  );
}

class CenturyMatchState {
  CenturyMatchState({
    required this.id,
    required this.createdBy,
    required this.createdAt,
    required this.targetMode,
    required this.commonTarget,
    required this.redInPlay,
    required List<CenturyPlayerState> players,
    required List<String> turnOrder,
    required this.turnIndex,
    required Set<CenturyBall> coloursOnTable,
    required this.redOnTable,
    required this.pendingYellowDecision,
    required this.pendingYellowActorId,
    required this.currentVisitPoints,
    required this.matchEnded,
    required this.loserId,
    required List<CenturyEvent> events,
    required Map<String, Object?> initialSnapshot,
  }) : players = List.unmodifiable(players),
       turnOrder = List.unmodifiable(turnOrder),
       coloursOnTable = Set.unmodifiable(coloursOnTable),
       events = List.unmodifiable(events),
       initialSnapshot = _immutableMap(initialSnapshot);

  static const rulesVersion = 'century-v1';
  final String id;
  final String createdBy;
  final DateTime createdAt;
  final CenturyTargetMode targetMode;
  final int? commonTarget;
  final bool redInPlay;
  final List<CenturyPlayerState> players;
  final List<String> turnOrder;
  final int turnIndex;
  final Set<CenturyBall> coloursOnTable;
  final bool redOnTable;
  final bool pendingYellowDecision;
  final String? pendingYellowActorId;
  final int currentVisitPoints;
  final bool matchEnded;
  final String? loserId;
  final List<CenturyEvent> events;
  final Map<String, Object?> initialSnapshot;

  CenturyPlayerState? get currentPlayer => playerAtTurn(turnIndex);

  CenturyPlayerState? playerAtTurn(int fromIndex) {
    if (matchEnded || players.every((player) => player.completed)) return null;
    for (var offset = 0; offset < turnOrder.length; offset++) {
      final index = (fromIndex + offset) % turnOrder.length;
      final player = playerById(turnOrder[index]);
      if (player != null && !player.completed) return player;
    }
    return null;
  }

  CenturyPlayerState? playerById(String id) {
    for (final player in players) {
      if (player.id == id) return player;
    }
    return null;
  }

  int? turnPosition(String id) {
    final index = turnOrder.indexOf(id);
    return index < 0 ? null : index + 1;
  }

  int get completedCount => players.where((player) => player.completed).length;

  List<CenturyEvent> get effectiveEvents {
    final undoneIds = {
      for (final event in events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    return List.unmodifiable(
      events.where((event) => !event.isUndo && !undoneIds.contains(event.id)),
    );
  }

  Map<String, Object?> _coreJson() => {
    'id': id,
    'createdBy': createdBy,
    'createdAt': createdAt.toIso8601String(),
    'rulesVersion': rulesVersion,
    'targetMode': targetMode.name,
    'commonTarget': commonTarget,
    'redInPlay': redInPlay,
    'players': [for (final player in players) player.toJson()],
    'turnOrder': turnOrder,
    'turnIndex': turnIndex,
    'coloursOnTable': coloursOnTable.map((ball) => ball.name).toList(),
    'redOnTable': redOnTable,
    'pendingYellowDecision': pendingYellowDecision,
    'pendingYellowActorId': pendingYellowActorId,
    'currentVisitPoints': currentVisitPoints,
    'matchEnded': matchEnded,
    'loserId': loserId,
  };

  Map<String, Object?> toJson() => {
    ..._coreJson(),
    'events': [for (final event in events) event.toJson()],
    'initialSnapshot': initialSnapshot,
  };

  factory CenturyMatchState.fromJson(Map<String, Object?> json) => _fromCore(
    json,
    events: [
      for (final item in json['events'] as List? ?? const [])
        CenturyEvent.fromJson(_map(item)),
    ],
    initialSnapshot: _map(json['initialSnapshot']),
  );

  static CenturyMatchState _fromCore(
    Map<String, Object?> json, {
    List<CenturyEvent> events = const [],
    Map<String, Object?>? initialSnapshot,
  }) {
    if (json['rulesVersion'] != rulesVersion) {
      throw const FormatException('Unsupported Century rules version.');
    }
    final rawTargetMode = json['targetMode'] as String?;
    final targetMode = CenturyTargetMode.values.firstWhere(
      (value) => value.name == rawTargetMode,
      orElse: () => throw const FormatException('Invalid Century target mode.'),
    );
    final state = CenturyMatchState(
      id: json['id']! as String,
      createdBy: json['createdBy']! as String,
      createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
      targetMode: targetMode,
      commonTarget: json['commonTarget'] as int?,
      redInPlay: json['redInPlay'] == true,
      players: [
        for (final player in json['players'] as List)
          CenturyPlayerState.fromJson(_map(player)),
      ],
      turnOrder: (json['turnOrder'] as List).cast<String>(),
      turnIndex: json['turnIndex']! as int,
      coloursOnTable: {
        for (final name in json['coloursOnTable'] as List)
          CenturyBall.values.byName(name as String),
      },
      redOnTable: json['redOnTable'] == true,
      pendingYellowDecision: json['pendingYellowDecision'] == true,
      pendingYellowActorId: json['pendingYellowActorId'] as String?,
      currentVisitPoints: json['currentVisitPoints']! as int,
      matchEnded: json['matchEnded'] == true,
      loserId: json['loserId'] as String?,
      events: events,
      initialSnapshot: initialSnapshot ?? const {},
    );
    _validateCoreState(state);
    return state;
  }

  CenturyMatchState _copy({
    List<CenturyPlayerState>? players,
    int? turnIndex,
    Set<CenturyBall>? coloursOnTable,
    bool? redOnTable,
    bool? pendingYellowDecision,
    Object? pendingYellowActorId = _unset,
    int? currentVisitPoints,
    bool? matchEnded,
    Object? loserId = _unset,
    List<CenturyEvent>? events,
    Map<String, Object?>? initialSnapshot,
  }) => CenturyMatchState(
    id: id,
    createdBy: createdBy,
    createdAt: createdAt,
    targetMode: targetMode,
    commonTarget: commonTarget,
    redInPlay: redInPlay,
    players: players ?? this.players,
    turnOrder: turnOrder,
    turnIndex: turnIndex ?? this.turnIndex,
    coloursOnTable: coloursOnTable ?? this.coloursOnTable,
    redOnTable: redOnTable ?? this.redOnTable,
    pendingYellowDecision: pendingYellowDecision ?? this.pendingYellowDecision,
    pendingYellowActorId: identical(pendingYellowActorId, _unset)
        ? this.pendingYellowActorId
        : pendingYellowActorId as String?,
    currentVisitPoints: currentVisitPoints ?? this.currentVisitPoints,
    matchEnded: matchEnded ?? this.matchEnded,
    loserId: identical(loserId, _unset) ? this.loserId : loserId as String?,
    events: events ?? this.events,
    initialSnapshot: initialSnapshot ?? this.initialSnapshot,
  );

  factory CenturyMatchState.start({
    required String id,
    required String createdBy,
    required List<({String id, String name, int target})> players,
    required CenturyTargetMode targetMode,
    int? commonTarget,
    required bool redInPlay,
    DateTime? now,
    Random? random,
  }) {
    if (id.isEmpty ||
        createdBy.isEmpty ||
        players.length < 2 ||
        players.length > 10 ||
        players.any(
          (player) =>
              player.id.trim().isEmpty ||
              player.name.trim().isEmpty ||
              player.target <= 0,
        ) ||
        players.map((player) => player.id).toSet().length != players.length ||
        (targetMode == CenturyTargetMode.common &&
            (commonTarget == null ||
                commonTarget <= 0 ||
                players.any((player) => player.target != commonTarget))) ||
        (targetMode == CenturyTargetMode.individual && commonTarget != null)) {
      throw ArgumentError(
        'Century needs 2–10 players and a valid target for each.',
      );
    }
    final participants = [
      for (final player in players)
        CenturyPlayerState(
          id: player.id,
          name: player.name.trim(),
          target: player.target,
        ),
    ];
    final order = [for (final player in participants) player.id]
      ..shuffle(random ?? Random.secure());
    final state = CenturyMatchState(
      id: id,
      createdBy: createdBy,
      createdAt: (now ?? DateTime.now()).toUtc(),
      targetMode: targetMode,
      commonTarget: commonTarget,
      redInPlay: redInPlay,
      players: participants,
      turnOrder: order,
      turnIndex: 0,
      coloursOnTable: CenturyBall.values.where((ball) => ball.isColour).toSet(),
      redOnTable: redInPlay,
      pendingYellowDecision: false,
      pendingYellowActorId: null,
      currentVisitPoints: 0,
      matchEnded: false,
      loserId: null,
      events: const [],
      initialSnapshot: const {},
    );
    return state._copy(initialSnapshot: state._coreJson());
  }
}

sealed class CenturyAction {
  const CenturyAction();
}

class CenturyPot extends CenturyAction {
  const CenturyPot(this.ball);
  final CenturyBall ball;
}

class CenturyMiss extends CenturyAction {
  const CenturyMiss();
}

class CenturyRedMiss extends CenturyAction {
  const CenturyRedMiss();
}

class CenturyFoul extends CenturyAction {
  const CenturyFoul({this.ballInvolved});
  final CenturyBall? ballInvolved;
}

class CenturyYellowDecision extends CenturyAction {
  const CenturyYellowDecision({required this.respotColours});
  final bool respotColours;
}

class CenturyEndMatch extends CenturyAction {
  const CenturyEndMatch();
}

class CenturyUndo extends CenturyAction {
  const CenturyUndo();
}

sealed class CenturyResult {
  const CenturyResult();
}

class CenturyAccepted extends CenturyResult {
  const CenturyAccepted(this.state);
  final CenturyMatchState state;
}

class CenturyRejected extends CenturyResult {
  const CenturyRejected(this.reason);
  final String reason;
}

class CenturyEngine {
  const CenturyEngine._();

  static CenturyResult apply(
    CenturyMatchState state,
    CenturyAction action, {
    required String eventId,
    DateTime? now,
    int? shotDurationMs,
  }) {
    if (shotDurationMs != null &&
        (shotDurationMs < 0 || !isCenturyTimedAction(action))) {
      return const CenturyRejected(
        'Event-entry elapsed time must be non-negative and attached to a physical action.',
      );
    }
    if (eventId.isEmpty || state.events.any((event) => event.id == eventId)) {
      return const CenturyRejected(
        'This event identifier is invalid or repeated.',
      );
    }
    if (action is CenturyUndo) return _undo(state, eventId, now);
    final reduced = _reduce(state, action);
    if (reduced.$1 != null) return CenturyRejected(reduced.$1!);
    final next = reduced.$2!;
    final actor = switch (action) {
      CenturyYellowDecision() => state.pendingYellowActorId,
      CenturyEndMatch() => null,
      _ => state.currentPlayer?.id,
    };
    final details = _eventDetails(state, next, action);
    final event = CenturyEvent(
      id: eventId,
      index: state.events.length,
      type: _eventType(action, next),
      createdAt: (now ?? DateTime.now()).toUtc(),
      actorId: actor,
      details: details,
      action: _actionToJson(action),
      shotDurationMs: shotDurationMs,
      snapshotAfter: next._coreJson(),
    );
    return CenturyAccepted(next._copy(events: [...state.events, event]));
  }

  static CenturyResult _undo(
    CenturyMatchState state,
    String eventId,
    DateTime? now,
  ) {
    final undone = {
      for (final event in state.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    CenturyEvent? target;
    for (final event in state.events.reversed) {
      if (!event.isUndo && !undone.contains(event.id)) {
        target = event;
        break;
      }
    }
    if (target == null) {
      return const CenturyRejected('There is no action to undo.');
    }
    final event = CenturyEvent(
      id: eventId,
      index: state.events.length,
      type: 'undo',
      createdAt: (now ?? DateTime.now()).toUtc(),
      actorId: target.actorId,
      details: {'undidType': target.type},
      undoesEventId: target.id,
      snapshotAfter: const {},
    );
    final activeEvents = [
      for (final item in state.events)
        if (!item.isUndo && !undone.contains(item.id) && item.id != target.id)
          item,
    ];
    final undoneState = _project(state.initialSnapshot, activeEvents);
    return CenturyAccepted(
      undoneState._copy(
        events: [
          ...state.events,
          event.copyWithSnapshot(undoneState._coreJson()),
        ],
      ),
    );
  }

  /// Rebuilds the current projection from the immutable setup snapshot and the
  /// ordered action log, respecting explicit undo events.
  static CenturyMatchState replay(
    CenturyMatchState source, {
    List<CenturyEvent>? events,
  }) {
    final log = events ?? source.events;
    final ids = <String>{};
    var state = CenturyMatchState._fromCore(
      source.initialSnapshot,
      initialSnapshot: source.initialSnapshot,
    );
    final active = <CenturyEvent>[];
    final undone = <String>{};
    for (var index = 0; index < log.length; index++) {
      final event = log[index];
      if (event.index != index || event.id.isEmpty || !ids.add(event.id)) {
        throw const FormatException(
          'Century event ordering or identity is invalid.',
        );
      }
      if (event.shotDurationMs != null &&
          (event.shotDurationMs! < 0 ||
              event.action == null ||
              !isCenturyTimedAction(_actionFromJson(event.action!)))) {
        throw const FormatException(
          'Century event timing must be attached to a physical action.',
        );
      }
      if (event.isUndo) {
        final target = event.undoesEventId!;
        final matches = active.where((candidate) => candidate.id == target);
        final targetEvent = matches.isEmpty ? null : matches.first;
        if (targetEvent == null ||
            event.actorId != targetEvent.actorId ||
            event.details['undidType'] != targetEvent.type ||
            !undone.add(target)) {
          throw const FormatException(
            'Century event log contains an invalid undo.',
          );
        }
        active.removeWhere((candidate) => candidate.id == target);
        state = _project(source.initialSnapshot, active);
        if (!_sameJson(event.snapshotAfter, state._coreJson())) {
          throw const FormatException(
            'Century undo snapshot does not match its event log.',
          );
        }
        continue;
      }
      final map = event.action;
      if (map == null) {
        throw const FormatException('Century action is missing.');
      }
      final parsed = _actionFromJson(map);
      final expectedActor = switch (parsed) {
        CenturyYellowDecision() => state.pendingYellowActorId,
        CenturyEndMatch() => null,
        _ => state.currentPlayer?.id,
      };
      if (event.actorId != expectedActor) {
        throw const FormatException(
          'Century event actor does not match the active player.',
        );
      }
      final result = _reduce(state, parsed);
      if (result.$1 != null) {
        throw FormatException(
          'Century event ${event.id} cannot be replayed: ${result.$1}',
        );
      }
      final before = state;
      state = result.$2!;
      if (event.type != _eventType(parsed, state) ||
          !_sameJson(event.details, _eventDetails(before, state, parsed)) ||
          !_sameJson(event.snapshotAfter, state._coreJson())) {
        throw const FormatException(
          'Century event audit data does not match its action.',
        );
      }
      active.add(event);
    }
    return state._copy(events: List.unmodifiable(log));
  }

  static CenturyMatchState _project(
    Map<String, Object?> initial,
    List<CenturyEvent> events,
  ) {
    var state = CenturyMatchState._fromCore(initial, initialSnapshot: initial);
    for (final event in events) {
      if (event.action == null) continue;
      final result = _reduce(state, _actionFromJson(event.action!));
      if (result.$1 != null) {
        throw FormatException('Century event ${event.id} cannot be replayed.');
      }
      state = result.$2!;
    }
    return state;
  }

  static (String?, CenturyMatchState?) _reduce(
    CenturyMatchState state,
    CenturyAction action,
  ) {
    if (state.matchEnded && !state.pendingYellowDecision) {
      return ('This Century match has ended.', null);
    }
    if (state.pendingYellowDecision && action is! CenturyYellowDecision) {
      return ('Choose whether to respot the colours first.', null);
    }
    if (action is CenturyYellowDecision) {
      if (!state.pendingYellowDecision) {
        return ('There is no yellow respot decision pending.', null);
      }
      return (
        null,
        state._copy(
          coloursOnTable: action.respotColours
              ? CenturyBall.values.where((ball) => ball.isColour).toSet()
              : CenturyBall.values
                    .where(
                      (ball) => ball.isColour && ball != CenturyBall.yellow,
                    )
                    .toSet(),
          pendingYellowDecision: false,
          pendingYellowActorId: null,
        ),
      );
    }
    if (action is CenturyEndMatch) {
      return (
        null,
        state._copy(matchEnded: true, currentVisitPoints: 0, loserId: null),
      );
    }
    final player = state.currentPlayer;
    if (player == null) return ('There is no active player.', null);

    if (action is CenturyPot) {
      if (action.ball == CenturyBall.red) {
        if (!state.redInPlay || !state.redOnTable) {
          return ('There is no red ball in play.', null);
        }
      } else if (!state.coloursOnTable.contains(action.ball)) {
        return ('${action.ball.label} is not on the table.', null);
      }
      final score = player.score + action.ball.points;
      if (score > player.target) {
        return (
          'This pot would exceed the target. Record the Century foul explicitly.',
          null,
        );
      }
      final completed = score == player.target;
      final players = [
        for (final candidate in state.players)
          if (candidate.id == player.id)
            candidate.copyWith(score: score, completed: completed)
          else
            candidate,
      ];
      final colours = Set<CenturyBall>.from(state.coloursOnTable);
      if (action.ball == CenturyBall.yellow) colours.remove(CenturyBall.yellow);
      final redOnTable = action.ball == CenturyBall.red
          ? false
          : state.redOnTable;
      final activePlayers = players
          .where((candidate) => !candidate.completed)
          .toList();
      final lastPlayerLoses = completed && activePlayers.length == 1;
      final nextIndex = completed
          ? _nextIndex(players, state.turnOrder, state.turnIndex + 1)
          : state.turnIndex;
      return (
        null,
        state._copy(
          players: players,
          turnIndex: nextIndex,
          coloursOnTable: colours,
          redOnTable: redOnTable,
          pendingYellowDecision: action.ball == CenturyBall.yellow,
          pendingYellowActorId: action.ball == CenturyBall.yellow
              ? player.id
              : null,
          currentVisitPoints: completed || lastPlayerLoses
              ? 0
              : state.currentVisitPoints + action.ball.points,
          matchEnded: lastPlayerLoses,
          loserId: lastPlayerLoses ? activePlayers.single.id : null,
        ),
      );
    }
    if (action is CenturyMiss) {
      return (
        null,
        state._copy(
          turnIndex: _nextIndex(
            state.players,
            state.turnOrder,
            state.turnIndex + 1,
          ),
          currentVisitPoints: 0,
        ),
      );
    }
    if (action is CenturyRedMiss) {
      if (!state.redInPlay || !state.redOnTable) {
        return ('There is no red ball in play to miss.', null);
      }
      final players = [
        for (final candidate in state.players)
          if (candidate.id == player.id)
            candidate.copyWith(score: candidate.score - 10)
          else
            candidate,
      ];
      return (
        null,
        state._copy(
          players: players,
          turnIndex: _nextIndex(players, state.turnOrder, state.turnIndex + 1),
          currentVisitPoints: 0,
        ),
      );
    }
    if (action is CenturyFoul) {
      final penalty = max(4, action.ballInvolved?.points ?? 0);
      final players = [
        for (final candidate in state.players)
          if (candidate.id == player.id)
            candidate.copyWith(score: candidate.score - penalty)
          else
            candidate,
      ];
      return (
        null,
        state._copy(
          players: players,
          turnIndex: _nextIndex(players, state.turnOrder, state.turnIndex + 1),
          currentVisitPoints: 0,
        ),
      );
    }
    return ('This Century action is not supported.', null);
  }

  static int _nextIndex(
    List<CenturyPlayerState> players,
    List<String> order,
    int fromIndex,
  ) {
    for (var offset = 0; offset < order.length; offset++) {
      final index = (fromIndex + offset) % order.length;
      final id = order[index];
      if (players.any((player) => player.id == id && !player.completed)) {
        return index;
      }
    }
    return (fromIndex % order.length);
  }

  static String _eventType(CenturyAction action, CenturyMatchState next) =>
      switch (action) {
        CenturyPot(:final ball) =>
          next.matchEnded
              ? 'target_reached_match_end'
              : ball == CenturyBall.yellow
              ? 'yellow_pot'
              : 'pot',
        CenturyMiss() => 'miss',
        CenturyRedMiss() => 'red_miss',
        CenturyFoul() => 'foul',
        CenturyYellowDecision() => 'yellow_respot_decision',
        CenturyEndMatch() => 'match_ended',
        CenturyUndo() => 'undo',
      };

  static Map<String, Object?> _eventDetails(
    CenturyMatchState before,
    CenturyMatchState after,
    CenturyAction action,
  ) {
    final actorId = before.currentPlayer?.id;
    final beforePlayer = actorId == null ? null : before.playerById(actorId);
    final afterPlayer = actorId == null ? null : after.playerById(actorId);
    final nextPlayer = after.currentPlayer;
    return switch (action) {
      CenturyPot(:final ball) => {
        'ball': ball.name,
        'points': ball.points,
        'respotOnOriginalSpot': ball.isColour && ball != CenturyBall.yellow,
        'scoreBefore': beforePlayer?.score,
        'scoreAfter': afterPlayer?.score,
        'targetReached': afterPlayer?.completed == true,
        'automaticMatchEnd': after.matchEnded,
        'loserId': after.loserId,
        'nextPlayerId': afterPlayer?.completed == true ? nextPlayer?.id : null,
      },
      CenturyMiss() => {'nextPlayerId': nextPlayer?.id},
      CenturyRedMiss() => {
        'penalty': 10,
        'scoreAfter': afterPlayer?.score,
        'nextPlayerId': nextPlayer?.id,
      },
      CenturyFoul(:final ballInvolved) => {
        'ballInvolved': ballInvolved?.name,
        'penalty': max(4, ballInvolved?.points ?? 0),
        'scoreAfter': afterPlayer?.score,
        'nextPlayerId': nextPlayer?.id,
      },
      CenturyYellowDecision(:final respotColours) => {
        'respotColours': respotColours,
        'coloursReturned': respotColours ? 6 : 0,
      },
      CenturyEndMatch() => {
        'finalScores': {
          for (final player in before.players) player.id: player.score,
        },
      },
      CenturyUndo() => const <String, Object?>{},
    };
  }
}

Map<String, Object?> _actionToJson(CenturyAction action) => switch (action) {
  CenturyPot(:final ball) => {'type': 'pot', 'ball': ball.name},
  CenturyMiss() => const {'type': 'miss'},
  CenturyRedMiss() => const {'type': 'red_miss'},
  CenturyFoul(:final ballInvolved) => {
    'type': 'foul',
    'ballInvolved': ballInvolved?.name,
  },
  CenturyYellowDecision(:final respotColours) => {
    'type': 'yellow_decision',
    'respotColours': respotColours,
  },
  CenturyEndMatch() => const {'type': 'end_match'},
  CenturyUndo() => const {'type': 'undo'},
};

CenturyAction _actionFromJson(Map<String, Object?> json) =>
    switch (json['type'] as String?) {
      'pot' => CenturyPot(CenturyBall.values.byName(json['ball']! as String)),
      'miss' => const CenturyMiss(),
      'red_miss' => const CenturyRedMiss(),
      'foul' => CenturyFoul(
        ballInvolved: json['ballInvolved'] == null
            ? null
            : CenturyBall.values.byName(json['ballInvolved']! as String),
      ),
      'yellow_decision' => CenturyYellowDecision(
        respotColours: json['respotColours'] == true,
      ),
      'end_match' => const CenturyEndMatch(),
      _ => throw const FormatException('Unknown Century event action.'),
    };

Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, value) => MapEntry('$key', value));

Map<String, Object?> _immutableMap(Map<String, Object?> value) =>
    Map.unmodifiable({
      for (final entry in value.entries)
        entry.key: _immutableValue(entry.value),
    });

Object? _immutableValue(Object? value) {
  if (value is Map) {
    return Map.unmodifiable({
      for (final entry in value.entries)
        '${entry.key}': _immutableValue(entry.value),
    });
  }
  if (value is List) {
    return List.unmodifiable(value.map(_immutableValue));
  }
  return value;
}

bool _sameJson(Object? first, Object? second) {
  if (first is Map && second is Map) {
    if (first.length != second.length ||
        first.keys.any((key) => !second.containsKey(key))) {
      return false;
    }
    return first.keys.every((key) => _sameJson(first[key], second[key]));
  }
  if (first is List && second is List) {
    if (first.length != second.length) return false;
    for (var index = 0; index < first.length; index++) {
      if (!_sameJson(first[index], second[index])) return false;
    }
    return true;
  }
  return first == second;
}

void _validateCoreState(CenturyMatchState state) {
  final playerIds = state.players.map((player) => player.id).toSet();
  if (state.id.isEmpty ||
      state.createdBy.isEmpty ||
      state.players.length < 2 ||
      state.players.length > 10 ||
      playerIds.length != state.players.length ||
      state.players.any(
        (player) =>
            player.id.trim().isEmpty ||
            player.name.trim().isEmpty ||
            player.target <= 0 ||
            player.score > player.target ||
            player.completed != (player.score == player.target),
      ) ||
      state.turnOrder.length != state.players.length ||
      state.turnOrder.toSet().length != state.turnOrder.length ||
      !state.turnOrder.toSet().containsAll(playerIds) ||
      state.turnIndex < 0 ||
      state.turnIndex >= state.turnOrder.length ||
      state.currentVisitPoints < 0 ||
      (!state.redInPlay && state.redOnTable) ||
      (state.targetMode == CenturyTargetMode.common &&
          (state.commonTarget == null ||
              state.commonTarget! <= 0 ||
              state.players.any(
                (player) => player.target != state.commonTarget,
              ))) ||
      (state.targetMode == CenturyTargetMode.individual &&
          state.commonTarget != null) ||
      (state.pendingYellowDecision &&
          (state.pendingYellowActorId == null ||
              !playerIds.contains(state.pendingYellowActorId) ||
              state.coloursOnTable.contains(CenturyBall.yellow))) ||
      (!state.pendingYellowDecision && state.pendingYellowActorId != null) ||
      (state.loserId != null &&
          (!state.matchEnded ||
              !playerIds.contains(state.loserId) ||
              state.playerById(state.loserId!)!.completed ||
              state.players.any(
                (player) => player.id != state.loserId && !player.completed,
              )))) {
    throw const FormatException('Century match snapshot is invalid.');
  }
  final allowedColours = CenturyBall.values
      .where((ball) => ball.isColour)
      .toSet();
  if (!allowedColours.containsAll(state.coloursOnTable)) {
    throw const FormatException(
      'Century table snapshot contains an invalid ball.',
    );
  }
}

const Object _unset = Object();

extension on CenturyEvent {
  CenturyEvent copyWithSnapshot(Map<String, Object?> value) => CenturyEvent(
    id: id,
    index: index,
    type: type,
    createdAt: createdAt,
    actorId: actorId,
    details: details,
    action: action,
    undoesEventId: undoesEventId,
    shotDurationMs: shotDurationMs,
    snapshotAfter: value,
  );
}

bool isCenturyTimedAction(CenturyAction action) => switch (action) {
  CenturyPot() || CenturyMiss() || CenturyRedMiss() || CenturyFoul() => true,
  _ => false,
};
