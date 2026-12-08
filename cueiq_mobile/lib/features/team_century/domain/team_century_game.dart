import 'dart:math';

import '../../century/domain/century_game.dart';

enum TeamCenturySide { a, b }

extension TeamCenturySideLabel on TeamCenturySide {
  String get label => this == TeamCenturySide.a ? 'Team A' : 'Team B';
}

class TeamCenturyPlayer {
  const TeamCenturyPlayer({
    required this.id,
    required this.name,
    required this.team,
    this.score = 0,
    this.pots = const {},
    this.fouls = 0,
    this.deductions = 0,
  });

  final String id;
  final String name;
  final TeamCenturySide team;
  final int score;
  final Map<CenturyBall, int> pots;
  final int fouls;
  final int deductions;

  TeamCenturyPlayer copyWith({
    int? score,
    Map<CenturyBall, int>? pots,
    int? fouls,
    int? deductions,
  }) => TeamCenturyPlayer(
    id: id,
    name: name,
    team: team,
    score: score ?? this.score,
    pots: Map.unmodifiable(pots ?? this.pots),
    fouls: fouls ?? this.fouls,
    deductions: deductions ?? this.deductions,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'team': team.name,
    'score': score,
    'pots': {for (final entry in pots.entries) entry.key.name: entry.value},
    'fouls': fouls,
    'deductions': deductions,
  };

  factory TeamCenturyPlayer.fromJson(Map<String, Object?> json) {
    final rawPots = _map(json['pots']);
    return TeamCenturyPlayer(
      id: json['id']! as String,
      name: json['name']! as String,
      team: TeamCenturySide.values.byName(json['team']! as String),
      score: json['score']! as int,
      pots: Map.unmodifiable({
        for (final entry in rawPots.entries)
          CenturyBall.values.byName(entry.key): entry.value as int,
      }),
      fouls: json['fouls']! as int,
      deductions: json['deductions']! as int,
    );
  }
}

class TeamCenturyEvent {
  TeamCenturyEvent({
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
  }) : details = Map.unmodifiable(details),
       action = action == null ? null : Map.unmodifiable(action),
       snapshotAfter = Map.unmodifiable(snapshotAfter);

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

  factory TeamCenturyEvent.fromJson(Map<String, Object?> json) =>
      TeamCenturyEvent(
        id: json['id']! as String,
        index: json['index']! as int,
        type: json['type']! as String,
        createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
        actorId: json['actorId']! as String?,
        details: _map(json['details']),
        action: json['action'] == null ? null : _map(json['action']),
        undoesEventId: json['undoesEventId'] as String?,
        shotDurationMs: json['shotDurationMs'] as int?,
        snapshotAfter: _map(json['snapshotAfter']),
      );
}

class TeamCenturyMatch {
  TeamCenturyMatch({
    required this.id,
    required this.createdBy,
    required this.createdAt,
    required this.teamAName,
    required this.teamBName,
    required this.target,
    required this.redInPlay,
    required List<TeamCenturyPlayer> players,
    required List<String> turnOrder,
    required this.turnIndex,
    required Set<CenturyBall> coloursOnTable,
    required this.redOnTable,
    required this.pendingYellowDecision,
    required this.pendingYellowActorId,
    required this.currentVisitPoints,
    required this.winner,
    required List<TeamCenturyEvent> events,
    required Map<String, Object?> initialSnapshot,
  }) : players = List.unmodifiable(players),
       turnOrder = List.unmodifiable(turnOrder),
       coloursOnTable = Set.unmodifiable(coloursOnTable),
       events = List.unmodifiable(events),
       initialSnapshot = Map.unmodifiable(initialSnapshot);

  static const rulesVersion = 'team-century-v1';
  final String id;
  final String createdBy;
  final DateTime createdAt;
  final String teamAName;
  final String teamBName;
  final int target;
  final bool redInPlay;
  final List<TeamCenturyPlayer> players;
  final List<String> turnOrder;
  final int turnIndex;
  final Set<CenturyBall> coloursOnTable;
  final bool redOnTable;
  final bool pendingYellowDecision;
  final String? pendingYellowActorId;
  final int currentVisitPoints;
  final TeamCenturySide? winner;
  final List<TeamCenturyEvent> events;
  final Map<String, Object?> initialSnapshot;

