/// Stable mode keys used by the first data-backed PotIQ achievements.
///
/// These keys describe independently scored formats; they must not be
/// combined into one competitive rating.
enum AchievementMode {
  standardSnooker,
  doublesVisit,
  doublesAlternateShot,
  century,
  teamCentury,
  shootout,
  points,
}

/// Confidence describes how the underlying match was recorded. It does not
/// claim that PotIQ independently observed the physical game.
enum AchievementConfidence { selfRecorded, multiplayerConfirmed }

enum AchievementTier {
  bronze,
  silver,
  gold,
  platinum,
  diamond,
  master,
  predator,
}

enum AchievementEventKind { pot, safety, snookerLaid, escapeAttempt }

/// A factual event projection from an effective (not undone) match event.
/// Quick Scoring contributes match/participation data, but its incomplete
/// ball-by-ball data cannot support fluke or tactical badges.
class AchievementEventEvidence {
  const AchievementEventEvidence({
    required this.kind,
    this.points = 0,
    this.isFluke = false,
    this.escapeSuccessful,
    this.detailedScoring = true,
    this.occurredAt,
  });

  final AchievementEventKind kind;
  final int points;
  final bool isFluke;
  final bool? escapeSuccessful;
  final bool detailedScoring;
  final DateTime? occurredAt;
}

class AchievementBreakEvidence {
  const AchievementBreakEvidence({required this.points});

  /// A break is included only after the owning game engine closes and records
  /// it. An in-progress current break is not an achievement input.
  final int points;
}

class AchievementMatchEvidence {
  const AchievementMatchEvidence({
    required this.matchId,
    required this.mode,
    required this.completed,
    required this.framesWon,
    this.won = false,
    this.comeback = false,
    this.breaks = const [],
    this.events = const [],
    this.confidence = AchievementConfidence.selfRecorded,
    this.completedAt,
  });

  final String matchId;
  final AchievementMode mode;
  final bool completed;
  final bool won;
  final bool comeback;
  final int framesWon;
  final List<AchievementBreakEvidence> breaks;
  final List<AchievementEventEvidence> events;
  final AchievementConfidence confidence;
  final DateTime? completedAt;
}

enum AchievementMetric {
  completedMatches,
  matchWins,
  framesWon,
  completedBreaks,
  highestBreak,
  flukes,
  safeties,
  snookersLaid,
  successfulEscapes,
  distinctModes,
  winningStreak,
  verifiedMatches,
  fiftyPointBreaks,
  verifiedComebacks,
}

class AchievementDefinition {
  const AchievementDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.metric,
    required this.threshold,
    required this.modes,
    this.detailedScoringOnly = false,
    this.tierOverride,
  });

  /// IDs are permanent storage/API identifiers. Never derive them from copy.
  final String id;
  final String title;
  final String description;
  final AchievementMetric metric;
  final int threshold;
  final Set<AchievementMode> modes;
  final bool detailedScoringOnly;
  final AchievementTier? tierOverride;

  AchievementTier get tier => tierOverride ?? _tierFor(metric, threshold);

  static AchievementTier _tierFor(AchievementMetric metric, int threshold) =>
      switch (metric) {
        AchievementMetric.highestBreak =>
          threshold >= 147
              ? AchievementTier.predator
              : threshold >= 100
              ? AchievementTier.master
              : threshold >= 70
              ? AchievementTier.diamond
              : threshold >= 50
              ? AchievementTier.platinum
              : threshold >= 30
              ? AchievementTier.gold
              : threshold >= 20
              ? AchievementTier.silver
              : AchievementTier.bronze,
        AchievementMetric.completedMatches || AchievementMetric.matchWins =>
          threshold >= 250
              ? AchievementTier.predator
              : threshold >= 100
              ? AchievementTier.master
              : threshold >= 50
              ? AchievementTier.diamond
              : threshold >= 25
              ? AchievementTier.gold
              : threshold >= 10
              ? AchievementTier.silver
              : AchievementTier.bronze,
        AchievementMetric.completedBreaks =>
          threshold >= 100
              ? AchievementTier.predator
              : threshold >= 50
              ? AchievementTier.master
              : threshold >= 25
              ? AchievementTier.diamond
              : threshold >= 10
              ? AchievementTier.platinum
              : threshold >= 5
              ? AchievementTier.gold
              : AchievementTier.bronze,
        _ =>
          threshold >= 250
              ? AchievementTier.predator
              : threshold >= 100
              ? AchievementTier.master
              : threshold >= 50
              ? AchievementTier.diamond
              : threshold >= 25
              ? AchievementTier.platinum
              : threshold >= 10
              ? AchievementTier.gold
              : threshold >= 5
              ? AchievementTier.silver
              : AchievementTier.bronze,
      };
}

