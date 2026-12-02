import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('registered and guest players keep separate identities', () async {
    final repository = MemoryMatchRepository();
    final match = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 5,
      players: const [
        MatchParticipant(slot: 0, displayName: 'Alex Player', isGuest: false, userId: 'player-1'),
        MatchParticipant(slot: 1, displayName: 'Walk In', isGuest: true),
      ],
    );
    expect(match.player(0).userId, 'player-1');
    expect(match.player(0).guestId, isNull);
    expect(match.player(1).userId, isNull);
    expect(match.player(1).guestId, isNotNull);
    expect(match.bestOf, 5);

    final committed = await repository.commit(match, const PotBall(SnookerBall.red), shotDurationMs: 1500);
    final saved = committed.match!;
    final row = scoringEventRow(saved.events.single);
    expect(row['user_id'], 'player-1');
    expect(row['guest_player_id'], isNull);
    expect(row['points_awarded'], 1);
    expect(row['shot_duration_ms'], 1500);
    expect(row['event_type'], 'pot');

    final loaded = await repository.getMatch(saved.id);
    expect(loaded!.state.frame.scores, [1, 0]);
    expect(loaded.state.frame.reds, 14);

    final undone = await repository.undo(loaded);
    final afterUndo = await repository.getMatch(saved.id);
    expect(undone.match!.state.frame.reds, 15);
    expect(afterUndo!.state.frame.scores, [0, 0]);
    expect(afterUndo.events, hasLength(2));
    expect(afterUndo.events.last.undoesEventId, saved.events.single.id);
  });

  test('a guest scoring event stores the guest id and no account id', () async {
    final repository = MemoryMatchRepository();
    final match = await repository.startMatch(
      createdBy: 'scorer',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'Guest One', isGuest: true),
        MatchParticipant(slot: 1, displayName: 'Guest Two', isGuest: true),
      ],
    );
    final committed = await repository.commit(match, const SafetyShot());
    final row = scoringEventRow(committed.match!.events.single);
    expect(row['user_id'], isNull);
    expect(row['guest_player_id'], match.player(0).guestId);
    expect(row['event_type'], 'safety');
  });

  test('actions round-trip through the stored event payload', () {
    final actions = <SnookerAction>[
      const PotBall(SnookerBall.pink, alsoPottedBallOn: true),
      const SafetyShot(),
      const MissedPot(),
      const DeclareFoul(
        kind: FoulKind.ballOffTable,
        ballInvolved: SnookerBall.blue,
        cueBallOff: true,
        objectBallsOff: [SnookerBall.red],
        ballsPotted: [SnookerBall.black],
        andMiss: true,
      ),
      const ResolveMiss(MissChoice.replaceAndStrikerPlaysAgain),
      const DecideFreeBall(awarded: true),
      const NominateFreeBall(SnookerBall.brown),
      const DeclareTouchingBall(SnookerBall.yellow),
      const AccidentalMovement(isFoul: true, ball: SnookerBall.green),
      const DeclareStalemate(),
      const ConcedeFrame(slot: 1),
      const ChooseRespottedStriker(0),
    ];
    for (final action in actions) {
      final decoded = actionFromJson(actionToJson(action));
      expect(actionToJson(decoded), actionToJson(action));
    }
  });

  test('statistics and head-to-head come from recorded events', () async {
    final repository = MemoryMatchRepository(
      clock: () => DateTime.utc(2026, 12, 2, 12),
    );
    final first = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(slot: 0, displayName: 'Alex', isGuest: false, userId: 'player-1'),
        MatchParticipant(slot: 1, displayName: 'Sam', isGuest: false, userId: 'player-2'),
      ],
    );
    var match = first;
    final potted = await repository.commit(match, const PotBall(SnookerBall.red), shotDurationMs: 2000);
    match = potted.match!;
    final safety = await repository.commit(match, const SafetyShot(), shotDurationMs: 1000);
    match = safety.match!;
    final foul = await repository.commit(match, const DeclareFoul(kind: FoulKind.inOff));
    match = foul.match!;
    final done = await repository.commit(match, const ConcedeFrame(slot: 1));
    match = done.match!;

    final listed = await repository.listMatches('player-1');
    final stats = PlayerStatistics.fromMatches(listed, 'user:player-1');
    expect(stats.matchesPlayed, 1);
    expect(stats.matchesWon, 1);
    expect(stats.framesWon, 1);
    expect(stats.pots, 1);
    expect(stats.safeties, 1);
    expect(stats.fouls, 0);
    expect(stats.pointsScored, 1);
    expect(stats.highestBreak, 1);
    expect(stats.recordedPotRate, 0.5);
    expect(stats.timedShots, 2);
    expect(stats.averageShotMs, 1500);
    expect(stats.winPercentage, 1);

    final opponent = PlayerStatistics.fromMatches(listed, 'user:player-2');
    expect(opponent.fouls, 1);
    expect(opponent.matchesLost, 1);
    expect(opponent.averageShotMs, isNull);

    final head = HeadToHead.between(listed, 'user:player-1', 'user:player-2');
    expect(head.matches, 1);
    expect(head.winsForFirst, 1);
    expect(head.framesForFirst, 1);
    expect(match.endedAt, isNotNull);
  });

  test('the signed-in profile can be found by search', () async {
    final repository = MemoryMatchRepository();
    await repository.ensureProfile(
      const PlayerAccount(id: 'player-9', email: 'sam@potiq.app', displayName: 'Sam Cue', username: 'sam_cue'),
    );
    final found = await repository.searchPlayers('sam');
    expect(found.single.id, 'player-9');
    expect(await repository.searchPlayers('s'), isEmpty);
  });
}