  bool get matchEnded => winner != null;
  TeamCenturyPlayer? get currentPlayer =>
      matchEnded ? null : playerById(turnOrder[turnIndex]);
  TeamCenturyPlayer? playerById(String id) =>
      players.where((player) => player.id == id).firstOrNull;
  int scoreFor(TeamCenturySide side) => players
      .where((player) => player.team == side)
      .fold(0, (sum, player) => sum + player.score);
  String nameFor(TeamCenturySide side) =>
      side == TeamCenturySide.a ? teamAName : teamBName;
  int positionOf(String id) => turnOrder.indexOf(id) + 1;
  List<TeamCenturyEvent> get effectiveEvents {
    final undone = events
        .where((event) => event.isUndo)
        .map((event) => event.undoesEventId)
        .toSet();
    return List.unmodifiable(
      events.where((event) => !event.isUndo && !undone.contains(event.id)),
    );
  }

  Map<String, Object?> _coreJson() => {
    'id': id,
    'createdBy': createdBy,
    'createdAt': createdAt.toIso8601String(),
    'rulesVersion': rulesVersion,
    'teamAName': teamAName,
    'teamBName': teamBName,
    'target': target,
    'redInPlay': redInPlay,
    'players': [for (final player in players) player.toJson()],
    'turnOrder': turnOrder,
    'turnIndex': turnIndex,
    'coloursOnTable': coloursOnTable.map((ball) => ball.name).toList(),
    'redOnTable': redOnTable,
    'pendingYellowDecision': pendingYellowDecision,
    'pendingYellowActorId': pendingYellowActorId,
    'currentVisitPoints': currentVisitPoints,
    'winner': winner?.name,
  };

  Map<String, Object?> toJson() => {
    ..._coreJson(),
    'events': [for (final event in events) event.toJson()],
    'initialSnapshot': initialSnapshot,
  };

  factory TeamCenturyMatch.fromJson(Map<String, Object?> json) {
    if (json['rulesVersion'] != rulesVersion) {
      throw const FormatException('Unsupported Team Century rules version.');
    }
    final state = TeamCenturyMatch._fromCore(
      json,
      initialSnapshot: _map(json['initialSnapshot']),
    );
    return state.copyWith(
      events: [
        for (final event in json['events'] as List? ?? const [])
          TeamCenturyEvent.fromJson(_map(event)),
      ],
    );
  }

