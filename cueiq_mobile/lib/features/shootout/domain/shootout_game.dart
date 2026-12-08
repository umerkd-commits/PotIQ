import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';

enum ShootoutAudioSetting { music, effects, muted }

/// The Shootout-only clock and audit envelope around PotIQ's existing
/// Standard Snooker match/event model.
class ShootoutGame {
  const ShootoutGame({
    required this.match,
    required this.durationMinutes,
    required this.shotStartedAt,
    required this.timeoutEventIds,
    required this.audio,
    this.auditEvents = const [],
    this.transitionUntil,
    this.completedAt,
    this.completionReason,
  });

  final SnookerMatch match;

  /// Null means Unlimited.
  final int? durationMinutes;

  /// Timestamp anchor, not a decrementing counter.
  final DateTime? shotStartedAt;

  /// Identifies engine MissedPot events that were clock expiries.
  final Set<String> timeoutEventIds;
  final DateTime? transitionUntil;

  /// Non-null means the Shootout is immutable/completed.
  final DateTime? completedAt;
  final String? completionReason;
  final Set<ShootoutAudioSetting> audio;
  final List<ShootoutAuditEvent> auditEvents;

  bool get isComplete => completedAt != null || match.state.matchOver;
  bool get isInTransition => transitionUntil != null;

  /// Result shown and counted by Shootout when a match ends before the
  /// underlying snooker best-of state is complete (manual end or clock expiry).
  /// A completed frame-based match keeps the engine's authoritative winner.
  int? get resultWinnerSlot {
    final engineWinner = match.state.matchWinner;
    if (engineWinner != null) return engineWinner;
    if (!isComplete) return null;
    final scores = match.state.frame.scores;
    if (scores[0] == scores[1]) return null;
    return scores[0] > scores[1] ? 0 : 1;
  }

  ShootoutGame copy({
    SnookerMatch? match,
    Object? shotStartedAt = _keep,
    Set<String>? timeoutEventIds,
    Object? transitionUntil = _keep,
    Object? completedAt = _keep,
    Object? completionReason = _keep,
    Set<ShootoutAudioSetting>? audio,
    List<ShootoutAuditEvent>? auditEvents,
  }) => ShootoutGame(
    match: match ?? this.match,
    durationMinutes: durationMinutes,
    shotStartedAt: identical(shotStartedAt, _keep)
        ? this.shotStartedAt
        : shotStartedAt as DateTime?,
    timeoutEventIds: timeoutEventIds ?? this.timeoutEventIds,
    transitionUntil: identical(transitionUntil, _keep)
        ? this.transitionUntil
        : transitionUntil as DateTime?,
    completedAt: identical(completedAt, _keep)
        ? this.completedAt
        : completedAt as DateTime?,
    completionReason: identical(completionReason, _keep)
        ? this.completionReason
        : completionReason as String?,
    audio: audio ?? this.audio,
    auditEvents: auditEvents ?? this.auditEvents,
  );

  Map<String, Object?> metadataJson() => {
    'durationMinutes': durationMinutes,
    'shotStartedAt': shotStartedAt?.toUtc().toIso8601String(),
    'timeoutEventIds': timeoutEventIds.toList()..sort(),
    'transitionUntil': transitionUntil?.toUtc().toIso8601String(),
    'completedAt': completedAt?.toUtc().toIso8601String(),
    'completionReason': completionReason,
    'audio': audio.map((value) => value.name).toList()..sort(),
    'auditEvents': [for (final event in auditEvents) event.toJson()],
  };

  factory ShootoutGame.fromMetadata(
    SnookerMatch match,
    Map<String, Object?> json,
  ) => ShootoutGame(
    match: match,
    durationMinutes: json['durationMinutes'] as int?,
    shotStartedAt: _date(json['shotStartedAt']),
    timeoutEventIds: (json['timeoutEventIds'] as List? ?? const [])
        .whereType<String>()
        .toSet(),
    transitionUntil: _date(json['transitionUntil']),
    completedAt: _date(json['completedAt']),
    completionReason: json['completionReason'] as String?,
    audio: (json['audio'] as List? ?? const [])
        .whereType<String>()
        .map(
          (name) =>
              ShootoutAudioSetting.values.firstWhere((v) => v.name == name),
        )
        .toSet(),
    auditEvents: [
      for (final raw in json['auditEvents'] as List? ?? const [])
        ShootoutAuditEvent.fromJson(
          (raw as Map).map((key, value) => MapEntry('$key', value)),
        ),
    ],
  );
}

class ShootoutAuditEvent {
  const ShootoutAuditEvent({
    required this.id,
    required this.type,
    required this.createdAt,
    this.sourceEventId,
  });

