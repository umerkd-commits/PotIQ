export const RANKING_MODES = [
  "snooker_standard",
  "snooker_doubles_v1",
  "snooker_doubles_v2",
  "century",
  "team_century",
  "shootout",
] as const;

export const RANKING_CATEGORIES = [
  "standard_snooker",
  "doubles_v1",
  "doubles_v2",
  "century",
  "team_century",
  "shootout",
] as const;

// Owner-approved launch defaults (2026-12-08). Public eligibility is separate
// from the point at which a rating switches to the established K-factor.
export const ESTABLISHED_MATCH_THRESHOLD = 10;
export const PUBLIC_RANKING_MATCH_THRESHOLD = 5;

export type RankingMode = typeof RANKING_MODES[number];
export type RankingCategory = typeof RANKING_CATEGORIES[number];

export type RankedEntrant = {
  playerIds: string[];
  placement: number;
};

export type VerifiedRankingResult = {
  matchId: string;
  mode: RankingMode;
  category: RankingCategory;
  endedAt: string;
  entrants: RankedEntrant[];
};

export type RatingPolicy = {
  initialRating: number;
  provisionalKFactor: number;
  establishedKFactor: number;
  establishedMatchThreshold: number;
  publicRankingMatchThreshold: number;
};

export type RatingChange = {
  matchId: string;
  playedAt: string;
  category: RankingCategory;
  playerId: string;
  before: number;
  change: number;
  after: number;
  matchesPlayed: number;
  established: boolean;
};

export type RatingSnapshot = {
  ratings: Record<
    RankingCategory,
    Record<string, {
      rating: number;
      matchesPlayed: number;
      established: boolean;
    }>
  >;
  history: RatingChange[];
  overallEligibleMatches: number;
};

