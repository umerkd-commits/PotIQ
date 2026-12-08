import 'dart:math';

import 'package:cueiq_mobile/features/achievements/domain/achievement_engine.dart';
import 'package:cueiq_mobile/features/achievements/domain/achievement_evidence_mapper.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/shootout/domain/shootout_game.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Century maps only replayed completed results and objective winners',
    () {
      var match = _centuryStart();
      final winnerId = match.currentPlayer!.id;
      match = _centuryApply(match, const CenturyPot(CenturyBall.yellow));
      match = _centuryApply(
        match,
        const CenturyYellowDecision(respotColours: false),
      );

      var evaluation = AchievementEngine.evaluate(
        AchievementEvidenceMapper.century([match], winnerId),
      );
      expect(_progress(evaluation, 'century_first').unlocked, isTrue);
      expect(_progress(evaluation, 'century_victory').unlocked, isTrue);
      expect(
        _progress(evaluation, 'century_victory').confidence,
        AchievementConfidence.selfRecorded,
      );

      // Undo the yellow decision and the target pot; replay must revoke both.
      match = _centuryApply(match, const CenturyUndo());
      match = _centuryApply(match, const CenturyUndo());
      evaluation = AchievementEngine.evaluate(
        AchievementEvidenceMapper.century([match], winnerId),
      );
      expect(_progress(evaluation, 'century_first').unlocked, isFalse);
      expect(_progress(evaluation, 'century_victory').unlocked, isFalse);

      // A manual end records completion but does not invent a winner.
      final manuallyEnded = _centuryApply(match, const CenturyEndMatch());
      final manual = AchievementEngine.evaluate(
        AchievementEvidenceMapper.century([manuallyEnded], winnerId),
      );
      expect(_progress(manual, 'century_first').unlocked, isTrue);
      expect(_progress(manual, 'century_victory').unlocked, isFalse);
    },
  );

  test('Team Century maps team victory and is undo-aware', () {
    var match = _teamCenturyStart();
    match = _teamCenturyApply(match, const TeamCenturyPot(CenturyBall.blue));
    final winningPlayer = AchievementEngine.evaluate(
      AchievementEvidenceMapper.teamCentury([match], 'team-a-player'),
    );
    final opposingPlayer = AchievementEngine.evaluate(
      AchievementEvidenceMapper.teamCentury([match], 'team-b-player'),
    );
    expect(_progress(winningPlayer, 'team_century_first').unlocked, isTrue);
    expect(_progress(winningPlayer, 'team_century_victory').unlocked, isTrue);
    expect(_progress(opposingPlayer, 'team_century_first').unlocked, isTrue);
    expect(_progress(opposingPlayer, 'team_century_victory').unlocked, isFalse);
    expect(
      _progress(winningPlayer, 'team_century_victory').confidence,
      AchievementConfidence.selfRecorded,
    );

    match = _teamCenturyApply(match, const TeamCenturyUndo());
    final corrected = AchievementEngine.evaluate(
      AchievementEvidenceMapper.teamCentury([match], 'team-a-player'),
    );
    expect(_progress(corrected, 'team_century_first').unlocked, isFalse);
    expect(_progress(corrected, 'team_century_victory').unlocked, isFalse);
  });

  test('Shootout maps completed wins and excludes undone flukes', () {
    final now = DateTime.utc(2026, 12, 7);
    var game = ShootoutEngine.start(
      id: 'shootout-achievement',
      createdBy: 'shootout-a',
      bestOf: 1,
      durationMinutes: null,
      now: now,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'A',
          isGuest: false,
          userId: 'shootout-a',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'B',
          isGuest: false,
          userId: 'shootout-b',
        ),
      ],
    );
    game = _shootoutCommit(
      game,
      const PotBall(SnookerBall.red, isFluke: true),
      now.add(const Duration(seconds: 1)),
    );
    final undo = ShootoutEngine.undo(
      game,
      now: now.add(const Duration(seconds: 2)),
    );
    expect(undo.accepted, isTrue);
    game = _shootoutCommit(
      undo.game,
      const ConcedeFrame(slot: 0),
      now.add(const Duration(seconds: 3)),
    );

    final playerA = AchievementEngine.evaluate(
      AchievementEvidenceMapper.shootout([game], 'shootout-a'),
    );
    final playerB = AchievementEngine.evaluate(
      AchievementEvidenceMapper.shootout([game], 'shootout-b'),
    );
    expect(_progress(playerA, 'shootout_first').unlocked, isTrue);
    expect(_progress(playerA, 'shootout_victory').unlocked, isFalse);
    expect(_progress(playerA, 'shootout_fluke_first').unlocked, isFalse);
    expect(_progress(playerB, 'shootout_victory').unlocked, isTrue);
    expect(
      _progress(playerB, 'shootout_victory').confidence,
      AchievementConfidence.selfRecorded,
    );
  });

  test(
    'Points maps completed participation only and undo removes completion',
    () {
      var match = _pointsCompleted();
      var evaluation = AchievementEngine.evaluate(
        AchievementEvidenceMapper.points([match], 'points-account'),
      );
      expect(_progress(evaluation, 'points_first').unlocked, isTrue);
      expect(
        _progress(evaluation, 'points_first').confidence,
        AchievementConfidence.selfRecorded,
      );
      expect(
        AchievementCatalog.definitions.any(
          (definition) =>
              definition.modes.contains(AchievementMode.points) &&
              definition.metric == AchievementMetric.matchWins,
        ),
        isFalse,
        reason: 'Points settlement has no sporting winner.',
      );

      final undo = PointsGameEngine.undo(match, eventId: 'undo-match-end');
      expect(undo, isA<PointsGameAccepted>());
      match = (undo as PointsGameAccepted).state;
      evaluation = AchievementEngine.evaluate(
        AchievementEvidenceMapper.points([match], 'points-account'),
      );
      expect(_progress(evaluation, 'points_first').unlocked, isFalse);
    },
  );
}