class AchievementProgress {
  const AchievementProgress({
    required this.definition,
    required this.value,
    required this.evidenceMatchIds,
    required this.confidence,
    this.unlockedAt,
  });

  final AchievementDefinition definition;
  final int value;
  final List<String> evidenceMatchIds;
  final AchievementConfidence confidence;
  final DateTime? unlockedAt;

  int get target => definition.threshold;
  bool get unlocked => value >= target;
  double get fraction => (value / target).clamp(0.0, 1.0);
}

/// Derived achievement state. It is intentionally not persisted as an
/// irreversible unlock: corrected or undone match logs immediately change
/// progress and can revoke a badge with transparent recomputation.
class AchievementEvaluation {
  const AchievementEvaluation(this.items);
  final List<AchievementProgress> items;

  List<AchievementProgress> get unlocked =>
      items.where((item) => item.unlocked).toList(growable: false);
}

abstract final class AchievementCatalog {
  static const modes = {
    AchievementMode.standardSnooker,
    AchievementMode.doublesVisit,
    AchievementMode.doublesAlternateShot,
  };

  /// Base badges use only recorded evidence; a further seven-tier mode
  /// ladder supplies participation progression for every supported variant.
  /// A 147/maximum badge remains absent until the event log can prove a valid
  /// complete clearance rather than an aggregate total.
  static final definitions = <AchievementDefinition>[
    ..._coreDefinitions,
    ..._modeProgression(),
    ..._competitiveProgression(),
  ];