  factory TeamCenturyMatch._fromCore(
    Map<String, Object?> json, {
    required Map<String, Object?> initialSnapshot,
  }) => TeamCenturyMatch(
    id: json['id']! as String,
    createdBy: json['createdBy']! as String,
    createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
    teamAName: json['teamAName']! as String,
    teamBName: json['teamBName']! as String,
    target: json['target']! as int,
    redInPlay: json['redInPlay'] == true,
    players: [
      for (final player in json['players'] as List)
        TeamCenturyPlayer.fromJson(_map(player)),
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
    winner: json['winner'] == null
        ? null
        : TeamCenturySide.values.byName(json['winner']! as String),
    events: const [],
    initialSnapshot: initialSnapshot,
  );

  TeamCenturyMatch copyWith({
    List<TeamCenturyPlayer>? players,
    int? turnIndex,
    Set<CenturyBall>? coloursOnTable,
    bool? redOnTable,
    bool? pendingYellowDecision,
    Object? pendingYellowActorId = _unset,
    int? currentVisitPoints,
    Object? winner = _unset,
    List<TeamCenturyEvent>? events,
  }) => TeamCenturyMatch(
    id: id,
    createdBy: createdBy,
    createdAt: createdAt,
    teamAName: teamAName,
    teamBName: teamBName,
    target: target,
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
    winner: identical(winner, _unset)
        ? this.winner
        : winner as TeamCenturySide?,
    events: events ?? this.events,
    initialSnapshot: initialSnapshot,
  );

  static TeamCenturyMatch start({
    required String id,
    required String createdBy,
    required List<({String id, String name, TeamCenturySide team})>
    participants,
    required String teamAName,
    required String teamBName,
    required int target,
    required bool redInPlay,
    DateTime? now,
  }) {
    final count = participants.length;
    final a = participants
        .where((item) => item.team == TeamCenturySide.a)
        .toList();
    final b = participants
        .where((item) => item.team == TeamCenturySide.b)
        .toList();
    if (id.isEmpty ||
        createdBy.isEmpty ||
        !const {2, 4, 6, 8}.contains(count) ||
        a.isEmpty ||
        a.length != b.length ||
        target <= 0 ||
        teamAName.trim().isEmpty ||
        teamBName.trim().isEmpty ||
        participants.any(
          (item) => item.id.trim().isEmpty || item.name.trim().isEmpty,
        ) ||
        participants.map((item) => item.id).toSet().length != count) {
      throw ArgumentError(
        'Team Century needs 2, 4, 6, or 8 uniquely assigned players and a valid target.',
      );
    }
    final players = [
      for (final p in a)
        TeamCenturyPlayer(id: p.id, name: p.name.trim(), team: p.team),
      for (final p in b)
        TeamCenturyPlayer(id: p.id, name: p.name.trim(), team: p.team),
    ];
    final order = <String>[];
    for (var i = 0; i < a.length; i++) {
      order
        ..add(a[i].id)
        ..add(b[i].id);
    }
    final state = TeamCenturyMatch(
      id: id,
      createdBy: createdBy,
      createdAt: (now ?? DateTime.now()).toUtc(),
      teamAName: teamAName.trim(),
      teamBName: teamBName.trim(),
      target: target,
      redInPlay: redInPlay,
      players: players,
      turnOrder: order,
      turnIndex: 0,
      coloursOnTable: CenturyBall.values.where((ball) => ball.isColour).toSet(),
      redOnTable: redInPlay,
      pendingYellowDecision: false,
      pendingYellowActorId: null,
      currentVisitPoints: 0,
      winner: null,
      events: const [],
      initialSnapshot: const {},
    );
    return TeamCenturyMatch._fromCore(
      state._coreJson(),
      initialSnapshot: state._coreJson(),
    );
  }
}

const _unset = Object();

sealed class TeamCenturyAction {
  const TeamCenturyAction();
}

class TeamCenturyPot extends TeamCenturyAction {
  const TeamCenturyPot(this.ball);
  final CenturyBall ball;
}

class TeamCenturyMiss extends TeamCenturyAction {
  const TeamCenturyMiss();
}

class TeamCenturyRedMiss extends TeamCenturyAction {
  const TeamCenturyRedMiss();
}

class TeamCenturyFoul extends TeamCenturyAction {
  const TeamCenturyFoul({this.ballInvolved});
  final CenturyBall? ballInvolved;
}

class TeamCenturyYellowDecision extends TeamCenturyAction {
  const TeamCenturyYellowDecision({required this.respotColours});
  final bool respotColours;
}

class TeamCenturyUndo extends TeamCenturyAction {
  const TeamCenturyUndo();
}

sealed class TeamCenturyResult {
  const TeamCenturyResult();
}

class TeamCenturyAccepted extends TeamCenturyResult {
  const TeamCenturyAccepted(this.state);
  final TeamCenturyMatch state;
}

class TeamCenturyRejected extends TeamCenturyResult {
  const TeamCenturyRejected(this.reason);
  final String reason;
}

class TeamCenturyEngine {
  const TeamCenturyEngine._();
  static TeamCenturyResult apply(
    TeamCenturyMatch state,
    TeamCenturyAction action, {
    required String eventId,
    DateTime? now,
    int? shotDurationMs,
  }) {
    if (shotDurationMs != null &&
        (shotDurationMs < 0 || !isTeamCenturyTimedAction(action))) {
      return const TeamCenturyRejected(
        'Event-entry elapsed time must be non-negative and attached to a physical action.',
      );
    }
    if (eventId.isEmpty || state.events.any((e) => e.id == eventId)) {
      return const TeamCenturyRejected('Invalid or repeated event identifier.');
    }
    if (action is TeamCenturyUndo) {
      return _undo(state, eventId, now);
    }
    final reduced = _reduce(state, action);
    if (reduced.$1 != null) {
      return TeamCenturyRejected(reduced.$1!);
    }
    final next = reduced.$2!;
    final actorId = action is TeamCenturyYellowDecision
        ? state.pendingYellowActorId
        : state.currentPlayer?.id;
    final actionJson = _actionJson(action);
    final event = TeamCenturyEvent(
      id: eventId,
      index: state.events.length,
      type: _type(action, next),
      createdAt: (now ?? DateTime.now()).toUtc(),
      actorId: actorId,
      details: _details(state, next, action),
      action: actionJson,
      shotDurationMs: shotDurationMs,
      snapshotAfter: next._coreJson(),
    );
    return TeamCenturyAccepted(next.copyWith(events: [...state.events, event]));
  }

