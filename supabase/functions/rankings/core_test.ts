import {
  calculateVerifiedRatings,
  deriveVerifiedRankingResult,
  ESTABLISHED_MATCH_THRESHOLD,
  meetsPublicRankingThreshold,
  validateRatingPolicy,
  type VerifiedRankingResult,
} from "./core.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

function result(
  matchId: string,
  mode: VerifiedRankingResult["mode"],
  category: VerifiedRankingResult["category"],
  endedAt: string,
  entrants: VerifiedRankingResult["entrants"],
): VerifiedRankingResult {
  return { matchId, mode, category, endedAt, entrants };
}

Deno.test("Standard and Doubles placements derive from final canonical winners", () => {
  const standard = deriveVerifiedRankingResult({
    matchId: "standard-1",
    mode: "snooker_standard",
    endedAt: "2026-12-01T10:00:00Z",
    canonicalState: {
      status: "completed",
      matchOver: true,
      matchWinner: 1,
      playerIds: ["a", "b"],
    },
    participantIds: ["a", "b"],
  });
  assert(
    standard?.category === "standard_snooker",
    "Standard category was wrong",
  );
  assert(
    standard.entrants[0].playerIds[0] === "b",
    "Standard winner was wrong",
  );

  for (const mode of ["snooker_doubles_v1", "snooker_doubles_v2"] as const) {
    const doubles = deriveVerifiedRankingResult({
      matchId: `doubles-${mode}`,
      mode,
      endedAt: "2026-12-01T10:00:00Z",
      canonicalState: {
        status: "completed",
        matchOver: true,
        matchWinner: 0,
        playerIds: ["a1", "b1", "a2", "b2"],
      },
      participantIds: ["a1", "b1", "a2", "b2"],
    });
    assert(
      doubles?.category ===
        (mode === "snooker_doubles_v1" ? "doubles_v1" : "doubles_v2"),
      "Doubles V1 and V2 must retain separate ranking categories",
    );
    assert(
      doubles.entrants[0].playerIds.join(",") === "a1,a2",
      "Doubles team slots were wrong",
    );
  }
});

Deno.test("Century placement follows canonical target events and excludes manual ends", () => {
  const state = {
    status: "completed",
    matchEnded: true,
    loserId: "c",
    players: [
      { id: "a", completed: true },
      { id: "b", completed: true },
      { id: "c", completed: false },
    ],
    events: [
      { actorId: "b", details: { targetReached: true } },
      { actorId: "a", details: { targetReached: true } },
    ],
  };
  const derived = deriveVerifiedRankingResult({
    matchId: "century-1",
    mode: "century",
    endedAt: "2026-12-01T10:00:00Z",
    canonicalState: state,
    participantIds: ["a", "b", "c"],
  });
  assert(
    derived?.entrants[0].playerIds[0] === "b",
    "Century target order was ignored",
  );
  assert(
    derived.entrants[2].playerIds[0] === "c",
    "Century loser was not last",
  );
  assert(
    deriveVerifiedRankingResult({
      matchId: "century-manual",
      mode: "century",
      endedAt: "2026-12-01T10:00:00Z",
      canonicalState: { ...state, loserId: null, events: [] },
      participantIds: ["a", "b", "c"],
    }) === null,
    "Manual end without an authoritative loser must not rank",
  );
});

Deno.test("Team Century and Shootout preserve ties and registered roster boundaries", () => {
  const team = deriveVerifiedRankingResult({
    matchId: "team-1",
    mode: "team_century",
    endedAt: "2026-12-01T10:00:00Z",
    canonicalState: {
      status: "completed",
      winner: "b",
      players: [
        { id: "a1", team: "a" },
        { id: "a2", team: "a" },
        { id: "b1", team: "b" },
        { id: "b2", team: "b" },
      ],
    },
    participantIds: ["a1", "a2", "b1", "b2"],
  });
  assert(
    team?.entrants[0].playerIds.join(",") === "b1,b2",
    "Team Century winner was wrong",
  );

  const shootoutDraw = deriveVerifiedRankingResult({
    matchId: "shootout-draw",
    mode: "shootout",
    endedAt: "2026-12-01T10:00:00Z",
    canonicalState: {
      status: "completed",
      winnerSlot: null,
      snooker: { playerIds: ["a", "b"] },
    },
    participantIds: ["a", "b"],
  });
  assert(
    Boolean(shootoutDraw?.entrants.every((entrant) => entrant.placement === 1)),
    "Shootout draw was not preserved",
  );
  assert(
    deriveVerifiedRankingResult({
      matchId: "bad-roster",
      mode: "shootout",
      endedAt: "2026-12-01T10:00:00Z",
      canonicalState: {
        status: "completed",
        winnerSlot: 0,
        snooker: { playerIds: ["a", "b"] },
      },
      participantIds: ["a", "b", "viewer"],
    }) === null,
    "Viewer or unregistered roster mismatch must exclude the result",
  );
});

Deno.test("Points and incomplete states are not Elo results", () => {
  assert(
    deriveVerifiedRankingResult({
      matchId: "points-1",
      mode: "points",
      endedAt: "2026-12-01T10:00:00Z",
      canonicalState: { status: "completed" },
      participantIds: ["a", "b"],
    }) === null,
    "Points must not be merged into Elo categories",
  );
  assert(
    deriveVerifiedRankingResult({
      matchId: "unfinished",
      mode: "snooker_standard",
      endedAt: "2026-12-01T10:00:00Z",
      canonicalState: {
        status: "live",
        matchOver: false,
        playerIds: ["a", "b"],
      },
      participantIds: ["a", "b"],
    }) === null,
    "Unfinished Standard match must not rank",
  );
});

