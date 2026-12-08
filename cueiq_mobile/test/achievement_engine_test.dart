import 'package:cueiq_mobile/features/achievements/domain/achievement_engine.dart';
import 'package:cueiq_mobile/features/achievements/domain/achievement_evidence_mapper.dart';
import 'package:cueiq_mobile/features/snooker/data/match_records.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_actions.dart';
import 'package:cueiq_mobile/features/snooker/domain/snooker_ball.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog IDs are stable and omit unsupported maximum-break claims', () {
    final ids = AchievementCatalog.definitions.map((item) => item.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    expect(ids, hasLength(100));
    expect(
      ids.any((id) => id.contains('147') || id.contains('maximum')),
      isFalse,
    );
  });

  test('each supported mode has seven stable tiers with real participation targets', () {
    expect(AchievementTier.values, [
      AchievementTier.bronze,
      AchievementTier.silver,
      AchievementTier.gold,
      AchievementTier.platinum,
      AchievementTier.diamond,
      AchievementTier.master,
      AchievementTier.predator,
    ]);
    for (final mode in AchievementMode.values) {
      final ladder = AchievementCatalog.definitions
          .where((item) => item.id.startsWith('mode_${mode.name}_'))
          .toList();
      expect(ladder, hasLength(7));
      expect(ladder.map((item) => item.tier), AchievementTier.values);
      expect(ladder.map((item) => item.threshold), [
        1,
        5,
        20,
        50,
        100,
        250,
        500,
      ]);
    }
  });

  test(
    'streak, 50-plus consistency and verified comeback use only dated evidence',
    () {
      final matches = [
        for (var index = 0; index < 4; index++)
          AchievementMatchEvidence(
            matchId: 'match-$index',
            mode: AchievementMode.standardSnooker,
            completed: true,
            completedAt: DateTime.utc(2026, 12, index + 1),
            won: index != 3,
            framesWon: 1,
            breaks: const [AchievementBreakEvidence(points: 50)],
            confidence: AchievementConfidence.multiplayerConfirmed,
            comeback: index == 2,
          ),
      ];
      final evaluation = AchievementEngine.evaluate(matches);
      AchievementProgress item(String id) => evaluation.items.firstWhere(
        (progress) => progress.definition.id == id,
      );

      expect(item('streak_3').value, 3);
      expect(item('streak_5').unlocked, isFalse);
      expect(item('verified_matches_1').unlocked, isTrue);
      expect(item('fifty_breaks_5').value, 4);
      expect(item('verified_comebacks_1').unlocked, isTrue);
      expect(
        item('verified_comebacks_1').unlockedAt,
        DateTime.utc(2026, 12, 3),
      );
    },
  );

  test(
    'completed event evidence unlocks only milestones supported by records',
    () {
      const match = AchievementMatchEvidence(
        matchId: 'match-1',
        mode: AchievementMode.standardSnooker,
        completed: true,
        won: true,
        framesWon: 1,
        breaks: [
          AchievementBreakEvidence(points: 101),
          AchievementBreakEvidence(points: 30),
        ],
        events: [
          AchievementEventEvidence(
            kind: AchievementEventKind.pot,
            points: 7,
            isFluke: true,
          ),
          AchievementEventEvidence(kind: AchievementEventKind.safety),
          AchievementEventEvidence(kind: AchievementEventKind.snookerLaid),
          AchievementEventEvidence(
            kind: AchievementEventKind.escapeAttempt,
            escapeSuccessful: true,
          ),
          AchievementEventEvidence(
            kind: AchievementEventKind.escapeAttempt,
            escapeSuccessful: false,
          ),
          // A quick visit must never be reinterpreted as a fluke or tactic.
          AchievementEventEvidence(
            kind: AchievementEventKind.pot,
            isFluke: true,
            detailedScoring: false,
          ),
        ],
      );

      final result = AchievementEngine.evaluate([match]);
      final byId = {for (final item in result.items) item.definition.id: item};
      expect(byId['match_first']!.unlocked, isTrue);
      expect(byId['win_first']!.unlocked, isTrue);
      expect(byId['frames_first']!.unlocked, isTrue);
      expect(byId['break_century']!.unlocked, isTrue);
      expect(byId['break_seventy']!.value, 101);
      expect(byId['break_first']!.value, 2);
      expect(byId['fluke_first']!.value, 1);
      expect(byId['safety_first']!.value, 1);
      expect(byId['snooker_first']!.value, 1);
      expect(byId['escape_first']!.value, 1);
      expect(byId['escape_ten']!.unlocked, isFalse);
      expect(
        byId['fluke_first']!.confidence,
        AchievementConfidence.selfRecorded,
      );
      expect(byId['fluke_first']!.evidenceMatchIds, ['match-1']);
    },
  );

  test('progress ignores in-progress records and duplicate copies', () {
    const completed = AchievementMatchEvidence(
      matchId: 'same-id',
      mode: AchievementMode.doublesVisit,
      completed: true,
      won: true,
      framesWon: 2,
    );
    const stale = AchievementMatchEvidence(
      matchId: 'same-id',
      mode: AchievementMode.doublesVisit,
      completed: false,
      framesWon: 0,
    );
    const inProgress = AchievementMatchEvidence(
      matchId: 'in-progress',
      mode: AchievementMode.standardSnooker,
      completed: false,
      won: true,
      framesWon: 1,
    );

    final items = AchievementEngine.evaluate([stale, completed, inProgress])
        .items;
    final firstDoubles = items.firstWhere(
      (item) => item.definition.id == 'doubles_first',
    );
    final firstVictory = items.firstWhere(
      (item) => item.definition.id == 'win_first',
    );
    expect(firstDoubles.value, 1);
    expect(firstDoubles.evidenceMatchIds, ['same-id']);
    expect(firstVictory.value, 1);
  });

  test('achievements are derived and can be revoked after a correction', () {
    const match = AchievementMatchEvidence(
      matchId: 'correctable',
      mode: AchievementMode.standardSnooker,
      completed: true,
      framesWon: 0,
      breaks: [AchievementBreakEvidence(points: 50)],
      events: [
        AchievementEventEvidence(kind: AchievementEventKind.pot, isFluke: true),
      ],
    );
    final before = AchievementEngine.evaluate([match]);
    final after = AchievementEngine.evaluate(const []);
    expect(
      before.items
          .firstWhere((item) => item.definition.id == 'fluke_first')
          .unlocked,
      isTrue,
    );
    expect(
      after.items
          .firstWhere((item) => item.definition.id == 'fluke_first')
          .unlocked,
      isFalse,
    );
    expect(
      after.items
          .firstWhere((item) => item.definition.id == 'break_fifty')
          .value,
      0,
    );
  });

  test('confidence reflects trusted source tags without upgrading personal archives', () {
    const evidence = AchievementMatchEvidence(
      matchId: 'confirmed',
      mode: AchievementMode.standardSnooker,
      completed: true,
      framesWon: 0,
      confidence: AchievementConfidence.multiplayerConfirmed,
    );
    final progress = AchievementEngine.evaluate([evidence]).items
        .firstWhere((item) => item.definition.id == 'match_first');
    expect(progress.confidence, AchievementConfidence.multiplayerConfirmed);
  });

  test(
    'Standard mapper excludes undone Fluke events and counts completed results',
    () {
      final initial = MatchBook.start(
        id: 'mapped-match',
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
            isGuest: true,
            guestId: 'guest-b',
          ),
        ],
        frameId: 'frame-1',
        startedAt: DateTime.utc(2026, 12, 7),
      );
      final potted = MatchBook.commit(
        initial,
        const PotBall(SnookerBall.red, isFluke: true),
        now: DateTime.utc(2026, 12, 7, 12),
      ).match!;
      final corrected = MatchBook.undo(
        potted,
        now: DateTime.utc(2026, 12, 7, 12, 1),
      ).match!;
      final complete = MatchBook.commit(
        corrected,
        const ConcedeFrame(slot: 0),
        now: DateTime.utc(2026, 12, 7, 12, 2),
      ).match!;

      final evidence = AchievementEvidenceMapper.standardSnooker([
        complete,
      ], 'player-a');
      final evaluated = AchievementEngine.evaluate(evidence);
      expect(
        evaluated.items
            .firstWhere((item) => item.definition.id == 'match_first')
            .unlocked,
        isTrue,
      );
      expect(
        evaluated.items
            .firstWhere((item) => item.definition.id == 'fluke_first')
            .unlocked,
        isFalse,
      );
    },
  );
}
