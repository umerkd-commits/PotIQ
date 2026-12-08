import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:cueiq_mobile/features/century/domain/century_game.dart';
import 'package:cueiq_mobile/features/doubles/data/doubles_records.dart';
import 'package:cueiq_mobile/features/doubles/domain/doubles_state.dart';
import 'package:cueiq_mobile/features/points/domain/points_game.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/statistics/domain/mode_statistics.dart';
import 'package:cueiq_mobile/features/team_century/domain/team_century_game.dart';

import 'support/points_test_random.dart';

void main() {
  test('Doubles fluke and tactical insights follow active scorer events', () {
    var match = DoublesBook.start(
      id: 'doubles-insights',
      createdBy: 'owner',
      mode: DoublesMode.v1,
      bestOf: 3,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: [
        for (var slot = 0; slot < 4; slot++)
          DoublesPlayer(
            slot: slot,
            displayName: 'Player $slot',
            isGuest: false,
            userId: slot == 0 ? 'owner' : 'p$slot',
          ),
      ],
    );
    match = DoublesBook.commit(
      match,
      const PotMultipleReds([PotAnnotation.intentional, PotAnnotation.fluke]),
      now: DateTime.utc(2026, 1, 1),
      shotDurationMs: 1500,
    ).match!;
    match = DoublesBook.commit(
      match,
      const SafetyShot(),
      now: DateTime.utc(2026, 1, 1, 0, 0, 3),
      shotDurationMs: 2500,
    ).match!;

    final insights = DoublesEventInsights.fromMatches([match], 'owner');
    expect(insights.pots, 2);
    expect(insights.flukedPots, 1);
    expect(insights.flukeRate, 0.5);
    expect(insights.safeties, 1);
    expect(insights.timedActionCount, 2);
    expect(insights.averageActionDurationMs, 2000);
    expect(insights.medianActionDurationMs, 2000);
    expect(insights.fastestActionDurationMs, 1500);
    expect(insights.longestActionDurationMs, 2500);
    expect(insights.actionDurationHistoryMs, [1500, 2500]);
  });

  test('Doubles action timing excludes undone events and other players', () {
    var match = DoublesBook.start(
      id: 'doubles-timing-undo',
      createdBy: 'owner',
      mode: DoublesMode.v1,
      bestOf: 3,
      frameId: 'frame',
      startedAt: DateTime.utc(2026),
      players: [
        for (var slot = 0; slot < 4; slot++)
          DoublesPlayer(
            slot: slot,
            displayName: 'Player $slot',
            isGuest: false,
            userId: slot == 0 ? 'owner' : 'p$slot',
          ),
      ],
    );
    match = DoublesBook.commit(
      match,
      const PotBall(SnookerBall.red),
      now: DateTime.utc(2026, 1, 1),
      shotDurationMs: 1000,
    ).match!;
    match = DoublesBook.commit(
      match,
      const PotBall(SnookerBall.yellow),
      now: DateTime.utc(2026, 1, 1, 0, 0, 1),
      shotDurationMs: 4000,
    ).match!;
    match = DoublesBook.commit(
      match,
      const MissedPot(),
      now: DateTime.utc(2026, 1, 1, 0, 0, 2),
    ).match!;
    match = DoublesBook.commit(
      match,
      const PotBall(SnookerBall.red),
      now: DateTime.utc(2026, 1, 1, 0, 0, 3),
      shotDurationMs: 9000,
    ).match!;
    match = DoublesBook.commit(
      match,
      const PotBall(SnookerBall.black),
      now: DateTime.utc(2026, 1, 1, 0, 0, 4),
      shotDurationMs: 7000,
    ).match!;
    match = DoublesBook.undo(match).match!;

    final ownerInsights = DoublesEventInsights.fromMatches([match], 'owner');
    final opposingPlayerInsights = DoublesEventInsights.fromMatches([
      match,
    ], 'p1');
    expect(ownerInsights.timedActionCount, 2);
    expect(ownerInsights.averageActionDurationMs, 2500);
    expect(ownerInsights.actionDurationHistoryMs, [1000, 4000]);
    expect(opposingPlayerInsights.timedActionCount, 1);
    expect(opposingPlayerInsights.averageActionDurationMs, 9000);
    expect(opposingPlayerInsights.actionDurationHistoryMs, [9000]);
  });

  test(
    'Points flukes and tactical counts come from effective player events',
    () {
      var match = PointsGameState.start(
        id: 'points-insights',
        createdBy: 'owner',
        players: const [('owner', 'Owner'), ('guest', 'Guest')],
        plannedFrames: 1,
        currencyCode: 'AED',
        minorUnitsPerPoint: 100,
        tDeductionPerPlayer: 0,
        now: DateTime.utc(2026),
        seatRandom: PointsKeepSeatOrderRandom(),
      );
      match = (PointsGameEngine.commit(
        match,
        const PotMultipleReds([PotAnnotation.intentional, PotAnnotation.fluke]),
        now: DateTime.utc(2026, 1, 1),
        shotDurationMs: 1500,
      ) as PointsGameAccepted).state;
      match = (PointsGameEngine.commit(
        match,
        const SafetyShot(),
        now: DateTime.utc(2026, 1, 1, 0, 0, 3),
        shotDurationMs: 2500,
      ) as PointsGameAccepted).state;
      for (var red = 0; red < 13; red++) {
        match = (PointsGameEngine.commit(
          match,
          const PotBall(SnookerBall.red),
        ) as PointsGameAccepted).state;
        match = (PointsGameEngine.commit(
          match,
          const PotBall(SnookerBall.yellow),
        ) as PointsGameAccepted).state;
      }
      for (final colour in const [
        SnookerBall.yellow,
        SnookerBall.green,
        SnookerBall.brown,
        SnookerBall.blue,
        SnookerBall.pink,
        SnookerBall.black,
      ]) {
        match = (PointsGameEngine.commit(
          match,
          PotBall(colour),
        ) as PointsGameAccepted).state;
      }
      match = (PointsGameEngine.endMatch(
        match,
        clubBillMinorUnits: 0,
        currencyCode: 'AED',
      ) as PointsGameAccepted).state;

      final stats = PointsPersonalStatistics.fromMatches([match], 'owner');
      expect(stats.flukedPots, 1);
      expect(stats.safeties, 1);
      expect(stats.snookersLaid, 0);
      expect(stats.timedShots, 2);
      expect(stats.averageShotMs, 2000);
      expect(stats.medianShotMs, 2000);
      expect(stats.fastestShotMs, 1500);
      expect(stats.slowestShotMs, 2500);
      expect(stats.timingTrendMs, [1500, 2500]);
    },
  );

  test(
    'Century personal statistics use effective events and linked player id',
    () {
      var match = CenturyMatchState.start(
        id: 'century-stats',
        createdBy: 'owner',
        players: const [
          (id: 'owner', name: 'Owner', target: 2),
          (id: 'guest', name: 'Guest', target: 100),
        ],
        targetMode: CenturyTargetMode.individual,
        redInPlay: false,
        random: Random(3),
      );
      final scorer = match.currentPlayer!.id;
      final result = CenturyEngine.apply(
        match,
        const CenturyPot(CenturyBall.yellow),
        eventId: 'century-pot',
        now: DateTime.utc(2026, 12, 1),
        shotDurationMs: 1250,
      );
      match = (result as CenturyAccepted).state;
      expect(match.matchEnded, isTrue);

      final stats = CenturyPersonalStatistics.fromMatches([match], scorer);
      expect(stats.matchesPlayed, 1);
      expect(stats.targetsReached, 1);
      expect(stats.pointsScored, 2);
      expect(stats.pots, 1);
      expect(stats.timedActions, 1);
      expect(stats.averageActionMs, 1250);
      expect(stats.medianActionMs, 1250);
      expect(stats.fastestActionMs, 1250);
      expect(stats.longestActionMs, 1250);
      expect(stats.actionDurationHistoryMs, [1250]);
      expect(
        CenturyPersonalStatistics.fromMatches([
          match,
        ], 'unlinked').matchesPlayed,
        0,
      );
    },
  );

  test(
    'Team Century statistics count individual contribution and team result',
    () {
      var match = TeamCenturyMatch.start(
        id: 'team-stats',
        createdBy: 'owner',
        participants: const [
          (id: 'owner', name: 'Owner', team: TeamCenturySide.a),
          (id: 'opponent', name: 'Opponent', team: TeamCenturySide.b),
        ],
        teamAName: 'A',
        teamBName: 'B',
        target: 2,
        redInPlay: false,
      );
      final result = TeamCenturyEngine.apply(
        match,
        const TeamCenturyPot(CenturyBall.yellow),
        eventId: 'team-pot',
        now: DateTime.utc(2026, 12, 2),
        shotDurationMs: 2500,
      );
      match = (result as TeamCenturyAccepted).state;

      final stats = TeamCenturyPersonalStatistics.fromMatches([match], 'owner');
      expect(stats.matchesPlayed, 1);
      expect(stats.teamWins, 1);
      expect(stats.pointsContributed, 2);
      expect(stats.pots, 1);
      expect(stats.timedActions, 1);
      expect(stats.averageActionMs, 2500);
      expect(stats.medianActionMs, 2500);
      expect(stats.fastestActionMs, 2500);
      expect(stats.longestActionMs, 2500);
      expect(stats.actionDurationHistoryMs, [2500]);
    },
  );
}
