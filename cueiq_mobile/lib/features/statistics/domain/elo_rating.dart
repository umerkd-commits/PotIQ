import 'dart:math' as math;

/// Launch rating categories. Points Mode intentionally has no Elo category.
enum EloRatingCategory {
  standardSnooker,
  doubles,
  century,
  teamCentury,
  shootout,
}

enum EloMode { standardSnooker, doubles, century, teamCentury, shootout }

enum EloStanding { provisional, established }

/// An entrant is one player in an individual mode or one partnership/team.
/// All entrants in a team result must contain the same number of registered
/// player IDs so the team update remains zero-sum across individual ratings.
class EloEntrant {
  EloEntrant({required List<String> playerIds, required this.placement})
    : playerIds = List.unmodifiable(playerIds.map((id) => id.trim()));

  final List<String> playerIds;

  /// One-based finishing place. Equal places represent a draw.
  final int placement;
}

/// A completed, identifiable result eligible to affect ratings.
///
/// The caller supplies final placements from the mode's authoritative result.
/// Breaks, pots, and other performance metrics are deliberately not accepted,
/// so a high break cannot independently affect rating.
class EloMatchResult {
  EloMatchResult({
    required this.matchId,
    required this.mode,
    required this.endedAt,
    required List<EloEntrant> entrants,
    this.completed = true,
    this.abandoned = false,
  }) : entrants = List.unmodifiable(entrants);

  final String matchId;
  final EloMode mode;
  final DateTime endedAt;
  final List<EloEntrant> entrants;
  final bool completed;
  final bool abandoned;

  bool get isEligible {
    if (matchId.trim().isEmpty ||
        !completed ||
        abandoned ||
        entrants.length < 2) {
      return false;
    }
    final players = <String>[];
    int? teamSize;
    for (final entrant in entrants) {
      if (entrant.placement < 1 || entrant.playerIds.isEmpty) return false;
      teamSize ??= entrant.playerIds.length;
      if (entrant.playerIds.length != teamSize) return false;
      for (final rawId in entrant.playerIds) {
        final id = rawId.trim();
        if (id.isEmpty) return false;
        players.add(id);
      }
    }
    return players.toSet().length == players.length;
  }
}

/// Explicit rating policy. PotIQ has not adopted rating calibration or a
/// provisional threshold, so callers must provide both rather than silently
/// treating conventional values as product policy.
class EloRatingRules {
  const EloRatingRules({
    required this.initialRating,
    required this.provisionalKFactor,
    required this.establishedKFactor,
    required this.establishedMatchThreshold,
  });

  final double initialRating;
  final double provisionalKFactor;
  final double establishedKFactor;
  final int establishedMatchThreshold;

  void validate() {
    if (!initialRating.isFinite || initialRating < 0) {
      throw ArgumentError.value(initialRating, 'initialRating');
    }
    if (!provisionalKFactor.isFinite || provisionalKFactor <= 0) {
      throw ArgumentError.value(provisionalKFactor, 'provisionalKFactor');
    }
    if (!establishedKFactor.isFinite || establishedKFactor <= 0) {
      throw ArgumentError.value(establishedKFactor, 'establishedKFactor');
    }
    if (establishedMatchThreshold < 1) {
      throw ArgumentError.value(
        establishedMatchThreshold,
        'establishedMatchThreshold',
      );
    }
  }
}

class EloPlayerRating {
  const EloPlayerRating({
    required this.rating,
    required this.matchesPlayed,
    required this.establishedMatchThreshold,
  });

  final double rating;
  final int matchesPlayed;
  final int establishedMatchThreshold;

  EloStanding get standing => matchesPlayed >= establishedMatchThreshold
      ? EloStanding.established
      : EloStanding.provisional;

  bool get isEstablished => standing == EloStanding.established;
}

class EloRatingChange {
  const EloRatingChange({
    required this.matchId,
    required this.playedAt,
    required this.category,
    required this.playerId,
    required this.ratingBefore,
    required this.change,
    required this.ratingAfter,
    required this.matchesPlayedAfter,
    required this.establishedMatchThreshold,
  });

  final String matchId;
  final DateTime playedAt;
  final EloRatingCategory category;
  final String playerId;
  final double ratingBefore;
  final double change;
  final double ratingAfter;
  final int matchesPlayedAfter;
  final int establishedMatchThreshold;

  EloStanding get standingAfter =>
      matchesPlayedAfter >= establishedMatchThreshold
      ? EloStanding.established
      : EloStanding.provisional;
}

class EloRatingSnapshot {
  EloRatingSnapshot({
    required Map<EloRatingCategory, Map<String, EloPlayerRating>> ratings,
    required List<EloRatingChange> history,
    required List<String> excludedMatchIds,
  }) : ratings = Map.unmodifiable({
         for (final entry in ratings.entries)
           entry.key: Map<String, EloPlayerRating>.unmodifiable(entry.value),
       }),
       history = List.unmodifiable(history),
       excludedMatchIds = List.unmodifiable(excludedMatchIds);

  final Map<EloRatingCategory, Map<String, EloPlayerRating>> ratings;
  final List<EloRatingChange> history;

  /// IDs omitted because the result was incomplete, abandoned, anonymous,
  /// malformed, or duplicated in the input batch.
  final List<String> excludedMatchIds;