  static TeamCenturyResult _undo(
    TeamCenturyMatch state,
    String id,
    DateTime? now,
  ) {
    final active = state.effectiveEvents;
    if (active.isEmpty) {
      return const TeamCenturyRejected('There is no action to undo.');
    }
    final target = active.last;
    final remaining = active.where((event) => event.id != target.id).toList();
    final restored = _project(state.initialSnapshot, remaining);
    final event = TeamCenturyEvent(
      id: id,
      index: state.events.length,
      type: 'undo',
      createdAt: (now ?? DateTime.now()).toUtc(),
      actorId: target.actorId,
      details: {'undidType': target.type},
      undoesEventId: target.id,
      snapshotAfter: restored._coreJson(),
    );
    return TeamCenturyAccepted(
      restored.copyWith(events: [...state.events, event]),
    );
  }

  static TeamCenturyMatch replay(TeamCenturyMatch source) {
    final active = <TeamCenturyEvent>[];
    final seen = <String>{};
    var state = TeamCenturyMatch._fromCore(
      source.initialSnapshot,
      initialSnapshot: source.initialSnapshot,
    );
    final undone = <String>{};
    for (var i = 0; i < source.events.length; i++) {
      final event = source.events[i];
      if (event.index != i || event.id.isEmpty || !seen.add(event.id)) {
        throw const FormatException(
          'Team Century event order or identity is invalid.',
        );
      }
      if (event.shotDurationMs != null &&
          (event.shotDurationMs! < 0 ||
              event.action == null ||
              !isTeamCenturyTimedAction(_parseAction(event.action!)))) {
        throw const FormatException(
          'Team Century event timing must be attached to a physical action.',
        );
      }
      if (event.isUndo) {
        final target = active
            .where((item) => item.id == event.undoesEventId)
            .firstOrNull;
        if (target == null ||
            !undone.add(target.id) ||
            target.actorId != event.actorId) {
          throw const FormatException('Team Century undo is invalid.');
        }
        active.removeWhere((item) => item.id == target.id);
        state = _project(source.initialSnapshot, active);
        if (!_sameJson(event.snapshotAfter, state._coreJson())) {
          throw const FormatException('Team Century undo snapshot is invalid.');
        }
      } else {
        if (event.action == null ||
            event.actorId !=
                (event.action!['action'] == 'yellow'
                    ? state.pendingYellowActorId
                    : state.currentPlayer?.id)) {
          throw const FormatException('Team Century actor is invalid.');
        }
        final action = _parseAction(event.action!);
        final result = _reduce(state, action);
        if (result.$1 != null) {
          throw FormatException(
            'Team Century event cannot replay: ${result.$1}',
          );
        }
        final before = state;
        state = result.$2!;
        if (event.type != _type(action, state) ||
            !_sameJson(event.details, _details(before, state, action)) ||
            !_sameJson(event.snapshotAfter, state._coreJson())) {
          throw const FormatException(
            'Team Century event projection is invalid.',
          );
        }
        active.add(event);
      }
    }
    return state.copyWith(events: source.events);
  }