function record(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function text(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}

function categoryForMode(mode: RankingMode): RankingCategory {
  switch (mode) {
    case "snooker_standard":
      return "standard_snooker";
    case "snooker_doubles_v1":
      return "doubles_v1";
    case "snooker_doubles_v2":
      return "doubles_v2";
    case "century":
      return "century";
    case "team_century":
      return "team_century";
    case "shootout":
      return "shootout";
  }
}

/**
 * Derive placements only from a state already rebuilt and audit-checked by
 * the live-match canonical replay. Player IDs must exactly match the
 * approved, non-viewer participant roster.
 */
export function deriveVerifiedRankingResult(input: {
  matchId: string;
  mode: string;
  endedAt: string;
  canonicalState: Record<string, unknown>;
  participantIds: string[];
}): VerifiedRankingResult | null {
  const { matchId, endedAt, canonicalState: state } = input;
  if (!text(matchId) || !Number.isFinite(Date.parse(endedAt))) return null;
  if (
    !RANKING_MODES.includes(input.mode as RankingMode) ||
    input.mode === "points"
  ) return null;

  let modePlayers: string[] = [];
  let entrants: RankedEntrant[] | null = null;

  if (
    input.mode === "snooker_standard" ||
    input.mode === "snooker_doubles_v1" ||
    input.mode === "snooker_doubles_v2"
  ) {
    if (
      state.status !== "completed" || state.matchOver !== true ||
      !Number.isInteger(state.matchWinner)
    ) return null;
    const ids = state.playerIds;
    if (!Array.isArray(ids) || ids.some((id) => !text(id))) return null;
    modePlayers = ids as string[];
    const winner = state.matchWinner as number;
    if (input.mode === "snooker_standard") {
      if (modePlayers.length !== 2 || (winner !== 0 && winner !== 1)) {
        return null;
      }
      entrants = [
        { playerIds: [modePlayers[winner]], placement: 1 },
        { playerIds: [modePlayers[1 - winner]], placement: 2 },
      ];
    } else {
      if (modePlayers.length !== 4 || (winner !== 0 && winner !== 1)) {
        return null;
      }
      const teams = [
        [modePlayers[0], modePlayers[2]],
        [modePlayers[1], modePlayers[3]],
      ];
      entrants = [
        { playerIds: teams[winner], placement: 1 },
        { playerIds: teams[1 - winner], placement: 2 },
      ];
    }
  } else if (input.mode === "century") {
    if (
      state.status !== "completed" || state.matchEnded !== true ||
      !text(state.loserId) || !Array.isArray(state.players) ||
      !Array.isArray(state.events)
    ) return null;
    const players = state.players.filter(record);
    modePlayers = players.map((player) => player.id).filter(text);
    const loserId = state.loserId;
    const completedOrder: string[] = [];
    for (const event of state.events) {
      if (!record(event) || !record(event.details)) continue;
      if (
        event.details.targetReached === true && text(event.actorId) &&
        !completedOrder.includes(event.actorId)
      ) completedOrder.push(event.actorId);
    }
    const expectedWinners = players.filter((player) =>
      player.completed === true
    ).length;
    if (
      players.length < 2 || !modePlayers.includes(loserId) ||
      completedOrder.length !== expectedWinners ||
      expectedWinners !== players.length - 1 ||
      completedOrder.includes(loserId)
    ) return null;
    entrants = [
      ...completedOrder.map((playerId, index) => ({
        playerIds: [playerId],
        placement: index + 1,
      })),
      { playerIds: [loserId], placement: players.length },
    ];
  } else if (input.mode === "team_century") {
    if (
      state.status !== "completed" || !Array.isArray(state.players) ||
      (state.winner !== "a" && state.winner !== "b")
    ) return null;
    const players = state.players.filter(record);
    const sideA = players.filter((player) => player.team === "a").map((p) =>
      p.id
    );
    const sideB = players.filter((player) => player.team === "b").map((p) =>
      p.id
    );
    if (
      sideA.length < 1 || sideA.length !== sideB.length ||
      [...sideA, ...sideB].some((id) => !text(id))
    ) return null;
    modePlayers = [...sideA, ...sideB] as string[];
    entrants = state.winner === "a"
      ? [
        { playerIds: sideA as string[], placement: 1 },
        { playerIds: sideB as string[], placement: 2 },
      ]
      : [
        { playerIds: sideB as string[], placement: 1 },
        { playerIds: sideA as string[], placement: 2 },
      ];
  } else if (input.mode === "shootout") {
    if (
      state.status !== "completed" || !record(state.snooker) ||
      !Array.isArray(state.snooker.playerIds) ||
      (state.winnerSlot !== 0 && state.winnerSlot !== 1 &&
        state.winnerSlot !== null)
    ) return null;
    modePlayers = state.snooker.playerIds.filter(text);
    if (modePlayers.length !== 2) return null;
    entrants = state.winnerSlot === null
      ? [
        { playerIds: [modePlayers[0]], placement: 1 },
        { playerIds: [modePlayers[1]], placement: 1 },
      ]
      : [
        { playerIds: [modePlayers[state.winnerSlot]], placement: 1 },
        { playerIds: [modePlayers[1 - state.winnerSlot]], placement: 2 },
      ];
  }

  if (
    !entrants || modePlayers.length < 2 ||
    new Set(modePlayers).size !== modePlayers.length
  ) return null;
  const registered = [...new Set(input.participantIds.filter(text))].sort();
  if (
    registered.length !== modePlayers.length ||
    [...modePlayers].sort().some((id, index) => id !== registered[index])
  ) {
    return null;
  }
  return {
    matchId,
    mode: input.mode as RankingMode,
    category: categoryForMode(input.mode as RankingMode),
    endedAt: new Date(endedAt).toISOString(),
    entrants,
  };
}

export function validateRatingPolicy(policy: RatingPolicy): string | null {
  if (!Number.isFinite(policy.initialRating) || policy.initialRating < 0) {
    return "Initial rating is invalid.";
  }
  if (
    !Number.isFinite(policy.provisionalKFactor) ||
    policy.provisionalKFactor <= 0
  ) {
    return "Provisional K-factor is invalid.";
  }
  if (
    !Number.isFinite(policy.establishedKFactor) ||
    policy.establishedKFactor <= 0
  ) {
    return "Established K-factor is invalid.";
  }
  if (
    !Number.isInteger(policy.establishedMatchThreshold) ||
    policy.establishedMatchThreshold < 1
  ) {
    return "The established-rating threshold must be a positive whole number.";
  }
  if (
    !Number.isInteger(policy.publicRankingMatchThreshold) ||
    policy.publicRankingMatchThreshold < 1 ||
    policy.publicRankingMatchThreshold > policy.establishedMatchThreshold
  ) {
    return "The public-ranking threshold must be positive and no greater than the established-rating threshold.";
  }
  return null;
}

export function meetsPublicRankingThreshold(
  matchesPlayed: number,
  threshold: number,
): boolean {
  return Number.isInteger(matchesPlayed) && Number.isInteger(threshold) &&
    threshold > 0 && matchesPlayed >= threshold;
}

export function calculateVerifiedRatings(
  source: Iterable<VerifiedRankingResult>,
  policy: RatingPolicy,
): RatingSnapshot {
  const invalidPolicy = validateRatingPolicy(policy);
  if (invalidPolicy) throw new Error(invalidPolicy);
  const all = [...source];
  const idCounts = new Map<string, number>();
  for (const result of all) {
    idCounts.set(result.matchId, (idCounts.get(result.matchId) ?? 0) + 1);
  }
  const results = all.filter((result) => idCounts.get(result.matchId) === 1)
    .sort((a, b) =>
      Date.parse(a.endedAt) - Date.parse(b.endedAt) ||
      a.matchId.localeCompare(b.matchId)
    );
  const ratings = Object.fromEntries(
    RANKING_CATEGORIES.map((category) => [category, {}]),
  ) as RatingSnapshot["ratings"];
  const history: RatingChange[] = [];

  for (const result of results) {
    const current = ratings[result.category];
    const entrantRatings = result.entrants.map((entrant) =>
      entrant.playerIds.reduce(
        (sum, id) => sum + (current[id]?.rating ?? policy.initialRating),
        0,
      ) /
      entrant.playerIds.length
    );
    const entrantKFactors = result.entrants.map((entrant) =>
      entrant.playerIds.reduce((sum, playerId) => {
        const matches = current[playerId]?.matchesPlayed ?? 0;
        return sum +
          (matches < policy.establishedMatchThreshold
            ? policy.provisionalKFactor
            : policy.establishedKFactor);
      }, 0) / entrant.playerIds.length
    );
    const deltas = Array(result.entrants.length).fill(0) as number[];
    const divisor = result.entrants.length - 1;
    for (let i = 0; i < result.entrants.length; i++) {
      for (let j = i + 1; j < result.entrants.length; j++) {
        const expected = 1 /
          (1 + 10 ** ((entrantRatings[j] - entrantRatings[i]) / 400));
        const actual =
          result.entrants[i].placement === result.entrants[j].placement
            ? 0.5
            : result.entrants[i].placement < result.entrants[j].placement
            ? 1
            : 0;
        // Averaging K across the pair preserves the zero-sum update for a
        // provisional entrant playing against an established entrant.
        const pairKFactor = (entrantKFactors[i] + entrantKFactors[j]) / 2;
        const delta = pairKFactor * (actual - expected) / divisor;
        deltas[i] += delta;
        deltas[j] -= delta;
      }
    }
    for (let i = 0; i < result.entrants.length; i++) {
      for (const playerId of result.entrants[i].playerIds) {
        const before = current[playerId]?.rating ?? policy.initialRating;
        const matchesPlayed = (current[playerId]?.matchesPlayed ?? 0) + 1;
        const after = before + deltas[i];
        const established = matchesPlayed >= policy.establishedMatchThreshold;
        current[playerId] = { rating: after, matchesPlayed, established };
        history.push({
          matchId: result.matchId,
          playedAt: result.endedAt,
          category: result.category,
          playerId,
          before,
          change: deltas[i],
          after,
          matchesPlayed,
          established,
        });
      }
    }
  }
  return {
    ratings,
    history,
    overallEligibleMatches: results.length,
  };
}