AchievementProgress _progress(AchievementEvaluation evaluation, String id) =>
    evaluation.items.firstWhere((item) => item.definition.id == id);

CenturyMatchState _centuryStart() => CenturyMatchState.start(
  id: 'century-achievement',
  createdBy: 'scorer-account',
  players: const [
    (id: 'registered-a', name: 'A', target: 2),
    (id: 'registered-b', name: 'B', target: 2),
  ],
  targetMode: CenturyTargetMode.common,
  commonTarget: 2,
  redInPlay: false,
  random: Random(5),
  now: DateTime.utc(2026, 12, 7),
);

CenturyMatchState _centuryApply(CenturyMatchState match, CenturyAction action) {
  final result = CenturyEngine.apply(
    match,
    action,
    eventId: 'century-event-${match.events.length}',
    now: DateTime.utc(2026, 12, 7).add(Duration(seconds: match.events.length)),
  );
  expect(result, isA<CenturyAccepted>());
  return (result as CenturyAccepted).state;
}

TeamCenturyMatch _teamCenturyStart() => TeamCenturyMatch.start(
  id: 'team-century-achievement',
  createdBy: 'scorer-account',
  participants: const [
    (id: 'team-a-player', name: 'A', team: TeamCenturySide.a),
    (id: 'team-b-player', name: 'B', team: TeamCenturySide.b),
  ],
  teamAName: 'A',
  teamBName: 'B',
  target: 5,
  redInPlay: false,
  now: DateTime.utc(2026, 12, 7),
);

TeamCenturyMatch _teamCenturyApply(
  TeamCenturyMatch match,
  TeamCenturyAction action,
) {
  final result = TeamCenturyEngine.apply(
    match,
    action,
    eventId: 'team-century-event-${match.events.length}',
    now: DateTime.utc(2026, 12, 7).add(Duration(seconds: match.events.length)),
  );
  expect(result, isA<TeamCenturyAccepted>());
  return (result as TeamCenturyAccepted).state;
}

ShootoutGame _shootoutCommit(
  ShootoutGame game,
  SnookerAction action,
  DateTime now,
) {
  final result = ShootoutEngine.commit(game, action, now: now);
  expect(result.accepted, isTrue, reason: result.error);
  return result.game;
}

PointsGameState _pointsCompleted() {
  var match = PointsGameState.start(
    id: 'points-achievement',
    createdBy: 'points-account',
    players: const [('points-account', 'A'), ('points-opponent', 'B')],
    plannedFrames: 1,
    currencyCode: 'AED',
    minorUnitsPerPoint: 100,
    tDeductionPerPlayer: 0,
    now: DateTime.utc(2026, 12, 7),
  );
  for (var red = 0; red < 15; red++) {
    match = _pointsPot(match, SnookerBall.red);
    match = _pointsPot(match, SnookerBall.black);
  }
  for (final colour in const [
    SnookerBall.yellow,
    SnookerBall.green,
    SnookerBall.brown,
    SnookerBall.blue,
    SnookerBall.pink,
    SnookerBall.black,
  ]) {
    match = _pointsPot(match, colour);
  }
  expect(match.frameBoundary, isTrue);
  final ended = PointsGameEngine.endMatch(
    match,
    clubBillMinorUnits: 0,
    currencyCode: 'AED',
    eventId: 'end-points-achievement',
    now: DateTime.utc(2026, 12, 7, 1),
  );
  expect(ended, isA<PointsGameAccepted>());
  return (ended as PointsGameAccepted).state;
}

PointsGameState _pointsPot(PointsGameState match, SnookerBall ball) {
  final result = PointsGameEngine.commit(match, PotBall(ball));
  expect(result, isA<PointsGameAccepted>(), reason: '$ball should be on.');
  return (result as PointsGameAccepted).state;
}