  static TeamCenturyMatch _project(
    Map<String, Object?> initial,
    List<TeamCenturyEvent> events,
  ) {
    var state = TeamCenturyMatch._fromCore(initial, initialSnapshot: initial);
    for (final event in events) {
      final result = _reduce(state, _parseAction(event.action!));
      if (result.$1 != null) {
        throw const FormatException('Team Century projection failed.');
      }
      state = result.$2!;
    }
    return state;
  }

  static (String?, TeamCenturyMatch?) _reduce(
    TeamCenturyMatch state,
    TeamCenturyAction action,
  ) {
    if (state.matchEnded && !state.pendingYellowDecision) {
      return ('This Team Century match has ended.', null);
    }
    if (state.pendingYellowDecision && action is! TeamCenturyYellowDecision) {
      return ('Choose whether to respot colours first.', null);
    }
    if (action is TeamCenturyYellowDecision) {
      if (!state.pendingYellowDecision) {
        return ('There is no yellow decision pending.', null);
      }
      return (
        null,
        state.copyWith(
          coloursOnTable: action.respotColours
              ? CenturyBall.values.where((b) => b.isColour).toSet()
              : CenturyBall.values
                    .where((b) => b.isColour && b != CenturyBall.yellow)
                    .toSet(),
          pendingYellowDecision: false,
          pendingYellowActorId: null,
        ),
      );
    }
    final player = state.currentPlayer;
    if (player == null) {
      return ('There is no active player.', null);
    }
    if (action is TeamCenturyPot) {
      if (action.ball == CenturyBall.red
          ? (!state.redInPlay || !state.redOnTable)
          : !state.coloursOnTable.contains(action.ball)) {
        return ('${action.ball.label} is not on the table.', null);
      }
      final beforeScore = state.scoreFor(player.team);
      final afterScore = beforeScore + action.ball.points;
      if (afterScore > state.target) {
        return (
          'This pot would exceed the target. Record the foul explicitly.',
          null,
        );
      }
      final isWinner = afterScore == state.target;
      final players = [
        for (final p in state.players)
          if (p.id == player.id)
            p.copyWith(
              score: p.score + action.ball.points,
              pots: {...p.pots, action.ball: (p.pots[action.ball] ?? 0) + 1},
            )
          else
            p,
      ];
      final colours = Set<CenturyBall>.from(state.coloursOnTable);
      if (action.ball == CenturyBall.yellow) {
        colours.remove(CenturyBall.yellow);
      }
      return (
        null,
        state.copyWith(
          players: players,
          coloursOnTable: colours,
          redOnTable: action.ball == CenturyBall.red ? false : state.redOnTable,
          pendingYellowDecision: action.ball == CenturyBall.yellow,
          pendingYellowActorId: action.ball == CenturyBall.yellow
              ? player.id
              : null,
          currentVisitPoints: isWinner
              ? 0
              : state.currentVisitPoints + action.ball.points,
          winner: isWinner ? player.team : null,
        ),
      );
    }
    if (action is TeamCenturyMiss) {
      return (
        null,
        state.copyWith(
          turnIndex: (state.turnIndex + 1) % state.turnOrder.length,
          currentVisitPoints: 0,
        ),
      );
    }
    if (action is TeamCenturyRedMiss) {
      if (!state.redInPlay || !state.redOnTable) {
        return ('There is no red in play to miss.', null);
      }
      return (
        null,
        state.copyWith(
          players: [
            for (final p in state.players)
              if (p.id == player.id)
                p.copyWith(score: p.score - 10, deductions: p.deductions + 10)
              else
                p,
          ],
          turnIndex: (state.turnIndex + 1) % state.turnOrder.length,
          currentVisitPoints: 0,
        ),
      );
    }
    if (action is TeamCenturyFoul) {
      final penalty = max(4, action.ballInvolved?.points ?? 0);
      return (
        null,
        state.copyWith(
          players: [
            for (final p in state.players)
              if (p.id == player.id)
                p.copyWith(
                  score: p.score - penalty,
                  fouls: p.fouls + 1,
                  deductions: p.deductions + penalty,
                )
              else
                p,
          ],
          turnIndex: (state.turnIndex + 1) % state.turnOrder.length,
          currentVisitPoints: 0,
        ),
      );
    }
    return ('Unsupported Team Century action.', null);
  }
}

String _type(TeamCenturyAction action, TeamCenturyMatch after) =>
    switch (action) {
      TeamCenturyPot(:final ball) =>
        after.winner != null
            ? 'winning_pot'
            : ball == CenturyBall.yellow
            ? 'yellow_pot'
            : 'pot',
      TeamCenturyMiss() => 'miss',
      TeamCenturyRedMiss() => 'red_miss',
      TeamCenturyFoul() => 'foul',
      TeamCenturyYellowDecision() => 'yellow_respot_decision',
      TeamCenturyUndo() => 'undo',
    };
Map<String, Object?> _details(
  TeamCenturyMatch before,
  TeamCenturyMatch after,
  TeamCenturyAction action,
) {
  final actor = action is TeamCenturyYellowDecision
      ? before.playerById(before.pendingYellowActorId ?? '')
      : before.currentPlayer;
  return switch (action) {
    TeamCenturyPot(:final ball) => {
      'ball': ball.name,
      'points': ball.points,
      'team': actor?.team.name,
      'teamScoreAfter': after.scoreFor(actor!.team),
      'targetReached': after.winner != null,
    },
    TeamCenturyMiss() => {'team': actor?.team.name, 'deduction': 0},
    TeamCenturyRedMiss() => {'team': actor?.team.name, 'deduction': 10},
    TeamCenturyFoul(:final ballInvolved) => {
      'team': actor?.team.name,
      'ballInvolved': ballInvolved?.name,
      'penalty': max(4, ballInvolved?.points ?? 0),
    },
    TeamCenturyYellowDecision(:final respotColours) => {
      'respotColours': respotColours,
    },
    TeamCenturyUndo() => const {},
  };
}

Map<String, Object?> _actionJson(TeamCenturyAction action) => switch (action) {
  TeamCenturyPot(:final ball) => {'action': 'pot', 'ball': ball.name},
  TeamCenturyMiss() => const {'action': 'miss'},
  TeamCenturyRedMiss() => const {'action': 'red_miss'},
  TeamCenturyFoul(:final ballInvolved) => {
    'action': 'foul',
    'ballInvolved': ballInvolved?.name,
  },
  TeamCenturyYellowDecision(:final respotColours) => {
    'action': 'yellow',
    'respotColours': respotColours,
  },
  TeamCenturyUndo() => const {'action': 'undo'},
};

bool isTeamCenturyTimedAction(TeamCenturyAction action) => switch (action) {
  TeamCenturyPot() ||
  TeamCenturyMiss() ||
  TeamCenturyRedMiss() ||
  TeamCenturyFoul() => true,
  _ => false,
};
TeamCenturyAction _parseAction(Map<String, Object?> json) =>
    switch (json['action']) {
      'pot' => TeamCenturyPot(
        CenturyBall.values.byName(json['ball']! as String),
      ),
      'miss' => const TeamCenturyMiss(),
      'red_miss' => const TeamCenturyRedMiss(),
      'foul' => TeamCenturyFoul(
        ballInvolved: json['ballInvolved'] == null
            ? null
            : CenturyBall.values.byName(json['ballInvolved']! as String),
      ),
      'yellow' => TeamCenturyYellowDecision(
        respotColours: json['respotColours'] == true,
      ),
      _ => throw const FormatException('Unknown Team Century action.'),
    };
bool _sameJson(Object? a, Object? b) =>
    a == b ||
    (a is Map &&
        b is Map &&
        a.length == b.length &&
        a.entries.every(
          (e) => b.containsKey(e.key) && _sameJson(e.value, b[e.key]),
        )) ||
    (a is List &&
        b is List &&
        a.length == b.length &&
        List.generate(a.length, (i) => _sameJson(a[i], b[i])).every((v) => v));
Map<String, Object?> _map(Object? value) =>
    (value as Map).map((key, item) => MapEntry('$key', item));
