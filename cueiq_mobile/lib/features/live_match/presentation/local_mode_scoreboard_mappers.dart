import '../../century/domain/century_game.dart';
import '../../points/domain/points_game.dart';
import '../../shootout/domain/shootout_game.dart';
import '../../snooker/data/match_records.dart';
import '../../snooker/domain/snooker_actions.dart';
import '../../team_century/domain/team_century_game.dart';
import 'dedicated_scoreboard_screen.dart';
import 'scoreboard_mappers.dart';

/// Read-only mappings from locally persisted gameplay state to scoreboard UI.
/// These functions never recalculate or mutate an engine projection.
class LocalModeScoreboardMappers {
  const LocalModeScoreboardMappers._();

  static ScoreboardViewModel points(PointsGameState match) {
    final banks = {
      for (final bank in match.settlement.activePlayers) bank.id: bank,
    };
    final seatPlayers =
        match.participants.where((player) => player.active).toList()..sort(
          (a, b) =>
              match.seatNumbers[a.id]!.compareTo(match.seatNumbers[b.id]!),
        );
    return ScoreboardViewModel(
      matchTitle: 'Points Mode',
      frameNumber: match.frameNumber,
      frameCount: match.plannedFrames,
      frameCountQualifier: 'planned',
      allowFrameNumberBeyondCount: true,
      currentPlayerId: match.matchEnded ? null : match.currentPlayer.id,
      currentBreak: match.table.currentBreak,
      recentShots: _pointsRecentShots(match),
      players: [
        for (final player in seatPlayers)
          ScoreboardPlayer(
            id: player.id,
            name: player.name,
            matchScore: banks[player.id]?.balance ?? 0,
            frameScore: match.frameScores[player.id] ?? 0,
            matchScoreLabel: 'Bank balance (pts)',
            signedBalance: true,
          ),
      ],
      balances: [
        ScoreboardBalance(
          label: 'T balance',
          value: match.settlement.tableBalance,
          unit: 'pts',
          signAware: true,
        ),
      ],
    );
  }

  static ScoreboardViewModel century(CenturyMatchState match) {
    final loser = match.loserId == null
        ? null
        : match.playerById(match.loserId!);
    return ScoreboardViewModel(
      matchTitle: 'Century',
      frameNumber: 1,
      frameCount: 1,
      progressLabel: match.matchEnded
          ? 'Match complete${loser == null ? '' : ' · ${loser.name} loses'}'
          : 'Multi-player Century match',
      currentPlayerId: match.currentPlayer?.id,
      currentBreak: match.currentVisitPoints,
      currentBreakLabel: 'Current visit',
      recentShots: _centuryRecentShots(match),
      players: [
        for (final player in match.players)
          ScoreboardPlayer(
            id: player.id,
            name: player.name,
            matchScore: player.score,
            frameScore: player.pointsRemaining,
            matchScoreLabel: 'Points',
            frameScoreLabel: 'Points to target',
          ),
      ],
    );
  }

  static ScoreboardViewModel teamCentury(TeamCenturyMatch match) {
    final winner = match.winner;
    return ScoreboardViewModel(
      matchTitle: 'Team Century',
      frameNumber: 1,
      frameCount: 1,
      progressLabel: winner == null
          ? 'Multi-player team match'
          : 'Match complete · ${match.nameFor(winner)} wins',
      currentPlayerId: match.currentPlayer?.id,
      currentBreak: match.currentVisitPoints,
      currentBreakLabel: 'Current visit',
      recentShots: _teamCenturyRecentShots(match),
      players: [
        for (final player in match.players)
          ScoreboardPlayer(
            id: player.id,
            name: player.name,
            matchScore: player.score,
            matchScoreLabel: 'Contribution',
            teamName: match.nameFor(player.team),
            groupScore: match.scoreFor(player.team),
            groupScoreLabel: 'Team total',
          ),
      ],
    );
  }