  static const _coreDefinitions = <AchievementDefinition>[
    AchievementDefinition(
      id: 'match_first',
      title: 'First Match',
      description: 'Complete your first recorded match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'match_ten',
      title: 'Regular Player',
      description: 'Complete 10 recorded matches.',
      metric: AchievementMetric.completedMatches,
      threshold: 10,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'match_twenty_five',
      title: 'Match Regular',
      description: 'Complete 25 recorded matches.',
      metric: AchievementMetric.completedMatches,
      threshold: 25,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'win_first',
      title: 'First Victory',
      description: 'Win your first recorded match.',
      metric: AchievementMetric.matchWins,
      threshold: 1,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'win_five',
      title: 'Winning Form',
      description: 'Win five recorded matches.',
      metric: AchievementMetric.matchWins,
      threshold: 5,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'win_twenty_five',
      title: 'Consistent Competitor',
      description: 'Win 25 recorded matches.',
      metric: AchievementMetric.matchWins,
      threshold: 25,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'frames_first',
      title: 'Frame Winner',
      description: 'Win your first recorded frame.',
      metric: AchievementMetric.framesWon,
      threshold: 1,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'frames_fifty',
      title: 'Fifty Frames',
      description: 'Win 50 recorded frames.',
      metric: AchievementMetric.framesWon,
      threshold: 50,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'frames_two_hundred',
      title: 'Two Hundred Frames',
      description: 'Win 200 recorded frames.',
      metric: AchievementMetric.framesWon,
      threshold: 200,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_first',
      title: 'Break Builder',
      description: 'Record your first completed break.',
      metric: AchievementMetric.completedBreaks,
      threshold: 1,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_twenty',
      title: 'Break Builder 20',
      description: 'Complete a break of 20 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 20,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_thirty',
      title: 'Rising Star',
      description: 'Complete a break of 30 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 30,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_fifty',
      title: 'Half Century',
      description: 'Complete a break of 50 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 50,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_seventy',
      title: 'High Break',
      description: 'Complete a break of 70 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 70,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_century',
      title: 'Century Break',
      description: 'Complete a break of 100 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 100,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_five_completed',
      title: 'Break Craft',
      description: 'Record five completed breaks.',
      metric: AchievementMetric.completedBreaks,
      threshold: 5,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'break_twenty_five_completed',
      title: 'Break Specialist',
      description: 'Record 25 completed breaks.',
      metric: AchievementMetric.completedBreaks,
      threshold: 25,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'fluke_first',
      title: 'Lucky Charm',
      description: 'Record your first player-reported fluke pot.',
      metric: AchievementMetric.flukes,
      threshold: 1,
      modes: modes,
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'fluke_ten',
      title: 'Fortune Favors',
      description: 'Record 10 player-reported fluke pots.',
      metric: AchievementMetric.flukes,
      threshold: 10,
      modes: modes,
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'safety_first',
      title: 'Tactical Start',
      description: 'Record your first safety shot.',
      metric: AchievementMetric.safeties,
      threshold: 1,
      modes: modes,
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'safety_twenty_five',
      title: 'Safety Specialist',
      description: 'Record 25 safety shots.',
      metric: AchievementMetric.safeties,
      threshold: 25,
      modes: modes,
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'snooker_first',
      title: 'Think Ahead',
      description: 'Record your first snooker laid.',
      metric: AchievementMetric.snookersLaid,
      threshold: 1,
      modes: {AchievementMode.standardSnooker},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'snooker_ten',
      title: 'Tactical Player',
      description: 'Record 10 snookers laid.',
      metric: AchievementMetric.snookersLaid,
      threshold: 10,
      modes: {AchievementMode.standardSnooker},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'escape_first',
      title: 'Escape Artist',
      description: 'Record your first successful snooker escape.',
      metric: AchievementMetric.successfulEscapes,
      threshold: 1,
      modes: {AchievementMode.standardSnooker},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'escape_ten',
      title: 'Escape Specialist',
      description: 'Record 10 successful snooker escapes.',
      metric: AchievementMetric.successfulEscapes,
      threshold: 10,
      modes: {AchievementMode.standardSnooker},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'doubles_first',
      title: 'Doubles Debut',
      description: 'Complete your first Doubles match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: {
        AchievementMode.doublesVisit,
        AchievementMode.doublesAlternateShot,
      },
    ),
    AchievementDefinition(
      id: 'doubles_five',
      title: 'Partnership',
      description: 'Complete five Doubles matches.',
      metric: AchievementMetric.completedMatches,
      threshold: 5,
      modes: {
        AchievementMode.doublesVisit,
        AchievementMode.doublesAlternateShot,
      },
    ),
    AchievementDefinition(
      id: 'all_rounder_two',
      title: 'All-Rounder',
      description: 'Complete matches in two supported formats.',
      metric: AchievementMetric.distinctModes,
      threshold: 2,
      modes: modes,
    ),
    AchievementDefinition(
      id: 'century_first',
      title: 'Century Debut',
      description: 'Complete your first Century match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: {AchievementMode.century},
    ),
    AchievementDefinition(
      id: 'century_victory',
      title: 'Century Winner',
      description: 'Finish a Century match as a recorded winner.',
      metric: AchievementMetric.matchWins,
      threshold: 1,
      modes: {AchievementMode.century},
    ),
    AchievementDefinition(
      id: 'team_century_first',
      title: 'Team Century Debut',
      description: 'Complete your first Team Century match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: {AchievementMode.teamCentury},
    ),
    AchievementDefinition(
      id: 'team_century_victory',
      title: 'Team Century Winner',
      description: 'Be on the recorded winning team in Team Century.',
      metric: AchievementMetric.matchWins,
      threshold: 1,
      modes: {AchievementMode.teamCentury},
    ),
    AchievementDefinition(
      id: 'shootout_first',
      title: 'Shootout Debut',
      description: 'Complete your first Shootout match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: {AchievementMode.shootout},
    ),
    AchievementDefinition(
      id: 'shootout_victory',
      title: 'Shootout Winner',
      description: 'Win a recorded Shootout match.',
      metric: AchievementMetric.matchWins,
      threshold: 1,
      modes: {AchievementMode.shootout},
    ),
    AchievementDefinition(
      id: 'shootout_break_first',
      title: 'Shootout Break Builder',
      description: 'Record your first completed Shootout break.',
      metric: AchievementMetric.completedBreaks,
      threshold: 1,
      modes: {AchievementMode.shootout},
    ),
    AchievementDefinition(
      id: 'shootout_break_fifty',
      title: 'Shootout Half Century',
      description: 'Complete a Shootout break of 50 or more.',
      metric: AchievementMetric.highestBreak,
      threshold: 50,
      modes: {AchievementMode.shootout},
    ),
    AchievementDefinition(
      id: 'shootout_fluke_first',
      title: 'Shootout Lucky Charm',
      description: 'Record a player-reported fluke in Shootout.',
      metric: AchievementMetric.flukes,
      threshold: 1,
      modes: {AchievementMode.shootout},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'shootout_safety_first',
      title: 'Shootout Tactician',
      description: 'Record a safety shot in Shootout.',
      metric: AchievementMetric.safeties,
      threshold: 1,
      modes: {AchievementMode.shootout},
      detailedScoringOnly: true,
    ),
    AchievementDefinition(
      id: 'points_first',
      title: 'Points Debut',
      description: 'Complete your first Points Mode match.',
      metric: AchievementMetric.completedMatches,
      threshold: 1,
      modes: {AchievementMode.points},
    ),
  ];

  static List<AchievementDefinition> _modeProgression() {
    const thresholds = [1, 5, 20, 50, 100, 250, 500];
    const modeNames = {
      AchievementMode.standardSnooker: 'Standard Snooker',
      AchievementMode.doublesVisit: 'Doubles Alternate Visit',
      AchievementMode.doublesAlternateShot: 'Doubles Alternate Shot',
      AchievementMode.century: 'Century',
      AchievementMode.teamCentury: 'Team Century',
      AchievementMode.shootout: 'Shootout',
      AchievementMode.points: 'Points Mode',
    };
    return [
      for (final mode in AchievementMode.values)
        for (var index = 0; index < AchievementTier.values.length; index++)
          AchievementDefinition(
            id: 'mode_${mode.name}_${AchievementTier.values[index].name}',
            title:
                '${modeNames[mode]} · ${_tierTitle(AchievementTier.values[index])}',
            description:
                'Complete ${thresholds[index]} recorded ${modeNames[mode]} match${thresholds[index] == 1 ? '' : 'es'}.',
            metric: AchievementMetric.completedMatches,
            threshold: thresholds[index],
            modes: {mode},
            tierOverride: AchievementTier.values[index],
          ),
    ];
  }

  static List<AchievementDefinition> _competitiveProgression() => [
    for (final (threshold, tier) in const [
      (3, AchievementTier.silver),
      (5, AchievementTier.gold),
      (10, AchievementTier.diamond),
      (20, AchievementTier.predator),
    ])
      AchievementDefinition(
        id: 'streak_$threshold',
        title: '${_tierTitle(tier)} winning streak',
        description: 'Win $threshold recorded matches in a row.',
        metric: AchievementMetric.winningStreak,
        threshold: threshold,
        modes: {
          AchievementMode.standardSnooker,
          AchievementMode.doublesVisit,
          AchievementMode.doublesAlternateShot,
          AchievementMode.century,
          AchievementMode.teamCentury,
          AchievementMode.shootout,
        },
        tierOverride: tier,
      ),
    for (final (threshold, tier) in const [
      (1, AchievementTier.bronze),
      (10, AchievementTier.gold),
      (20, AchievementTier.platinum),
    ])
      AchievementDefinition(
        id: 'verified_matches_$threshold',
        title: '${_tierTitle(tier)} confirmed matches',
        description: 'Complete $threshold verified multiplayer matches.',
        metric: AchievementMetric.verifiedMatches,
        threshold: threshold,
        modes: AchievementMode.values.toSet(),
        tierOverride: tier,
      ),
    for (final (threshold, tier) in const [
      (5, AchievementTier.bronze),
      (10, AchievementTier.platinum),
      (25, AchievementTier.master),
    ])
      AchievementDefinition(
        id: 'fifty_breaks_$threshold',
        title: '${_tierTitle(tier)} 50+ break consistency',
        description: 'Record $threshold completed breaks of 50 or more.',
        metric: AchievementMetric.fiftyPointBreaks,
        threshold: threshold,
        modes: {
          AchievementMode.standardSnooker,
          AchievementMode.doublesVisit,
          AchievementMode.doublesAlternateShot,
          AchievementMode.shootout,
        },
        tierOverride: tier,
      ),
    for (final (threshold, tier) in const [
      (1, AchievementTier.platinum),
      (5, AchievementTier.predator),
    ])
      AchievementDefinition(
        id: 'verified_comebacks_$threshold',
        title:
            '${_tierTitle(tier)} verified comeback${threshold == 1 ? '' : 's'}',
        description:
            'Win after falling behind in the recorded frame sequence in $threshold verified match${threshold == 1 ? '' : 'es'}.',
        metric: AchievementMetric.verifiedComebacks,
        threshold: threshold,
        modes: {
          AchievementMode.standardSnooker,
          AchievementMode.doublesVisit,
          AchievementMode.doublesAlternateShot,
        },
        tierOverride: tier,
      ),
  ];

  static String _tierTitle(AchievementTier tier) => switch (tier) {
    AchievementTier.bronze => 'Bronze',
    AchievementTier.silver => 'Silver',
    AchievementTier.gold => 'Gold',
    AchievementTier.platinum => 'Platinum',
    AchievementTier.diamond => 'Diamond',
    AchievementTier.master => 'Master',
    AchievementTier.predator => 'Predator',
  };
}

