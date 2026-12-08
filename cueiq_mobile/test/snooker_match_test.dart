import 'package:cueiq_mobile/features/authentication/auth_repository.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/data/memory_match_repository.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_stats.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'Standard match lengths accept prescribed presets and custom odd values',
    () {
      for (final value in [1, 3, 5, 7, 9, 11, 13, 17, 19, 32767]) {
        expect(MatchBook.validStandardBestOf(value), isTrue);
      }
      for (final value in [0, -1, 2, 18, 32769]) {
        expect(MatchBook.validStandardBestOf(value), isFalse);
      }
    },
  );

  test(
    'quick visit is one replayable event and undo restores prior state',
    () async {
      final repository = MemoryMatchRepository();
      var match = await repository.startMatch(
        createdBy: 'player-1',
        bestOf: 1,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Player A',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(slot: 1, displayName: 'Guest', isGuest: true),
        ],
      );
      match = (await repository.commit(
        match,
        const PotBall(SnookerBall.red),
      )).match!;
      final quick = const RecordQuickVisit(
        points: 24,
        tableState: QuickVisitTableState.redsRemain,
        redsRemaining: 12,
      );
      match = (await repository.commit(match, quick)).match!;

      expect(match.events.last.type, 'quick_visit');
      expect(actionFromJson(actionToJson(quick)), isA<RecordQuickVisit>());
      expect(match.events.last.pointsAwarded, 24);
      expect(match.state.frame.scores, [25, 0]);
      expect(match.state.frame.striker, 1);

      final undo = await repository.undo(match);
      expect(undo.match!.state.frame.scores, [1, 0]);
      expect(undo.match!.state.frame.reds, 14);
      expect(undo.match!.state.frame.striker, 0);
      expect(undo.match!.state.frame.currentBreak, 1);
    },
  );

  test('registered and guest players keep separate identities', () async {
    final repository = MemoryMatchRepository();
    final match = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 5,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex Player',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(slot: 1, displayName: 'Walk In', isGuest: true),
      ],
    );
    expect(match.player(0).userId, 'player-1');
    expect(match.player(0).guestId, isNull);
    expect(match.player(1).userId, isNull);
    expect(match.player(1).guestId, isNotNull);
    expect(match.bestOf, 5);

    final committed = await repository.commit(
      match,
      const PotBall(SnookerBall.red),
      shotDurationMs: 1500,
    );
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
      const PotBall(SnookerBall.red, isFluke: true),
      const PotMultipleReds([PotAnnotation.intentional, PotAnnotation.fluke]),
      const SetFlukeMarker(true),
      const MarkBreakOff('opening-event-id'),
      const MarkSnookerLaid(),
      const RecordEscapeAttempt(successful: true),
      const RecordEscapeAttempt(successful: false),
      const SafetyShot(),
      const MissedPot(),
      const DeclareFoul(
        kind: FoulKind.ballOffTable,
        ballInvolved: SnookerBall.blue,
        cueBallOff: true,
        objectBallsOff: [SnookerBall.red],
        ballsPotted: [SnookerBall.black],
        andMiss: true,
        escapeAttempt: true,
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

  test('Fluke is annotated on the next pot, clears on foul, and replays through undo', () async {
    final repository = MemoryMatchRepository();
    var match = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Sam',
          isGuest: false,
          userId: 'player-2',
        ),
      ],
    );
    match = (await repository.commit(match, const SetFlukeMarker(true))).match!;
    final potted = (await repository.commit(
      match,
      const PotBall(SnookerBall.red),
    )).match!;
    expect((potted.events.last.action as PotBall).isFluke, isTrue);
    expect(potted.state.frame.scores, [1, 0]);
    expect(potted.state.frame.flukeArmed, isFalse);
    expect(describeAction(potted.events.last.action), contains('Fluke'));

    final undone = (await repository.undo(potted)).match!;
    expect(undone.state.frame.flukeArmed, isTrue);
    expect(undone.state.frame.scores, [0, 0]);
    final fouled = (await repository.commit(
      undone,
      const DeclareFoul(kind: FoulKind.inOff),
    )).match!;
    expect(fouled.state.frame.flukeArmed, isFalse);
    expect(
      MatchBook.replay(fouled.bestOf, fouled.events).frame.flukeArmed,
      isFalse,
    );
  });

  test('Fluke annotates a colour after red-colour-red and clears after a non-pot action', () async {
    final repository = MemoryMatchRepository();
    var match = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 3,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Sam',
          isGuest: false,
          userId: 'player-2',
        ),
      ],
    );
    match = (await repository.commit(
      match,
      const PotBall(SnookerBall.red),
    )).match!;
    match = (await repository.commit(
      match,
      const PotBall(SnookerBall.black),
    )).match!;
    match = (await repository.commit(match, const MissedPot())).match!;
    expect(match.state.frame.striker, 1);
    expect(match.state.frame.awaitingColour, isFalse);
    match = (await repository.commit(
      match,
      const PotBall(SnookerBall.red),
    )).match!;
    match = (await repository.commit(match, const SetFlukeMarker(true))).match!;
    final colour = (await repository.commit(
      match,
      const PotBall(SnookerBall.blue),
    )).match!;
    expect((colour.events.last.action as PotBall).isFluke, isTrue);
    expect(colour.state.frame.scores, [8, 6]);
    expect(colour.state.frame.flukeArmed, isFalse);

    final armed = (await repository.commit(
      colour,
      const SetFlukeMarker(true),
    )).match!;
    final safety = (await repository.commit(armed, const SafetyShot())).match!;
    expect(safety.state.frame.flukeArmed, isFalse);
    expect(
      MatchBook.replay(safety.bestOf, safety.events).frame.flukeArmed,
      isFalse,
    );
  });

  test('snooker and escape events persist, replay, undo, and count one snooker across attempts', () async {
    final repository = MemoryMatchRepository();
    var match = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Sam',
          isGuest: false,
          userId: 'player-2',
        ),
      ],
    );
    match = (await repository.commit(match, const MarkSnookerLaid())).match!;
    expect(match.state.frame.snookerInPlay, isTrue);
    expect(match.state.frame.striker, 1);
    final secondLay = await repository.commit(match, const MarkSnookerLaid());
    expect(secondLay.error, contains('current snooker'));

    match = (await repository.commit(
      match,
      const DeclareFoul(
        kind: FoulKind.failedToHitBallOn,
        andMiss: true,
        escapeAttempt: true,
      ),
    )).match!;
    expect(match.state.frame.scores, [4, 0]);
    expect(
      match.events.where(
        (event) =>
            event.action is DeclareFoul &&
            (event.action as DeclareFoul).escapeAttempt,
      ),
      hasLength(1),
    );
    match = (await repository.commit(
      match,
      const ResolveMiss(MissChoice.strikerPlaysAgain),
    )).match!;
    expect(match.state.frame.snookerInPlay, isTrue);
    match = (await repository.commit(
      match,
      const RecordEscapeAttempt(successful: true),
    )).match!;
    expect(match.state.frame.snookerInPlay, isFalse);
    expect(match.state.frame.scores, [4, 0]);
    expect(match.state.frame.striker, 0);

    final stats = PlayerStatistics.fromMatches([match], 'user:player-2');
    expect(stats.snookersLaid, 0);
    expect(stats.timesSnookered, 1);
    expect(stats.escapeAttempts, 2);
    expect(stats.failedEscapes, 1);
    expect(stats.successfulEscapes, 1);
    expect(
      MatchBook.replay(match.bestOf, match.events).frame.snookerInPlay,
      isFalse,
    );

    final undone = (await repository.undo(match)).match!;
    expect(undone.state.frame.snookerInPlay, isTrue);
    final undoneStats = PlayerStatistics.fromMatches([undone], 'user:player-2');
    expect(undoneStats.snookersLaid, 0);
    expect(undoneStats.timesSnookered, 1);
    expect(undoneStats.escapeAttempts, 1);
    expect(undoneStats.failedEscapes, 1);
    expect(undoneStats.successfulEscapes, 0);
  });

  test(
    'opening break-off marks the recorded first shot and preserves its player',
    () async {
      final repository = MemoryMatchRepository();
      final started = await repository.startMatch(
        createdBy: 'player-1',
        bestOf: 3,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Alex',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Sam',
            isGuest: false,
            userId: 'player-2',
          ),
        ],
      );
      final opening = (await repository.commit(
        started,
        const SafetyShot(),
      )).match!;
      final marked = (await repository.commit(
        opening,
        MarkBreakOff(opening.events.single.id),
      )).match!;
      expect(marked.events.last.playerSlot, 0);
      expect(marked.events.last.type, 'break_off');
      expect(marked.state.frame.striker, 1);
      expect(MatchBook.replay(marked.bestOf, marked.events).frame.striker, 1);
      final undone = (await repository.undo(marked)).match!;
      expect(undone.state.frame.striker, 1);
      expect(MatchBook.replay(undone.bestOf, undone.events).frame.striker, 1);
      expect(undone.events[1].action, isA<MarkBreakOff>());
      expect(
        (await repository.commit(
          marked,
          MarkBreakOff(opening.events.single.id),
        )).error,
        contains('already marked'),
      );
    },
  );

  test(
    'multi-red event stores one event, its annotations, points, and statistics',
    () async {
      final repository = MemoryMatchRepository();
      final started = await repository.startMatch(
        createdBy: 'player-1',
        bestOf: 1,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Alex',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Sam',
            isGuest: false,
            userId: 'player-2',
          ),
        ],
      );
      final scored = (await repository.commit(
        started,
        const PotMultipleReds([
          PotAnnotation.intentional,
          PotAnnotation.fluke,
          PotAnnotation.intentional,
        ]),
      )).match!;
      expect(scored.events, hasLength(1));
      expect(scored.events.single.pointsAwarded, 3);
      expect(scored.state.frame.reds, 12);
      expect(scored.state.frame.currentBreak, 3);
      expect(scored.state.frame.striker, 0);
      final decoded = actionFromJson(
        actionToJson(scored.events.single.action),
      ) as PotMultipleReds;
      expect(decoded.annotations, [
        PotAnnotation.intentional,
        PotAnnotation.fluke,
        PotAnnotation.intentional,
      ]);
      final stats = PlayerStatistics.fromMatches([scored], 'user:player-1');
      expect(stats.pots, 3);
      expect(stats.recordedAttempts, 1);
      expect(stats.pointsScored, 3);
      final undone = (await repository.undo(scored)).match!;
      expect(undone.state.frame.scores, [0, 0]);
      expect(undone.state.frame.reds, 15);
      expect(undone.events.first.action, isA<PotMultipleReds>());
      expect(MatchBook.replay(undone.bestOf, undone.events).frame.reds, 15);
    },
  );

  test('statistics and head-to-head come from recorded events', () async {
    final repository = MemoryMatchRepository(
      clock: () => DateTime.utc(2026, 12, 2, 12),
    );
    final first = await repository.startMatch(
      createdBy: 'player-1',
      bestOf: 1,
      players: const [
        MatchParticipant(
          slot: 0,
          displayName: 'Alex',
          isGuest: false,
          userId: 'player-1',
        ),
        MatchParticipant(
          slot: 1,
          displayName: 'Sam',
          isGuest: false,
          userId: 'player-2',
        ),
      ],
    );
    var match = first;
    final potted = await repository.commit(
      match,
      const PotBall(SnookerBall.red),
      shotDurationMs: 2000,
    );
    match = potted.match!;
    final safety = await repository.commit(
      match,
      const SafetyShot(),
      shotDurationMs: 1000,
    );
    match = safety.match!;
    final foul = await repository.commit(
      match,
      const DeclareFoul(kind: FoulKind.inOff),
    );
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

  test(
    'fluke and timing statistics follow per-red annotations and event undo',
    () async {
      final repository = MemoryMatchRepository();
      var match = await repository.startMatch(
        createdBy: 'player-1',
        bestOf: 1,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Alex',
            isGuest: false,
            userId: 'player-1',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Sam',
            isGuest: false,
            userId: 'player-2',
          ),
        ],
      );
      match = (await repository.commit(
        match,
        const PotMultipleReds([PotAnnotation.intentional, PotAnnotation.fluke]),
        shotDurationMs: 3000,
      )).match!;
      match = (await repository.commit(
        match,
        const SafetyShot(),
        shotDurationMs: 1000,
      )).match!;

      final stats = PlayerStatistics.fromMatches([match], 'user:player-1');
      expect(stats.pots, 2);
      expect(stats.flukedPots, 1);
      expect(stats.flukedPotRate, 0.5);
      expect(stats.timedShots, 2);
      expect(stats.averageShotMs, 2000);
      expect(stats.medianShotMs, 2000);
      expect(stats.fastestShotMs, 1000);
      expect(stats.slowestShotMs, 3000);
      expect(stats.timingTrendMs, [3000, 1000]);

      match = (await repository.undo(match)).match!;
      match = (await repository.undo(match)).match!;
      final afterUndo = PlayerStatistics.fromMatches([match], 'user:player-1');
      expect(afterUndo.flukedPots, 0);
      expect(afterUndo.timedShots, 0);
      expect(afterUndo.safeties, 0);
    },
  );

  test('the signed-in profile can be found by search', () async {
    final repository = MemoryMatchRepository();
    await repository.ensureProfile(
      const PlayerAccount(
        id: 'player-9',
        email: 'sam@potiq.app',
        displayName: 'Sam Cue',
        username: 'sam_cue',
      ),
    );
    final found = await repository.searchPlayers('sam');
    expect(found.single.id, 'player-9');
    expect(await repository.searchPlayers('s'), isEmpty);
  });

  test(
    'a potted escape is counted as a successful escape and undo removes it',
    () async {
      final repository = MemoryMatchRepository();
      var match = await repository.startMatch(
        createdBy: 'player-a',
        bestOf: 1,
        players: const [
          MatchParticipant(
            slot: 0,
            displayName: 'Player A',
            isGuest: false,
            userId: 'player-a',
          ),
          MatchParticipant(
            slot: 1,
            displayName: 'Player B',
            isGuest: false,
            userId: 'player-b',
          ),
        ],
      );
      match = (await repository.commit(match, const MarkSnookerLaid())).match!;
      match = (await repository.commit(
        match,
        const PotBall(SnookerBall.red),
      )).match!;
      var stats = PlayerStatistics.fromMatches([match], 'user:player-b');
      expect(stats.escapeAttempts, 1);
      expect(stats.successfulEscapes, 1);
      expect(stats.pots, 1);

      match = (await repository.undo(match)).match!;
      stats = PlayerStatistics.fromMatches([match], 'user:player-b');
      expect(stats.escapeAttempts, 0);
      expect(stats.successfulEscapes, 0);
    },
  );
}