Deno.test("ratings are deterministic, category-isolated, and exclude duplicate results", () => {
  const policy = {
    initialRating: 1200,
    provisionalKFactor: 32,
    establishedKFactor: 24,
    establishedMatchThreshold: ESTABLISHED_MATCH_THRESHOLD,
    publicRankingMatchThreshold: 5,
  };
  const source = [
    result(
      "m1",
      "snooker_standard",
      "standard_snooker",
      "2026-01-01T00:00:00Z",
      [
        { playerIds: ["a"], placement: 1 },
        { playerIds: ["b"], placement: 2 },
      ],
    ),
    result(
      "m1",
      "snooker_standard",
      "standard_snooker",
      "2026-01-01T00:00:00Z",
      [
        { playerIds: ["a"], placement: 1 },
        { playerIds: ["b"], placement: 2 },
      ],
    ),
    result("m2", "century", "century", "2026-01-02T00:00:00Z", [
      { playerIds: ["b"], placement: 1 },
      { playerIds: ["c"], placement: 2 },
    ]),
    result("d1", "snooker_doubles_v1", "doubles_v1", "2026-01-02T12:00:00Z", [
      { playerIds: ["a", "c"], placement: 1 },
      { playerIds: ["b", "d"], placement: 2 },
    ]),
    result("d2", "snooker_doubles_v2", "doubles_v2", "2026-01-02T18:00:00Z", [
      { playerIds: ["a", "c"], placement: 2 },
      { playerIds: ["b", "d"], placement: 1 },
    ]),
    result(
      "m3",
      "snooker_standard",
      "standard_snooker",
      "2026-01-03T00:00:00Z",
      [
        { playerIds: ["a"], placement: 1 },
        { playerIds: ["b"], placement: 2 },
      ],
    ),
  ];
  const first = calculateVerifiedRatings(source, policy);
  const second = calculateVerifiedRatings(source, policy);
  assert(first.history.length === 12, "Duplicate source result was applied");
  assert(
    first.ratings.standard_snooker.a.rating ===
      second.ratings.standard_snooker.a.rating,
    "Rating was nondeterministic",
  );
  assert(
    first.ratings.standard_snooker.b.matchesPlayed === 1,
    "Standard match count was wrong",
  );
  assert(
    first.ratings.century.b.matchesPlayed === 1,
    "Mode categories were combined",
  );
  assert(
    first.ratings.doubles_v1.a.matchesPlayed === 1 &&
      first.ratings.doubles_v2.a.matchesPlayed === 1,
    "Doubles V1 and V2 results were combined",
  );
  assert(
    first.overallEligibleMatches === 4,
    "Overall count did not count distinct eligible results",
  );
});

Deno.test("rating policy accepts approved launch defaults and separates thresholds", () => {
  assert(
    validateRatingPolicy({
      initialRating: 1200,
      provisionalKFactor: 32,
      establishedKFactor: 24,
      establishedMatchThreshold: 10,
      publicRankingMatchThreshold: 5,
    }) === null,
    "valid configuration was rejected",
  );
  assert(
    validateRatingPolicy({
      initialRating: 1200,
      provisionalKFactor: 32,
      establishedKFactor: 24,
      establishedMatchThreshold: 10,
      publicRankingMatchThreshold: 11,
    }) !== null,
    "public threshold above established threshold was accepted",
  );
  assert(
    validateRatingPolicy({
      initialRating: 1200,
      provisionalKFactor: 0,
      establishedKFactor: 24,
      establishedMatchThreshold: 10,
      publicRankingMatchThreshold: 5,
    }) !== null,
    "invalid K-factor was accepted",
  );
});

Deno.test("public ranking requires five eligible results per category", () => {
  assert(!meetsPublicRankingThreshold(4, 5), "four matches became public");
  assert(meetsPublicRankingThreshold(5, 5), "five matches stayed hidden");
  assert(!meetsPublicRankingThreshold(0, 5), "zero matches became public");
});

Deno.test("provisional and established K factors switch on each entrant's 10th category result", () => {
  const source = Array.from({ length: 10 }, (_, index) =>
    result(
      `k-factor-${index}`,
      "snooker_standard",
      "standard_snooker",
      new Date(Date.UTC(2026, 0, index + 1)).toISOString(),
      [
        { playerIds: ["a"], placement: 1 },
        { playerIds: ["b"], placement: 2 },
      ],
    ));
  const snapshot = calculateVerifiedRatings(source, {
    initialRating: 1200,
    provisionalKFactor: 32,
    establishedKFactor: 24,
    establishedMatchThreshold: 10,
    publicRankingMatchThreshold: 5,
  });
  const history = snapshot.history.filter((change) => change.playerId === "a");
  assert(
    history[8].matchesPlayed === 9,
    "ninth result did not remain provisional",
  );
  assert(
    history[9].matchesPlayed === 10 && history[9].established,
    "tenth result did not establish the rating",
  );
  assert(
    history[8].change > history[9].change,
    "Established K-factor was not applied",
  );
  const ratings = Object.values(snapshot.ratings.standard_snooker);
  assert(
    Math.abs(ratings.reduce((sum, rating) => sum + rating.rating, 0) - 2400) <
      0.000001,
    "The provisional transition broke zero-sum pair updates",
  );
});