abstract final class AchievementEngine {
  static AchievementEvaluation evaluate(
    Iterable<AchievementMatchEvidence> input,
  ) {
    // Duplicate match IDs must not inflate progress. Prefer a completed copy
    // when the same local match is represented by a stale working snapshot.
    final byId = <String, AchievementMatchEvidence>{};
    for (final match in input) {
      final previous = byId[match.matchId];
      if (previous == null || (!previous.completed && match.completed)) {
        byId[match.matchId] = match;
      }
    }
    final matches = byId.values.where((m) => m.completed).toList();
    final items = <AchievementProgress>[];
    for (final definition in AchievementCatalog.definitions) {
      final relevant = matches
          .where((match) => definition.modes.contains(match.mode))
          .toList();
      final value = _value(definition, relevant);
      final supporting = _supportingMatches(definition, relevant);
      final unlockedAt = value >= definition.threshold
          ? _unlockedAt(definition, relevant)
          : null;
      final confidence =
          supporting.any(
            (match) => match.confidence == AchievementConfidence.selfRecorded,
          )
          ? AchievementConfidence.selfRecorded
          : AchievementConfidence.multiplayerConfirmed;
      items.add(
        AchievementProgress(
          definition: definition,
          value: value,
          evidenceMatchIds: supporting.map((m) => m.matchId).toList()..sort(),
          confidence: supporting.isEmpty
              ? AchievementConfidence.selfRecorded
              : confidence,
          unlockedAt: unlockedAt,
        ),
      );
    }
    return AchievementEvaluation(items);
  }