  final String id;
  final String type;
  final DateTime createdAt;
  final String? sourceEventId;

  Map<String, Object?> toJson() => {
    'id': id,
    'type': type,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'sourceEventId': sourceEventId,
  };

  factory ShootoutAuditEvent.fromJson(Map<String, Object?> json) =>
      ShootoutAuditEvent(
        id: json['id']! as String,
        type: json['type']! as String,
        createdAt: DateTime.parse(json['createdAt']! as String).toUtc(),
        sourceEventId: json['sourceEventId'] as String?,
      );
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value).toUtc() : null;
const _keep = Object();

class ShootoutStep {
  const ShootoutStep(this.game, {this.error});
  final ShootoutGame game;
  final String? error;
  bool get accepted => error == null;
}

class ShootoutEngine {
  const ShootoutEngine._();
  static const shotClock = Duration(seconds: 15);
  static const transition = Duration(seconds: 3);
  static const presets = [15, 20, 30];

  static bool validDuration(int? minutes) => minutes == null || minutes > 0;

  static ShootoutGame start({
    required String id,
    required String createdBy,
    required int bestOf,
    required List<MatchParticipant> players,
    required DateTime now,
    required int? durationMinutes,
  }) {
    if (![1, 3, 5, 7].contains(bestOf)) {
      throw ArgumentError.value(bestOf, 'bestOf');
    }
    if (!validDuration(durationMinutes)) {
      throw ArgumentError.value(durationMinutes, 'durationMinutes');
    }
    final match = MatchBook.start(
      id: id,
      createdBy: createdBy,
      bestOf: bestOf,
      players: players,
      frameId: newEntityId(),
      startedAt: now.toUtc(),
    );
    return ShootoutGame(
      match: match,
      durationMinutes: durationMinutes,
      shotStartedAt: now.toUtc(),
      timeoutEventIds: const {},
      audio: const {ShootoutAudioSetting.music, ShootoutAudioSetting.effects},
    );
  }

  static DateTime? deadline(ShootoutGame game) => game.durationMinutes == null
      ? null
      : game.match.startedAt.add(Duration(minutes: game.durationMinutes!));