  static ScoreboardViewModel shootout(ShootoutGame game) {
    final match = game.match;
    final state = match.state;
    final frame = state.frame;
    final clocks = <ScoreboardClock>[];
    if (!game.isComplete) {
      final overallDeadline = ShootoutEngine.deadline(game);
      if (overallDeadline != null) {
        clocks.add(
          ScoreboardClock(label: 'Match clock', deadline: overallDeadline),
        );
      }
      final shotDeadline =
          game.transitionUntil ??
          game.shotStartedAt?.add(ShootoutEngine.shotClock);
      if (shotDeadline != null) {
        clocks.add(
          ScoreboardClock(
            label: game.isInTransition ? 'Next turn in' : 'Shot clock',
            deadline: shotDeadline,
          ),
        );
      }
    }
    return ScoreboardViewModel(
      matchTitle: 'Shootout',
      frameNumber: state.frameNumber,
      frameCount: state.bestOf,
      currentPlayerId: game.isComplete
          ? null
          : match.player(frame.striker).identityKey,
      currentBreak: frame.currentBreak,
      recentShots: ScoreboardMappers.standardSnooker(match).recentShots,
      players: [
        for (final player in match.players)
          ScoreboardPlayer(
            id: player.identityKey,
            name: player.displayName,
            matchScore: state.framesWon[player.slot],
            frameScore: frame.scores[player.slot],
          ),
      ],
      clocks: clocks,
    );
  }
}

List<ScoreboardRecentShot> _pointsRecentShots(PointsGameState match) {
  final undone = match.events
      .where((event) => event.isUndo)
      .map((event) => event.undoesEventId)
      .whereType<String>()
      .toSet();
  final names = {
    for (final player in match.participants) player.id: player.name,
  };
  final shots =
      match.events
          .where(
            (event) =>
                !event.isUndo &&
                !undone.contains(event.id) &&
                event.action != null &&
                _isPhysicalShot(event.action!),
          )
          .toList()
        ..sort((a, b) => a.index.compareTo(b.index));
  return [
    for (final shot in shots.reversed.take(5))
      ScoreboardRecentShot(
        description: describeAction(shot.action!),
        playerName: names[shot.playerId],
      ),
  ];
}

List<ScoreboardRecentShot> _centuryRecentShots(CenturyMatchState match) {
  final undone = match.events
      .where((event) => event.isUndo)
      .map((event) => event.undoesEventId)
      .whereType<String>()
      .toSet();
  final names = {for (final player in match.players) player.id: player.name};
  final shots =
      match.events
          .where(
            (event) =>
                !event.isUndo &&
                !undone.contains(event.id) &&
                event.action != null &&
                _isCenturyShot(event.action!['type']),
          )
          .toList()
        ..sort((a, b) => a.index.compareTo(b.index));
  return [
    for (final shot in shots.reversed.take(5))
      ScoreboardRecentShot(
        description: _structuredShotDescription(
          shot.action!,
          shot.details,
          'type',
        ),
        playerName: names[shot.actorId],
      ),
  ];
}

List<ScoreboardRecentShot> _teamCenturyRecentShots(TeamCenturyMatch match) {
  final undone = match.events
      .where((event) => event.isUndo)
      .map((event) => event.undoesEventId)
      .whereType<String>()
      .toSet();
  final names = {for (final player in match.players) player.id: player.name};
  final shots =
      match.events
          .where(
            (event) =>
                !event.isUndo &&
                !undone.contains(event.id) &&
                event.action != null &&
                _isCenturyShot(event.action!['action']),
          )
          .toList()
        ..sort((a, b) => a.index.compareTo(b.index));
  return [
    for (final shot in shots.reversed.take(5))
      ScoreboardRecentShot(
        description: _structuredShotDescription(
          shot.action!,
          shot.details,
          'action',
        ),
        playerName: names[shot.actorId],
      ),
  ];
}

bool _isCenturyShot(Object? type) =>
    type == 'pot' || type == 'miss' || type == 'red_miss' || type == 'foul';

String _structuredShotDescription(
  Map<String, Object?> action,
  Map<String, Object?> details,
  String actionKey,
) {
  return switch (action[actionKey]) {
    'pot' =>
      'Potted ${_ballLabel(action['ball'])} · +${details['points'] ?? 0}',
    'miss' => 'Missed pot',
    'red_miss' =>
      'Red miss · −${details['penalty'] ?? details['deduction'] ?? 0}',
    'foul' => 'Foul · −${details['penalty'] ?? 0}',
    _ => 'Shot recorded',
  };
}

String _ballLabel(Object? ball) {
  if (ball is! String || ball.isEmpty) return 'Ball';
  return '${ball[0].toUpperCase()}${ball.substring(1)}';
}

bool _isPhysicalShot(SnookerAction action) => switch (action) {
  PotBall() ||
  PotMultipleReds() ||
  RecordQuickVisit() ||
  SafetyShot() ||
  MissedPot() ||
  DeclareFoul() ||
  AccidentalMovement() ||
  RecordEscapeAttempt() => true,
  _ => false,
};