  static int _value(
    AchievementDefinition definition,
    List<AchievementMatchEvidence> matches,
  ) => switch (definition.metric) {
    AchievementMetric.completedMatches => matches.length,
    AchievementMetric.matchWins => matches.where((m) => m.won).length,
    AchievementMetric.framesWon => matches.fold(
      0,
      (sum, m) => sum + m.framesWon,
    ),
    AchievementMetric.completedBreaks => matches.fold(
      0,
      (sum, match) => sum + match.breaks.length,
    ),
    AchievementMetric.highestBreak => matches.fold<int>(
      0,
      (highest, match) => match.breaks.fold<int>(
        highest,
        (current, record) => record.points > current ? record.points : current,
      ),
    ),
    AchievementMetric.flukes => _events(
      matches,
      AchievementEventKind.pot,
    ).where((event) => event.detailedScoring && event.isFluke).length,
    AchievementMetric.safeties => _events(
      matches,
      AchievementEventKind.safety,
    ).where((event) => event.detailedScoring).length,
    AchievementMetric.snookersLaid => _events(
      matches,
      AchievementEventKind.snookerLaid,
    ).where((event) => event.detailedScoring).length,
    AchievementMetric.successfulEscapes =>
      _events(matches, AchievementEventKind.escapeAttempt)
          .where(
            (event) => event.detailedScoring && event.escapeSuccessful == true,
          )
          .length,
    AchievementMetric.distinctModes =>
      matches.map((m) => m.mode).toSet().length,
    AchievementMetric.winningStreak => _longestWinningStreak(matches),
    AchievementMetric.verifiedMatches =>
      matches
          .where(
            (m) => m.confidence == AchievementConfidence.multiplayerConfirmed,
          )
          .length,
    AchievementMetric.fiftyPointBreaks => matches.fold(
      0,
      (sum, match) =>
          sum + match.breaks.where((record) => record.points >= 50).length,
    ),
    AchievementMetric.verifiedComebacks =>
      matches
          .where(
            (match) =>
                match.confidence ==
                    AchievementConfidence.multiplayerConfirmed &&
                match.comeback,
          )
          .length,
  };