  static int? remainingOverallSeconds(ShootoutGame game, DateTime now) {
    final end = deadline(game);
    if (end == null) return null;
    final ms = end.difference(now.toUtc()).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  static int? remainingShotSeconds(ShootoutGame game, DateTime now) {
    final start = game.shotStartedAt;
    if (start == null || game.isComplete || game.isInTransition) return null;
    final ms =
        shotClock.inMilliseconds - now.toUtc().difference(start).inMilliseconds;
    return ms <= 0 ? 0 : (ms / 1000).ceil();
  }

  /// Reconciles from wall-clock timestamps. Overall deadline is processed
  /// before any transition or shot expiry and therefore always wins.
  static ShootoutStep reconcile(ShootoutGame game, DateTime now) {
    now = now.toUtc();
    if (game.isComplete) return ShootoutStep(game);
    final overallEnd = deadline(game);
    if (overallEnd != null && !overallEnd.isAfter(now)) {
      return ShootoutStep(_complete(game, overallEnd, 'overall_timeout'));
    }

    var current = game;
    for (var safety = 0; safety < 8; safety++) {
      final transitionEnd = current.transitionUntil;
      if (transitionEnd != null) {
        if (transitionEnd.isAfter(now)) break;
        current = current.copy(
          transitionUntil: null,
          shotStartedAt: transitionEnd,
        );
        continue;
      }
      final shotStart = current.shotStartedAt;
      if (shotStart == null || shotStart.add(shotClock).isAfter(now)) break;
      final timeoutAt = shotStart.add(shotClock);
      if (overallEnd != null && !timeoutAt.isBefore(overallEnd)) {
        return ShootoutStep(_complete(current, overallEnd, 'overall_timeout'));
      }
      final committed = MatchBook.commit(
        current.match,
        const MissedPot(),
        now: timeoutAt,
      );
      if (committed.match == null) {
        return ShootoutStep(
          current,
          error: committed.error ?? 'Timeout could not be recorded.',
        );
      }
      final timeoutEvent = committed.match!.events.last;
      current = current.copy(
        match: committed.match!,
        timeoutEventIds: {...current.timeoutEventIds, timeoutEvent.id},
        auditEvents: [
          ...current.auditEvents,
          ShootoutAuditEvent(
            id: timeoutEvent.id,
            sourceEventId: timeoutEvent.id,
            type: 'timeout',
            createdAt: timeoutAt,
          ),
        ],
        shotStartedAt: null,
        transitionUntil: timeoutAt.add(transition),
      );
    }
    return ShootoutStep(current);
  }

  static ShootoutStep commit(
    ShootoutGame game,
    SnookerAction action, {
    required DateTime now,
    int? shotDurationMs,
  }) {
    final reconciled = reconcile(game, now);
    if (reconciled.error != null) return reconciled;
    final current = reconciled.game;
    if (current.isComplete) {
      return ShootoutStep(current, error: 'This Shootout is complete.');
    }
    if (current.isInTransition) {
      return ShootoutStep(current, error: 'Wait for the player transition.');
    }
    final before = current.match.state;
    final committed = MatchBook.commit(
      current.match,
      action,
      now: now,
      shotDurationMs: shotDurationMs,
    );
    if (committed.match == null) {
      return ShootoutStep(current, error: committed.error);
    }
    final after = committed.match!.state;
    DateTime? nextShotStart = current.shotStartedAt;
    if (after.frame.pending != RefereeDecision.none) {
      nextShotStart = null;
    } else if (action is PotBall || action is PotMultipleReds) {
      // The Shootout limit is per physical shot, not per player's visit.
      // A legal pot starts a fresh 15-second clock while the player keeps
      // their break. The overall match deadline remains anchored to start.
      nextShotStart = now.toUtc();
    } else if (before.frame.pending != RefereeDecision.none ||
        before.frame.striker != after.frame.striker ||
        before.frameNumber != after.frameNumber) {
      nextShotStart = now.toUtc();
    }
    var next = current.copy(
      match: committed.match!,
      shotStartedAt: nextShotStart,
      transitionUntil: null,
      auditEvents: [
        ...current.auditEvents,
        if (before.frameNumber != after.frameNumber ||
            (!before.frame.frameOver && after.frame.frameOver))
          ShootoutAuditEvent(
            id: newEntityId(),
            sourceEventId: committed.match!.events.last.id,
            type: 'frame_completed',
            createdAt: now.toUtc(),
          ),
      ],
    );
    final expiry = deadline(next);
    if (expiry != null && !expiry.isAfter(now.toUtc())) {
      next = _complete(next, expiry, 'overall_timeout');
    } else if (after.matchOver) {
      next = next.copy(
        completedAt: now.toUtc(),
        completionReason: 'frames_complete',
        shotStartedAt: null,
        auditEvents: [
          ...next.auditEvents,
          ShootoutAuditEvent(
            id: newEntityId(),
            sourceEventId: committed.match!.events.last.id,
            type: 'match_completed',
            createdAt: now.toUtc(),
          ),
        ],
      );
    }
    return ShootoutStep(next);
  }

  static ShootoutStep undo(ShootoutGame game, {required DateTime now}) {
    final current = reconcile(game, now).game;
    if (current.isComplete) {
      return ShootoutStep(
        current,
        error: 'A completed Shootout cannot be undone.',
      );
    }
    if (current.isInTransition) {
      return ShootoutStep(
        current,
        error: 'Undo is unavailable during the transition.',
      );
    }
    final undone = {
      for (final event in current.match.events)
        if (event.undoesEventId != null) event.undoesEventId!,
    };
    if (current.match.events.isNotEmpty) {
      final active = current.match.events.reversed.where(
        (event) => !event.isUndo && !undone.contains(event.id),
      );
      if (active.isNotEmpty &&
          current.timeoutEventIds.contains(active.first.id)) {
        return ShootoutStep(
          current,
          error: 'A recorded timeout cannot be undone.',
        );
      }
    }
    final result = MatchBook.undo(current.match, now: now.toUtc());
    if (result.match == null) return ShootoutStep(current, error: result.error);
    // Keep the original monotonic deadline/shot anchor; undo never grants time.
    return ShootoutStep(current.copy(match: result.match!));
  }

  static ShootoutGame finishManually(ShootoutGame game, DateTime now) {
    final reconciled = reconcile(game, now).game;
    if (reconciled.isComplete) return reconciled;
    return _complete(reconciled, now.toUtc(), 'manual');
  }

  static ShootoutGame _complete(
    ShootoutGame game,
    DateTime at,
    String reason,
  ) => game.copy(
    completedAt: at.toUtc(),
    completionReason: reason,
    auditEvents: [
      ...game.auditEvents,
      ShootoutAuditEvent(
        id: newEntityId(),
        type: reason == 'overall_timeout' ? 'overall_expired' : 'manual_end',
        createdAt: at.toUtc(),
      ),
    ],
    shotStartedAt: null,
    transitionUntil: null,
    match: SnookerMatch(
      id: game.match.id,
      createdBy: game.match.createdBy,
      bestOf: game.match.bestOf,
      players: game.match.players,
      startedAt: game.match.startedAt,
      endedAt: at.toUtc(),
      state: game.match.state,
      events: game.match.events,
      frameIds: game.match.frameIds,
    ),
  );
}
