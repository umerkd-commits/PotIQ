import 'package:cueiq_mobile/features/statistics/domain/elo_rating.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2026, 1, 1);
  const rules = EloRatingRules(
    initialRating: 1000,
    provisionalKFactor: 32,
    establishedKFactor: 16,
    establishedMatchThreshold: 20,
  );

  test('equal-rated win and loss update reproducibly from match results', () {
    final result = EloMatchResult(
      matchId: 'm1',
      mode: EloMode.standardSnooker,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['b'], placement: 2),
      ],
    );

    final first = EloRatingEngine.calculate([result], rules: rules);
    final second = EloRatingEngine.calculate([result], rules: rules);

    expect(
      first.ratingFor(EloRatingCategory.standardSnooker, 'a')!.rating,
      1016,
    );
    expect(
      first.ratingFor(EloRatingCategory.standardSnooker, 'b')!.rating,
      984,
    );
    expect(first.ratings.keys, {EloRatingCategory.standardSnooker});
    expect(
      first.history.map((entry) => entry.ratingAfter),
      second.history.map((entry) => entry.ratingAfter),
    );
  });

  test('draw changes ratings by expected score and remains zero-sum', () {
    final result = EloMatchResult(
      matchId: 'draw',
      mode: EloMode.shootout,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['b'], placement: 1),
      ],
    );

    final snapshot = EloRatingEngine.calculate([result], rules: rules);

    expect(snapshot.ratingFor(EloRatingCategory.shootout, 'a')!.rating, 1000);
    expect(snapshot.ratingFor(EloRatingCategory.shootout, 'b')!.rating, 1000);
  });

  test('the configured match threshold establishes a rating per category', () {
    final results = [
      for (var i = 0; i < 20; i++)
        EloMatchResult(
          matchId: 'm$i',
          mode: EloMode.century,
          endedAt: start.add(Duration(days: i)),
          entrants: [
            EloEntrant(playerIds: ['a'], placement: 1),
            EloEntrant(playerIds: ['b'], placement: 2),
          ],
        ),
    ];

    final snapshot = EloRatingEngine.calculate(results, rules: rules);
    final established = snapshot.ratingFor(EloRatingCategory.century, 'a')!;

    expect(established.matchesPlayed, 20);
    expect(established.standing, EloStanding.established);
    expect(snapshot.ratingFor(EloRatingCategory.standardSnooker, 'a'), isNull);
  });

  test('incomplete, abandoned, anonymous, malformed and duplicate results are excluded', () {
    final valid = EloMatchResult(
      matchId: 'valid',
      mode: EloMode.standardSnooker,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['b'], placement: 2),
      ],
    );
    final incomplete = EloMatchResult(
      matchId: 'incomplete',
      mode: EloMode.standardSnooker,
      endedAt: start,
      completed: false,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['c'], placement: 2),
      ],
    );
    final abandoned = EloMatchResult(
      matchId: 'abandoned',
      mode: EloMode.standardSnooker,
      endedAt: start,
      abandoned: true,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['d'], placement: 2),
      ],
    );
    final anonymous = EloMatchResult(
      matchId: 'anonymous',
      mode: EloMode.standardSnooker,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: [' '], placement: 2),
      ],
    );

    final snapshot = EloRatingEngine.calculate([
      valid,
      incomplete,
      abandoned,
      anonymous,
      valid,
    ], rules: rules);

    expect(snapshot.ratingFor(EloRatingCategory.standardSnooker, 'a'), isNull);
    expect(snapshot.excludedMatchIds.toSet(), {
      'valid',
      'incomplete',
      'abandoned',
      'anonymous',
    });
  });

  test(
    'equal-sized teams receive the same team update and preserve zero sum',
    () {
      final result = EloMatchResult(
        matchId: 'doubles',
        mode: EloMode.doubles,
        endedAt: start,
        entrants: [
          EloEntrant(playerIds: ['a1', 'a2'], placement: 1),
          EloEntrant(playerIds: ['b1', 'b2'], placement: 2),
        ],
      );

      final snapshot = EloRatingEngine.calculate([result], rules: rules);
      final ratings = snapshot.ratings[EloRatingCategory.doubles]!;

      expect(ratings['a1']!.rating, 1016);
      expect(ratings['a2']!.rating, 1016);
      expect(ratings['b1']!.rating, 984);
      expect(ratings['b2']!.rating, 984);
      expect(
        ratings.values.fold<double>(0, (sum, row) => sum + row.rating),
        4000,
      );
    },
  );

  test('rating and provisional policies are caller-configured', () {
    final result = EloMatchResult(
      matchId: 'custom',
      mode: EloMode.teamCentury,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['b'], placement: 2),
      ],
    );

    final snapshot = EloRatingEngine.calculate(
      [result],
      rules: const EloRatingRules(
        initialRating: 1000,
        provisionalKFactor: 16,
        establishedKFactor: 8,
        establishedMatchThreshold: 20,
      ),
    );

    final rating = snapshot.ratingFor(EloRatingCategory.teamCentury, 'a')!;
    expect(rating.rating, 1008);
    expect(rating.isEstablished, isFalse);
  });

  test('ranking categories never combine non-comparable modes', () {
    final snooker = EloMatchResult(
      matchId: 'snooker',
      mode: EloMode.standardSnooker,
      endedAt: start,
      entrants: [
        EloEntrant(playerIds: ['a'], placement: 1),
        EloEntrant(playerIds: ['b'], placement: 2),
      ],
    );
    final century = EloMatchResult(
      matchId: 'century',
      mode: EloMode.century,
      endedAt: start.add(const Duration(days: 1)),
      entrants: [
        EloEntrant(playerIds: ['b'], placement: 1),
        EloEntrant(playerIds: ['c'], placement: 2),
      ],
    );

    final snapshot = EloRatingEngine.calculate([
      snooker,
      century,
    ], rules: rules);

    expect(snapshot.ratings.keys, {
      EloRatingCategory.standardSnooker,
      EloRatingCategory.century,
    });
    expect(
      snapshot.ratingFor(EloRatingCategory.standardSnooker, 'b')!.rating,
      984,
    );
    expect(snapshot.ratingFor(EloRatingCategory.century, 'b')!.rating, 1016);
  });

  test('rating policy rejects a missing or invalid provisional threshold', () {
    expect(
      () => EloRatingRules(
        initialRating: 1000,
        provisionalKFactor: 32,
        establishedKFactor: 16,
        establishedMatchThreshold: 0,
      ).validate(),
      throwsArgumentError,
    );
  });

  test(
    'provisional and established K factors switch at the configured match',
    () {
      final results = [
        for (var index = 0; index < 21; index++)
          EloMatchResult(
            matchId: 'k-factor-$index',
            mode: EloMode.standardSnooker,
            endedAt: start.add(Duration(days: index)),
            entrants: [
              EloEntrant(playerIds: ['a'], placement: 1),
              EloEntrant(playerIds: ['b'], placement: 2),
            ],
          ),
      ];
      const configured = EloRatingRules(
        initialRating: 1000,
        provisionalKFactor: 40,
        establishedKFactor: 20,
        establishedMatchThreshold: 20,
      );

      final snapshot = EloRatingEngine.calculate(results, rules: configured);
      final history = snapshot.history
          .where((change) => change.playerId == 'a')
          .toList();

      expect(history[19].change, greaterThan(history[20].change));
      expect(history[19].matchesPlayedAfter, 20);
      expect(history[20].matchesPlayedAfter, 21);
      expect(
        snapshot.ratings[EloRatingCategory.standardSnooker]!.values
            .fold<double>(0, (sum, rating) => sum + rating.rating),
        closeTo(2000, 0.000001),
      );
    },
  );
}
