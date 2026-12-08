import {
  calculateVerifiedRatings,
  deriveVerifiedRankingResult,
  ESTABLISHED_MATCH_THRESHOLD,
  meetsPublicRankingThreshold,
  PUBLIC_RANKING_MATCH_THRESHOLD,
  RANKING_CATEGORIES,
  type RatingPolicy,
  validateRatingPolicy,
  type VerifiedRankingResult,
} from "./core.ts";
import {
  type MatchRow,
  type Participant,
  replayCanonicalEventsWithHash,
} from "../live_match/index.ts";

const headers = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
};
const rankedModes = [
  "snooker_standard",
  "snooker_doubles_v1",
  "snooker_doubles_v2",
  "century",
  "team_century",
  "shootout",
];

type Json = Record<string, unknown>;
type Candidate = MatchRow & {
  completed_at: string | null;
  created_at: string;
};
export type RankingsConfig = {
  baseUrl: string;
  anonKey: string;
  serviceKey: string;
};

function response(status: number, payload: Json): Response {
  return new Response(JSON.stringify(payload), { status, headers });
}

function isRecord(value: unknown): value is Json {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function parseCategory(
  value: unknown,
): typeof RANKING_CATEGORIES[number] | "overall" | null {
  if (value === "overall") return value;
  return typeof value === "string" &&
      RANKING_CATEGORIES.includes(value as typeof RANKING_CATEGORIES[number])
    ? value as typeof RANKING_CATEGORIES[number]
    : null;
}

async function requestJson(
  url: string,
  key: string,
  bearer: string,
  payload?: unknown,
  range?: { from: number; to: number },
): Promise<{ ok: boolean; value: unknown }> {
  const requestHeaders: Record<string, string> = {
    apikey: key,
    authorization: `Bearer ${bearer}`,
  };
  if (payload !== undefined) {
    requestHeaders["content-type"] = "application/json";
  }
  if (range) {
    requestHeaders["range"] = `${range.from}-${range.to}`;
    requestHeaders["range-unit"] = "items";
  }
  let result: Response;
  try {
    result = await fetch(url, {
      method: payload === undefined ? "GET" : "POST",
      headers: requestHeaders,
      body: payload === undefined ? undefined : JSON.stringify(payload),
    });
  } catch {
    return { ok: false, value: null };
  }
  if (!result.ok) return { ok: false, value: null };
  if (result.status === 204) return { ok: true, value: null };
  try {
    return { ok: true, value: await result.json() };
  } catch {
    return { ok: false, value: null };
  }
}

async function readPaged<T>(
  base: string,
  serviceKey: string,
  table: string,
  query: URLSearchParams,
): Promise<T[] | null> {
  const rows: T[] = [];
  const pageSize = 500;
  for (let from = 0;; from += pageSize) {
    const page = await requestJson(
      `${base}/rest/v1/${table}?${query.toString()}`,
      serviceKey,
      serviceKey,
      undefined,
      { from, to: from + pageSize - 1 },
    );
    if (!page.ok || !Array.isArray(page.value)) return null;
    rows.push(...page.value as T[]);
    if (page.value.length < pageSize) return rows;
  }
}

function chunks<T>(items: T[], size: number): T[][] {
  const result: T[][] = [];
  for (let i = 0; i < items.length; i += size) {
    result.push(items.slice(i, i + size));
  }
  return result;
}

async function verifyMatch(
  base: string,
  serviceKey: string,
  candidate: Candidate,
): Promise<VerifiedRankingResult | null> {
  const participantQuery = new URLSearchParams({
    select: "user_id,role,approval_status,joined_at",
    match_id: `eq.${candidate.id}`,
    approval_status: "eq.approved",
    role: "neq.viewer",
    order: "joined_at.asc",
  });
  const eventQuery = new URLSearchParams({
    select:
      "id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at",
    match_id: `eq.${candidate.id}`,
    order: "sequence_no.asc",
  });
  const [participants, events] = await Promise.all([
    readPaged<Participant>(
      base,
      serviceKey,
      "live_match_participants",
      participantQuery,
    ),
    readPaged<Json>(base, serviceKey, "live_match_events", eventQuery),
  ]);
  if (!participants || !events || !candidate.completed_at) return null;
  try {
    const state = await replayCanonicalEventsWithHash(
      candidate,
      events as Json[],
    );
    return deriveVerifiedRankingResult({
      matchId: candidate.id,
      mode: candidate.game_mode,
      endedAt: candidate.completed_at,
      canonicalState: state,
      participantIds: participants.map((participant) => participant.user_id),
    });
  } catch {
    // Corrupt or noncanonical event histories never affect rankings.
    return null;
  }
}

export async function handleRankingsRequest(
  request: Request,
  suppliedConfig?: RankingsConfig,
): Promise<Response> {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") {
    return response(405, { error: "POST required." });
  }
  const baseUrl = (suppliedConfig?.baseUrl ?? Deno.env.get("SUPABASE_URL"))
    ?.replace(/\/$/, "");
  const anonKey = suppliedConfig?.anonKey ?? Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = suppliedConfig?.serviceKey ??
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = request.headers.get("authorization");
  if (!baseUrl || !anonKey || !serviceKey) {
    return response(503, { error: "Rankings service is not configured." });
  }
  if (!authorization?.startsWith("Bearer ")) {
    return response(401, { error: "Authentication required." });
  }
  const bearer = authorization.slice("Bearer ".length);
  const auth = await requestJson(`${baseUrl}/auth/v1/user`, anonKey, bearer);
  if (!auth.ok || !isRecord(auth.value) || typeof auth.value.id !== "string") {
    return response(401, { error: "Authentication required." });
  }
  const userId = auth.value.id;

  let body: Json;
  try {
    const raw = await request.text();
    if (raw.length > 8192) {
      return response(413, { error: "Request is too large." });
    }
    const parsed = JSON.parse(raw);
    if (!isRecord(parsed)) throw new Error("Object required.");
    body = parsed;
  } catch {
    return response(400, { error: "A valid request object is required." });
  }
  const category = parseCategory(body.category);
  if (!category) {
    return response(400, { error: "A valid ranking category is required." });
  }
  if (body.action !== "leaderboard" && body.action !== "history") {
    return response(400, { error: "Unsupported rankings action." });
  }
  if (
    body.action === "history" && body.player_id !== undefined &&
    body.player_id !== userId
  ) {
    return response(403, {
      error: "Only your own ranking history is available.",
    });
  }

  const premium = await requestJson(
    `${baseUrl}/rest/v1/rpc/assert_rankings_access`,
    anonKey,
    bearer,
    {},
  );
  if (!premium.ok) {
    return response(403, {
      error: "Active verified Premium is required for rankings.",
    });
  }

  const candidatesQuery = new URLSearchParams({
    select:
      "id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no,created_at,completed_at",
    status: "eq.completed",
    game_mode: `in.(${rankedModes.join(",")})`,
    order: "completed_at.asc,id.asc",
  });
  const candidates = await readPaged<Candidate>(
    baseUrl,
    serviceKey,
    "live_matches",
    candidatesQuery,
  );
  if (!candidates) {
    return response(502, { error: "Verified results could not be loaded." });
  }

  const verifiedResults: VerifiedRankingResult[] = [];
  for (const batch of chunks(candidates, 8)) {
    const results = await Promise.all(
      batch.map((candidate) => verifyMatch(baseUrl, serviceKey, candidate)),
    );
    verifiedResults.push(
      ...results.filter((result): result is VerifiedRankingResult =>
        result !== null
      ),
    );
  }

  const matchVisibility = await requestJson(
    `${baseUrl}/rest/v1/rpc/visible_live_ranking_matches`,
    anonKey,
    bearer,
    { p_match_ids: verifiedResults.map((result) => result.matchId) },
  );
  const visibleMatchIds = new Set(
    Array.isArray(matchVisibility.value)
      ? matchVisibility.value.map((value) =>
        typeof value === "string" ? value : null
      ).filter((value): value is string => value !== null)
      : [],
  );
  const results = verifiedResults.filter((result) =>
    visibleMatchIds.has(result.matchId)
  );

  const playerIds = [
    ...new Set(
      results.flatMap((result) =>
        result.entrants.flatMap((entrant) => entrant.playerIds)
      ),
    ),
  ];
  const visibleProfiles = await requestJson(
    `${baseUrl}/rest/v1/rpc/visible_ranking_profiles`,
    anonKey,
    bearer,
    { p_player_ids: playerIds },
  );
  if (!visibleProfiles.ok || !Array.isArray(visibleProfiles.value)) {
    return response(502, { error: "Ranking visibility could not be checked." });
  }
  const profiles = new Map<string, string>();
  for (const row of visibleProfiles.value) {
    if (
      isRecord(row) && typeof row.user_id === "string" &&
      typeof row.display_name === "string"
    ) {
      profiles.set(row.user_id, row.display_name);
    }
  }

  const counts = Object.fromEntries(
    RANKING_CATEGORIES.map((key) => [key, 0]),
  ) as Record<string, number>;
  const userCounts = Object.fromEntries(
    RANKING_CATEGORIES.map((key) => [key, 0]),
  ) as Record<string, number>;
  for (const result of results) counts[result.category]++;
  userCounts.overall = 0;
  for (const result of results) {
    if (result.entrants.some((entrant) => entrant.playerIds.includes(userId))) {
      userCounts[result.category]++;
      userCounts.overall++;
    }
  }
  const policyResult = await requestJson(
    `${baseUrl}/rest/v1/potiq_elo_policy?select=initial_rating,provisional_k_factor,k_factor,established_match_threshold,minimum_public_matches,ratings_enabled&active=eq.true&limit=1`,
    serviceKey,
    serviceKey,
  );
  const policyRow = Array.isArray(policyResult.value)
    ? policyResult.value[0]
    : null;
  const policy: RatingPolicy | null = isRecord(policyRow)
    ? {
      initialRating: Number(policyRow.initial_rating),
      provisionalKFactor: Number(policyRow.provisional_k_factor),
      establishedKFactor: Number(policyRow.k_factor),
      establishedMatchThreshold: Number(policyRow.established_match_threshold),
      publicRankingMatchThreshold: Number(policyRow.minimum_public_matches),
    }
    : null;
  const policyValid = policy !== null &&
    validateRatingPolicy(policy) === null;
  const ratingsEnabled = policyValid && isRecord(policyRow) &&
    policyRow.ratings_enabled === true;
  if (!policyValid || !policy || !ratingsEnabled) {
    return response(200, {
      configured: false,
      verification_pending: policyValid && !ratingsEnabled,
      category,
      threshold: policy?.publicRankingMatchThreshold ??
        PUBLIC_RANKING_MATCH_THRESHOLD,
      established_threshold: policy?.establishedMatchThreshold ??
        ESTABLISHED_MATCH_THRESHOLD,
      eligible_matches: category === "overall"
        ? userCounts.overall
        : userCounts[category],
      overall_eligible_matches: userCounts.overall,
      category_counts: counts,
      leaderboard: [],
      history: [],
      required_policy: policyValid ? [] : [
        "initial_rating",
        "provisional_k_factor",
        "k_factor",
        "established_match_threshold",
        "minimum_public_matches",
      ],
      note: policyValid && !ratingsEnabled
        ? "Ratings remain unpublished until the deployed endpoint and security path are verified."
        : undefined,
    });
  }

  const snapshot = calculateVerifiedRatings(results, policy);
  if (category === "overall") {
    return response(200, {
      configured: true,
      category,
      threshold: policy.publicRankingMatchThreshold,
      established_threshold: policy.establishedMatchThreshold,
      eligible_matches: userCounts.overall,
      category_counts: counts,
      leaderboard: [],
      history: body.action === "history"
        ? snapshot.history.filter((change) => change.playerId === userId)
        : [],
      note: "Overall is an eligibility count; no cross-mode rating is defined.",
    });
  }

  const categoryRatings = snapshot.ratings[category];
  const leaderboard = Object.entries(categoryRatings)
    .filter(([playerId, rating]) =>
      profiles.has(playerId) &&
      meetsPublicRankingThreshold(
        rating.matchesPlayed,
        policy.publicRankingMatchThreshold,
      )
    )
    .map(([playerId, rating]) => ({
      display_name: profiles.get(playerId),
      rating: rating.rating,
      matches_played: rating.matchesPlayed,
      established: rating.established,
      _privateSortKey: playerId,
    }))
    .sort((a, b) =>
      b.rating - a.rating || a._privateSortKey.localeCompare(b._privateSortKey)
    )
    .map(({ _privateSortKey: _discarded, ...row }, index) => ({
      rank: index + 1,
      ...row,
    }));
  return response(200, {
    configured: true,
    category,
    threshold: policy.publicRankingMatchThreshold,
    established_threshold: policy.establishedMatchThreshold,
    eligible_matches: userCounts[category],
    overall_eligible_matches: userCounts.overall,
    category_counts: counts,
    leaderboard: body.action === "leaderboard" ? leaderboard : [],
    history: body.action === "history"
      ? snapshot.history.filter((change) =>
        change.category === category && change.playerId === userId
      )
      : [],
  });
}

if (import.meta.main) Deno.serve((request) => handleRankingsRequest(request));