  static List<AchievementEventEvidence> _events(
    List<AchievementMatchEvidence> matches,
    AchievementEventKind kind,
  ) => [
    for (final match in matches)
      for (final event in match.events)
        if (event.kind == kind) event,
  ];

  static int _longestWinningStreak(List<AchievementMatchEvidence> matches) {
    final ordered = matches.where((match) => match.completedAt != null).toList()
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    var current = 0;
    var longest = 0;
    for (final match in ordered) {
      if (match.won) {
        current++;
        if (current > longest) longest = current;
      } else {
        current = 0;
      }
    }
    return longest;
  }

  static List<AchievementMatchEvidence> _supportingMatches(
    AchievementDefinition definition,
    List<AchievementMatchEvidence> matches,
  ) {
    if (definition.metric == AchievementMetric.distinctModes) return matches;
    if (definition.metric == AchievementMetric.verifiedMatches) {
      return matches
          .where(
            (m) => m.confidence == AchievementConfidence.multiplayerConfirmed,
          )
          .toList();
    }
    if (definition.metric == AchievementMetric.fiftyPointBreaks) {
      return matches
          .where((m) => m.breaks.any((record) => record.points >= 50))
          .toList();
    }
    if (definition.metric == AchievementMetric.winningStreak ||
        definition.metric == AchievementMetric.verifiedComebacks) {
      return matches;
    }
    if (definition.metric == AchievementMetric.completedMatches ||
        definition.metric == AchievementMetric.matchWins ||
        definition.metric == AchievementMetric.framesWon) {
      return matches;
    }
    if (definition.metric == AchievementMetric.highestBreak ||
        definition.metric == AchievementMetric.completedBreaks) {
      return matches.where((m) => m.breaks.isNotEmpty).toList();
    }
    return matches
        .where(
          (m) => m.events.any(
            (e) => switch (definition.metric) {
              AchievementMetric.flukes =>
                e.kind == AchievementEventKind.pot &&
                    e.isFluke &&
                    e.detailedScoring,
              AchievementMetric.safeties =>
                e.kind == AchievementEventKind.safety && e.detailedScoring,
              AchievementMetric.snookersLaid =>
                e.kind == AchievementEventKind.snookerLaid && e.detailedScoring,
              AchievementMetric.successfulEscapes =>
                e.kind == AchievementEventKind.escapeAttempt &&
                    e.escapeSuccessful == true &&
                    e.detailedScoring,
              _ => false,
            },
          ),
        )
        .toList();
  }