  EloPlayerRating? ratingFor(EloRatingCategory category, String playerId) =>
      ratings[category]?[playerId];
}

/// Deterministic, results-only Elo calculation for an explicitly supplied set
/// of canonical completed match results.
///
/// Results are rebuilt from their complete event-derived input on every call.
/// This avoids incremental double updates when a client retries the same
/// completed match. Corrected/undone matches must be removed or replaced by
/// their authoritative corrected result before calculation.
class EloRatingEngine {
  const EloRatingEngine._();

  static EloRatingSnapshot calculate(
    Iterable<EloMatchResult> input, {
    required EloRatingRules rules,
  }) {
    rules.validate();
    final results = input.toList();
    final counts = <String, int>{};
    for (final result in results) {
      counts.update(result.matchId, (count) => count + 1, ifAbsent: () => 1);
    }
    final eligible =
        results
            .where((result) => result.isEligible && counts[result.matchId] == 1)
            .toList()
          ..sort((a, b) {
            final time = a.endedAt.toUtc().compareTo(b.endedAt.toUtc());
            return time == 0 ? a.matchId.compareTo(b.matchId) : time;
          });

    final excluded = <String>{
      for (final result in results)
        if (!result.isEligible || counts[result.matchId] != 1) result.matchId,
    }.toList()..sort();
    final ratings = <EloRatingCategory, Map<String, EloPlayerRating>>{};
    final history = <EloRatingChange>[];
    final processedIds = <String>{};

    for (final result in eligible) {
      if (!processedIds.add(result.matchId)) continue;
      final modeCategory = _categoryFor(result.mode);
      _applyResult(result, modeCategory, ratings, history, rules);
    }

    return EloRatingSnapshot(
      ratings: ratings,
      history: history,
      excludedMatchIds: excluded,
    );
  }

  static EloRatingCategory _categoryFor(EloMode mode) => switch (mode) {
    EloMode.standardSnooker => EloRatingCategory.standardSnooker,
    EloMode.doubles => EloRatingCategory.doubles,
    EloMode.century => EloRatingCategory.century,
    EloMode.teamCentury => EloRatingCategory.teamCentury,
    EloMode.shootout => EloRatingCategory.shootout,
  };

  static void _applyResult(
    EloMatchResult result,
    EloRatingCategory category,
    Map<EloRatingCategory, Map<String, EloPlayerRating>> allRatings,
    List<EloRatingChange> history,
    EloRatingRules rules,
  ) {
    final categoryRatings = allRatings.putIfAbsent(
      category,
      () => <String, EloPlayerRating>{},
    );
    final entrantRatings = [
      for (final entrant in result.entrants)
        entrant.playerIds
                .map((id) => categoryRatings[id]?.rating ?? rules.initialRating)
                .reduce((a, b) => a + b) /
            entrant.playerIds.length,
    ];
    final entrantKFactors = [
      for (final entrant in result.entrants)
        entrant.playerIds
                .map((id) {
                  final matches = categoryRatings[id]?.matchesPlayed ?? 0;
                  return matches < rules.establishedMatchThreshold
                      ? rules.provisionalKFactor
                      : rules.establishedKFactor;
                })
                .reduce((a, b) => a + b) /
            entrant.playerIds.length,
    ];
    final deltas = List<double>.filled(result.entrants.length, 0);
    final divisor = result.entrants.length - 1;

    for (var i = 0; i < result.entrants.length; i++) {
      for (var j = i + 1; j < result.entrants.length; j++) {
        final expectedI = _expected(entrantRatings[i], entrantRatings[j]);
        final actualI = _actual(result.entrants[i], result.entrants[j]);
        // Average the two entrant policies to retain a zero-sum match update
        // when one side is provisional and the other is established.
        final pairKFactor = (entrantKFactors[i] + entrantKFactors[j]) / 2;
        final pairDelta = pairKFactor * (actualI - expectedI) / divisor;
        deltas[i] += pairDelta;
        deltas[j] -= pairDelta;
      }
    }

    for (var i = 0; i < result.entrants.length; i++) {
      for (final playerId in result.entrants[i].playerIds) {
        final previous = categoryRatings[playerId];
        final before = previous?.rating ?? rules.initialRating;
        final matchesPlayed = (previous?.matchesPlayed ?? 0) + 1;
        final after = before + deltas[i];
        categoryRatings[playerId] = EloPlayerRating(
          rating: after,
          matchesPlayed: matchesPlayed,
          establishedMatchThreshold: rules.establishedMatchThreshold,
        );
        history.add(
          EloRatingChange(
            matchId: result.matchId,
            playedAt: result.endedAt.toUtc(),
            category: category,
            playerId: playerId,
            ratingBefore: before,
            change: deltas[i],
            ratingAfter: after,
            matchesPlayedAfter: matchesPlayed,
            establishedMatchThreshold: rules.establishedMatchThreshold,
          ),
        );
      }
    }
  }

  static double _expected(double rating, double opponentRating) =>
      (1 / (1 + math.pow(10, (opponentRating - rating) / 400))).toDouble();

  static double _actual(EloEntrant entrant, EloEntrant opponent) {
    if (entrant.placement == opponent.placement) return 0.5;
    return entrant.placement < opponent.placement ? 1 : 0;
  }
}