  static DateTime? _unlockedAt(
    AchievementDefinition definition,
    List<AchievementMatchEvidence> matches,
  ) {
    final threshold = definition.threshold;
    final ordered = matches.where((match) => match.completedAt != null).toList()
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
    switch (definition.metric) {
      case AchievementMetric.completedMatches:
        return ordered.length >= threshold
            ? ordered[threshold - 1].completedAt
            : null;
      case AchievementMetric.matchWins:
        final wins = ordered.where((match) => match.won).toList();
        return wins.length >= threshold
            ? wins[threshold - 1].completedAt
            : null;
      case AchievementMetric.framesWon:
        var total = 0;
        for (final match in ordered) {
          total += match.framesWon;
          if (total >= threshold) return match.completedAt;
        }
        return null;
      case AchievementMetric.completedBreaks:
        var total = 0;
        for (final match in ordered) {
          total += match.breaks.length;
          if (total >= threshold) return match.completedAt;
        }
        return null;
      case AchievementMetric.highestBreak:
        for (final match in ordered) {
          if (match.breaks.any((record) => record.points >= threshold)) {
            return match.completedAt;
          }
        }
        return null;
      case AchievementMetric.flukes:
      case AchievementMetric.safeties:
      case AchievementMetric.snookersLaid:
      case AchievementMetric.successfulEscapes:
        final events = [
          for (final match in matches)
            for (final event in match.events)
              if (_eventSupports(definition.metric, event) &&
                  event.occurredAt != null)
                event.occurredAt!,
        ]..sort();
        return events.length >= threshold ? events[threshold - 1] : null;
      case AchievementMetric.distinctModes:
        final seen = <AchievementMode>{};
        for (final match in ordered) {
          seen.add(match.mode);
          if (seen.length >= threshold) return match.completedAt;
        }
        return null;
      case AchievementMetric.winningStreak:
        var streak = 0;
        for (final match in ordered) {
          streak = match.won ? streak + 1 : 0;
          if (streak >= threshold) return match.completedAt;
        }
        return null;
      case AchievementMetric.verifiedMatches:
        final verified = ordered
            .where(
              (match) =>
                  match.confidence ==
                  AchievementConfidence.multiplayerConfirmed,
            )
            .toList();
        return verified.length >= threshold
            ? verified[threshold - 1].completedAt
            : null;
      case AchievementMetric.fiftyPointBreaks:
        var total = 0;
        for (final match in ordered) {
          total += match.breaks.where((record) => record.points >= 50).length;
          if (total >= threshold) return match.completedAt;
        }
        return null;
      case AchievementMetric.verifiedComebacks:
        var total = 0;
        for (final match in ordered) {
          if (match.confidence == AchievementConfidence.multiplayerConfirmed &&
              match.comeback) {
            total++;
            if (total >= threshold) return match.completedAt;
          }
        }
        return null;
    }
  }

  static bool _eventSupports(
    AchievementMetric metric,
    AchievementEventEvidence e,
  ) => switch (metric) {
    AchievementMetric.flukes =>
      e.kind == AchievementEventKind.pot && e.isFluke && e.detailedScoring,
    AchievementMetric.safeties =>
      e.kind == AchievementEventKind.safety && e.detailedScoring,
    AchievementMetric.snookersLaid =>
      e.kind == AchievementEventKind.snookerLaid && e.detailedScoring,
    AchievementMetric.successfulEscapes =>
      e.kind == AchievementEventKind.escapeAttempt &&
          e.escapeSuccessful == true &&
          e.detailedScoring,
    _ => false,
  };
}
