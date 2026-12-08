import {
  makeBackupCode,
  normalizeBackupCode,
  randomHex,
  sha256Hex,
  validateMatchEnvelope,
} from "./core.ts";
import {
  type CenturySnapshot,
  createCenturySnapshot,
  createTeamCenturySnapshot,
  reduceCenturyCommand,
} from "./reducers/century.ts";
import {
  createOpeningSnapshot,
  reduceSnookerCommand,
  type SnookerSnapshot,
} from "./reducers/snooker.ts";
import {
  createShootoutState,
  reduceShootout,
  type ShootoutState,
} from "./reducers/shootout.ts";
import {
  createPointsMatchState,
  type PointsMatchState,
  reducePointsMatch,
} from "./reducers/points.ts";

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
};

type Json = Record<string, unknown>;

function response(status: number, value: Json): Response {
  return new Response(JSON.stringify(value), { status, headers: corsHeaders });
}

function isUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
      .test(value);
}

function expiry(body: Json): string {
  const requested = typeof body.expires_in_seconds === "number"
    ? body.expires_in_seconds
    : 7200;
  if (!Number.isInteger(requested) || requested < 300 || requested > 86400) {
    throw new Error("Invite expiry must be between 5 minutes and 24 hours.");
  }
  return new Date(Date.now() + requested * 1000).toISOString();
}

export type Participant = {
  user_id: string;
  role: "participant" | "scorer" | "viewer";
  approval_status: "pending" | "approved" | "rejected";
  joined_at: string;
};
export type PlayerProfile = { id: string; display_name: string };
export type MatchRow = {
  id: string;
  created_by: string;
  manager_id: string;
  game_mode: string;
  status: string;
  settings: Json;
  initial_snapshot: Json;
  sequence_no: number;
};

function isRecord(value: unknown): value is Json {
  return value !== null && typeof value === "object" &&
    !Array.isArray(value);
}

function stableJson(value: unknown): string {
  if (Array.isArray(value)) {
    return `[${
      value.map((entry) => entry === undefined ? "null" : stableJson(entry))
        .join(",")
    }]`;
  }
  if (isRecord(value)) {
    return `{${
      Object.keys(value).filter((key) => value[key] !== undefined).sort().map((
        key,
      ) => `${JSON.stringify(key)}:${stableJson(value[key])}`).join(",")
    }}`;
  }
  if (value === undefined) return "null";
  return JSON.stringify(value);
}

function boundedInteger(
  value: unknown,
  min: number,
  max: number,
): value is number {
  return Number.isSafeInteger(value) && (value as number) >= min &&
    (value as number) <= max;
}

function requireKnownSettings(
  settings: Json,
  allowed: readonly string[],
): void {
  const unknown = Object.keys(settings).filter((key) => !allowed.includes(key));
  if (unknown.length) {
    throw new Error("Match settings contain unsupported fields.");
  }
}

function secureIndex(length: number): number {
  if (!Number.isSafeInteger(length) || length < 1) {
    throw new Error("Cannot choose an opening player from an empty roster.");
  }
  const ceiling = Math.floor(0x1_0000_0000 / length) * length;
  const words = new Uint32Array(1);
  let value: number;
  do {
    crypto.getRandomValues(words);
    value = words[0];
  } while (value >= ceiling);
  return value % length;
}

function shuffled<T>(values: readonly T[]): T[] {
  const result = [...values];
  for (let i = result.length - 1; i > 0; i--) {
    const j = secureIndex(i + 1);
    [result[i], result[j]] = [result[j], result[i]];
  }
  return result;
}

/** Build an opening projection exclusively from the database roster and settings. */
export function createCanonicalInitialSnapshot(
  match: MatchRow,
  approved: Participant[],
  profiles: PlayerProfile[],
  nowMs = Date.now(),
  startSettings: Json = {},
): Record<string, unknown> {
  const players = approved
    .filter((participant) =>
      participant.approval_status === "approved" &&
      participant.role !== "viewer"
    )
    .sort((a, b) =>
      a.joined_at.localeCompare(b.joined_at) ||
      a.user_id.localeCompare(b.user_id)
    );
  const profileById = new Map(profiles.map((profile) => [profile.id, profile]));
  const namedPlayers = players.map((participant) => {
    const name = profileById.get(participant.user_id)?.display_name;
    if (typeof name !== "string" || !name.trim()) {
      throw new Error("An approved player is missing a valid profile name.");
    }
    return { id: participant.user_id, name: name.trim() };
  });
  const settings = { ...match.settings, ...startSettings };
  switch (match.game_mode) {
    case "snooker_standard":
    case "snooker_doubles_v1":
    case "snooker_doubles_v2": {
      requireKnownSettings(settings, ["bestOf"]);
      const bestOf = settings.bestOf;
      if (!boundedInteger(bestOf, 1, 32767)) {
        throw new Error("Match settings must include a valid bestOf value.");
      }
      return createOpeningSnapshot({
        mode: match.game_mode,
        bestOf,
        playerIds: namedPlayers.map((player) => player.id),
        breakerSlot: secureIndex(namedPlayers.length),
      }) as unknown as Record<string, unknown>;
    }
    case "century": {
      requireKnownSettings(startSettings, ["targets"]);
      requireKnownSettings(settings, [
        "targetMode",
        "commonTarget",
        "targets",
        "redInPlay",
      ]);
      const targetMode = settings.targetMode;
      const commonTarget = settings.commonTarget;
      const redInPlay = settings.redInPlay;
      const targets = settings.targets;
      if (
        (targetMode !== "common" && targetMode !== "individual") ||
        typeof redInPlay !== "boolean" ||
        (targetMode === "individual" && !isRecord(targets)) ||
        (targetMode === "common" && !boundedInteger(commonTarget, 1, 10000))
      ) {
        throw new Error(
          "Century settings must include targetMode, redInPlay, and its target configuration.",
        );
      }
      const targetPlayers = namedPlayers.map((player) => ({
        ...player,
        target: targetMode === "common"
          ? commonTarget
          : isRecord(targets)
          ? targets[player.id]
          : undefined,
      }));
      if (
        targetPlayers.some((player) => !boundedInteger(player.target, 1, 10000))
      ) {
        throw new Error("Century requires a valid target for every player.");
      }
      if (
        isRecord(targets) &&
        Object.keys(targets).some((id) =>
          !namedPlayers.some((p) => p.id === id)
        )
      ) {
        throw new Error("Century targets cannot include non-players.");
      }
      return createCenturySnapshot({
        players: targetPlayers as Array<
          { id: string; name: string; target: number }
        >,
        targetMode,
        commonTarget: targetMode === "common" ? commonTarget as number : null,
        redInPlay,
        turnOrder: shuffled(targetPlayers.map((player) => player.id)),
      }) as unknown as Record<string, unknown>;
    }
    case "team_century": {
      requireKnownSettings(startSettings, ["teamByPlayer"]);
      requireKnownSettings(settings, [
        "target",
        "redInPlay",
        "teamAName",
        "teamBName",
        "teamByPlayer",
      ]);
      const target = settings.target;
      const redInPlay = settings.redInPlay;
      const teamAName = settings.teamAName;
      const teamBName = settings.teamBName;
      const teamByPlayer = settings.teamByPlayer;
      if (
        !boundedInteger(target, 1, 10000) || typeof redInPlay !== "boolean" ||
        typeof teamAName !== "string" || typeof teamBName !== "string" ||
        !isRecord(teamByPlayer)
      ) {
        throw new Error(
          "Team Century settings must include target, redInPlay, and team names.",
        );
      }
      const assignments = teamByPlayer;
      if (
        Object.keys(assignments).some((id) =>
          !namedPlayers.some((p) => p.id === id)
        )
      ) {
        throw new Error("Team Century assignments cannot include non-players.");
      }
      const teamPlayers = namedPlayers.map((player) => ({
        ...player,
        team: assignments[player.id],
      }));
      if (
        teamPlayers.some((player) => player.team !== "a" && player.team !== "b")
      ) {
        throw new Error("Assign every Team Century player to team a or b.");
      }
      return createTeamCenturySnapshot({
        players: teamPlayers as Array<{
          id: string;
          name: string;
          team: "a" | "b";
        }>,
        teamAName,
        teamBName,
        target,
        redInPlay,
      }) as unknown as Record<string, unknown>;
    }
    case "shootout": {
      requireKnownSettings(settings, ["bestOf", "durationMinutes"]);
      const bestOf = settings.bestOf;
      const durationMinutes = settings.durationMinutes;
      if (
        !boundedInteger(bestOf, 1, 13) ||
        !(durationMinutes === null || boundedInteger(durationMinutes, 1, 1440))
      ) {
        throw new Error(
          "Shootout settings must include bestOf and durationMinutes (or null for unlimited).",
        );
      }
      return createShootoutState({
        matchId: match.id,
        bestOf,
        playerIds: namedPlayers.map((player) => player.id),
        breakerSlot: secureIndex(namedPlayers.length),
        durationMinutes,
        nowMs,
      });
    }
    case "points": {
      requireKnownSettings(settings, [
        "plannedFrames",
        "currency",
        "pointValueMinor",
        "tPerPlayer",
      ]);
      if (
        !boundedInteger(settings.plannedFrames, 1, 10000) ||
        typeof settings.currency !== "string" ||
        !boundedInteger(settings.pointValueMinor, 1, 1_000_000_000) ||
        !boundedInteger(settings.tPerPlayer, 0, 1_000_000_000)
      ) {
        throw new Error(
          "Points settings must include plannedFrames, currency, pointValueMinor, and tPerPlayer.",
        );
      }
      return createPointsMatchState({
        id: match.id,
        createdBy: match.created_by,
        createdAtMs: nowMs,
        plannedFrames: settings.plannedFrames,
        currency: settings.currency,
        pointValueMinor: settings.pointValueMinor,
        tPerPlayer: settings.tPerPlayer,
        players: namedPlayers,
        seatOrder: shuffled(namedPlayers).map((player) => player.id),
      });
    }
    default:
      throw new Error("Unsupported live match mode.");
  }
}

type ReducerApplyResult = {
  snapshot: Record<string, unknown>;
  audit: Record<string, unknown>;
  command: Record<string, unknown>;
  complete: boolean;
};

/** Run the owning mode reducer. Actor/clock context is always server-derived. */
export function reduceCanonicalCommand(
  mode: string,
  snapshot: Record<string, unknown>,
  rawCommand: unknown,
  eventId: string,
  nowMs: number,
  canCorrect: boolean,
  allowPointsRosterChange = false,
  historyAlreadyValidated = false,
): ReducerApplyResult {
  if (!isRecord(rawCommand)) throw new Error("A mode command is required.");
  switch (mode) {
    case "snooker_standard":
    case "snooker_doubles_v1":
    case "snooker_doubles_v2": {
      const current = snapshot as unknown as SnookerSnapshot;
      const result = reduceSnookerCommand(
        current,
        rawCommand,
        current.frame.strikerSlot,
        { eventId, canCorrect, replayVerified: historyAlreadyValidated },
      );
      if (!result.ok) throw new Error(result.error);
      // Snooker's undo audit stores the action being reversed in its event
      // record. Persist the submitted operation separately so replay applies
      // an undo rather than executing the former pot a second time.
      const command = rawCommand.type === "undo"
        ? { type: "undo" }
        : result.event.action;
      return {
        snapshot: result.snapshot as unknown as Record<string, unknown>,
        audit: result.event as unknown as Record<string, unknown>,
        command,
        complete: result.snapshot.status === "completed",
      };
    }
    case "century":
    case "team_century": {
      const current = snapshot as unknown as CenturySnapshot;
      const actorId = current.pendingYellowDecision
        ? current.pendingYellowActorId
        : current.turnOrder[current.turnIndex];
      if (!actorId && rawCommand.type !== "end_match") {
        throw new Error("Century state has no authorized active player.");
      }
      const result = reduceCenturyCommand(
        current,
        rawCommand,
        actorId ?? "",
        {
          eventId,
          canCorrect,
          canEndMatch: canCorrect,
          replayVerified: historyAlreadyValidated,
        },
      );
      if (!result.ok) throw new Error(result.error);
      return {
        snapshot: result.snapshot as unknown as Record<string, unknown>,
        audit: result.event as unknown as Record<string, unknown>,
        command: result.event.action,
        complete: result.snapshot.status === "completed",
      };
    }
    case "shootout": {
      const current = snapshot as unknown as ShootoutState;
      const result = reduceShootout(current, rawCommand, {
        serverNowMs: nowMs,
        serverEventId: eventId,
        actorSlot: current.snooker.frame.strikerSlot,
        canCorrect,
        replayVerified: historyAlreadyValidated,
      });
      if (!result.ok) throw new Error(result.error);
      const event = result.state.events.at(-1);
      if (!event || event.id !== eventId) {
        throw new Error("Shootout reducer did not append the requested event.");
      }
      return {
        snapshot: result.state as unknown as Record<string, unknown>,
        audit: event as unknown as Record<string, unknown>,
        command: event.command as unknown as Record<string, unknown>,
        complete: result.state.status === "completed",
      };
    }
    case "points": {
      if (
        !allowPointsRosterChange && (
          rawCommand.type === "join_player" ||
          rawCommand.type === "depart_player"
        )
      ) {
        throw new Error(
          "Points player roster changes require the trusted transactional roster boundary.",
        );
      }
      const current = snapshot as unknown as PointsMatchState;
      const result = reducePointsMatch(current, rawCommand, {
        nowMs,
        eventId,
        replayVerified: historyAlreadyValidated,
      });
      if (!result.ok) throw new Error(result.error);
      const event = result.state.events.at(-1);
      if (!event || event.id !== eventId) {
        throw new Error("Points reducer did not append the requested event.");
      }
      return {
        snapshot: result.state as unknown as Record<string, unknown>,
        audit: event as unknown as Record<string, unknown>,
        command: event.action as unknown as Record<string, unknown>,
        complete: result.state.ledger.matchEnded,
      };
    }
    default:
      throw new Error("Unsupported live match mode.");
  }
}

function modeEventIdempotencyKey(row: Json): string {
  const key = row.idempotency_key;
  if (!isUuid(key)) throw new Error("Stored event has an invalid identity.");
  return key;
}

function differingJsonPaths(
  left: unknown,
  right: unknown,
  path = "",
): string[] {
  if (stableJson(left) === stableJson(right)) return [];
  if (isRecord(left) && isRecord(right)) {
    const keys = new Set([...Object.keys(left), ...Object.keys(right)]);
    return [...keys].flatMap((key) =>
      differingJsonPaths(left[key], right[key], path ? `${path}.${key}` : key)
    );
  }
  if (Array.isArray(left) && Array.isArray(right)) {
    const differences: string[] = [];
    const length = Math.max(left.length, right.length);
    for (let index = 0; index < length; index++) {
      differences.push(
        ...differingJsonPaths(left[index], right[index], `${path}[${index}]`),
      );
    }
    return differences;
  }
  return [path || "$root"];
}

/** Rebuild from the DB-owned opening projection and verify each server audit. */
function replayCanonicalEvents(
  match: MatchRow,
  rows: Json[],
): Record<string, unknown> {
  let state = match.initial_snapshot as Record<string, unknown>;
  if (!isRecord(state) || Object.keys(state).length === 0) {
    throw new Error("The match has no canonical opening state.");
  }
  if (rows.length !== match.sequence_no) {
    throw new Error("Match sequence does not match its event history.");
  }
  for (let i = 0; i < rows.length; i++) {
    if (rows[i].sequence_no !== i + 1) {
      throw new Error("Match event sequence is not contiguous.");
    }
  }
  const created = rows[0];
  const startIndex = rows.findIndex((row) =>
    row.event_type === "match_started"
  );
  if (created?.event_type !== "match_created" || startIndex < 1) {
    throw new Error("Match opening events are invalid.");
  }
  const allowedManagementEvents = new Set([
    "manager_handover",
    "join_approved",
    "join_rejected",
    "role_changed",
    "invite_rotated",
    "invite_revoked",
  ]);
  for (const row of rows.slice(1, startIndex)) {
    if (
      !allowedManagementEvents.has(String(row.event_type)) ||
      !isRecord(row.payload)
    ) {
      throw new Error("Match has an invalid event before its start.");
    }
  }
  const started = rows[startIndex];
  if (!isRecord(started.payload)) {
    throw new Error("Match start event is invalid.");
  }
  for (const row of rows.slice(startIndex + 1)) {
    if (
      allowedManagementEvents.has(String(row.event_type)) ||
      row.event_type === "match_completed"
    ) {
      if (!isRecord(row.payload)) {
        throw new Error("Match management event is invalid.");
      }
      continue;
    }
    if (
      row.event_type !== "scoring_action" || !isRecord(row.payload) ||
      !isRecord(row.payload.command) || !isRecord(row.payload.audit)
    ) throw new Error("Match contains an invalid scoring event.");
    const storedCommand = row.payload.command;
    if (!isRecord(storedCommand.command)) {
      throw new Error("Stored scoring command is invalid.");
    }
    const audit = row.payload.audit;
    let nowMs = Date.parse(String(row.created_at));
    if (match.game_mode === "points") {
      const atMs = audit.atMs;
      if (!Number.isSafeInteger(atMs)) {
        throw new Error("Points event has no server event time.");
      }
      nowMs = atMs as number;
    }
    if (match.game_mode === "shootout") {
      const requestedAtMs = audit.requestedAtMs;
      if (!Number.isSafeInteger(requestedAtMs)) {
        throw new Error("Shootout event has no server clock time.");
      }
      nowMs = requestedAtMs as number;
    }
    const reduced = reduceCanonicalCommand(
      match.game_mode,
      state,
      storedCommand.command,
      modeEventIdempotencyKey(row),
      nowMs,
      true,
      match.game_mode === "points",
      true,
    );
    if (stableJson(reduced.audit) !== stableJson(audit)) {
      const fields = differingJsonPaths(reduced.audit, audit).slice(0, 12);
      throw new Error(
        `Stored scoring audit does not replay canonically at sequence ${row.sequence_no}; fields: ${
          fields.join(",") || "unknown"
        }.`,
      );
    }
    state = reduced.snapshot;
  }
  return state;
}

export async function replayCanonicalEventsWithHash(
  match: MatchRow,
  rows: Json[],
): Promise<Record<string, unknown>> {
  const startEvent = rows.find((row) => row.event_type === "match_started");
  if (startEvent && isRecord(startEvent.payload)) {
    const expected = await sha256Hex(stableJson(match.initial_snapshot));
    if (startEvent.payload.snapshot_sha256 !== expected) {
      throw new Error(
        "Canonical opening state does not match its start event.",
      );
    }
  } else {
    throw new Error("Match start event is missing.");
  }
  return replayCanonicalEvents(match, rows);
}

/** Resolve an append retry before reduction so the same request is never applied twice. */
export function findIdempotentRetry(
  rows: Json[],
  actorId: string,
  idempotencyKey: string,
  command: Record<string, unknown>,
): { kind: "none" } | { kind: "conflict" } | { kind: "duplicate"; row: Json } {
  const row = rows.find((item) =>
    item.actor_id === actorId && item.idempotency_key === idempotencyKey
  );
  if (!row) return { kind: "none" };
  const payload = isRecord(row.payload) ? row.payload : {};
  const stored = isRecord(payload.command) ? payload.command : {};
  if (stableJson(stored.request) !== stableJson(command)) {
    return { kind: "conflict" };
  }
  return { kind: "duplicate", row };
}

export async function handleLiveMatchRequest(
  request: Request,
): Promise<Response> {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return response(405, { error: "POST required." });
  }

  const baseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const authorization = request.headers.get("authorization");
  if (!baseUrl || !anonKey) {
    return response(503, { error: "Live match service is not configured." });
  }
  if (!authorization?.startsWith("Bearer ") || authorization.length < 40) {
    return response(401, { error: "Authenticated session required." });
  }

  let body: Json;
  try {
    const raw = await request.text();
    if (raw.length > 65536) {
      return response(413, { error: "Request is too large." });
    }
    body = JSON.parse(raw);
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      throw new Error("JSON object required.");
    }
  } catch {
    return response(400, { error: "A valid JSON object is required." });
  }

  const root = baseUrl.replace(/\/$/, "");
  const headers = {
    apikey: anonKey,
    authorization,
    "content-type": "application/json",
  };
  const callRpc = async (
    name: string,
    args: Json,
  ): Promise<
    {
      data?: unknown;
      error?: string;
      errorCode?: string;
      detail?: string;
      status: number;
    }
  > => {
    const result = await fetch(`${root}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers,
      body: JSON.stringify(args),
    });
    const text = await result.text();
    if (!result.ok) {
      let message = "Live match request failed.";
      let errorCode: string | undefined;
      let detail: string | undefined;
      try {
        const error = JSON.parse(text);
        message = typeof error.message === "string" ? error.message : message;
        errorCode = typeof error.code === "string" ? error.code : undefined;
        detail = typeof error.details === "string" ? error.details : undefined;
      } catch { /* keep generic error */ }
      return { error: message, errorCode, detail, status: result.status };
    }
    return { data: text ? JSON.parse(text) : null, status: result.status };
  };
  const callRead = async (
    table: string,
    query: string,
  ): Promise<{ data?: unknown; error?: string; status: number }> => {
    const result = await fetch(`${root}/rest/v1/${table}?${query}`, {
      headers,
    });
    const text = await result.text();
    if (!result.ok) {
      return {
        error: "Could not load authorized match data.",
        status: result.status,
      };
    }
    return { data: text ? JSON.parse(text) : [], status: result.status };
  };
  const callServiceRpc = async (
    name: string,
    args: Json,
  ): Promise<{
    data?: unknown;
    error?: string;
    errorCode?: string;
    status: number;
  }> => {
    if (!serviceKey) {
      return {
        error: "Trusted live match service is not configured.",
        status: 503,
      };
    }
    const result = await fetch(`${root}/rest/v1/rpc/${name}`, {
      method: "POST",
      headers: {
        apikey: serviceKey,
        authorization: `Bearer ${serviceKey}`,
        "content-type": "application/json",
      },
      body: JSON.stringify(args),
    });
    const text = await result.text();
    if (!result.ok) {
      let message = "Trusted live match request failed.";
      let errorCode: string | undefined;
      try {
        const error = JSON.parse(text);
        if (typeof error.message === "string") message = error.message;
        if (typeof error.code === "string") errorCode = error.code;
      } catch { /* keep generic error */ }
      return { error: message, errorCode, status: result.status };
    }
    return { data: text ? JSON.parse(text) : null, status: result.status };
  };
  const callServiceRead = async (
    table: string,
    query: URLSearchParams,
  ): Promise<{ data?: unknown; error?: string; status: number }> => {
    if (!serviceKey) {
      return {
        error: "Trusted live match service is not configured.",
        status: 503,
      };
    }
    const result = await fetch(`${root}/rest/v1/${table}?${query.toString()}`, {
      headers: {
        apikey: serviceKey,
        authorization: `Bearer ${serviceKey}`,
      },
    });
    const text = await result.text();
    if (!result.ok) {
      return {
        error: "Trusted live match data could not be loaded.",
        status: result.status,
      };
    }
    return { data: text ? JSON.parse(text) : [], status: result.status };
  };
  const authenticatedUser = async (): Promise<{ id: string } | null> => {
    const result = await fetch(`${root}/auth/v1/user`, { headers });
    if (!result.ok) return null;
    const value = await result.json();
    return isRecord(value) && isUuid(value.id) ? { id: value.id } : null;
  };
  const departPointsPlayer = async (
    matchId: string,
    playerId: string,
    idempotencyKey: unknown,
  ): Promise<Response> => {
    const user = await authenticatedUser();
    if (!user) {
      return response(401, { error: "Authenticated session required." });
    }
    if (!isUuid(idempotencyKey)) {
      return response(400, {
        error: "A stable idempotency_key is required for a Points departure.",
      });
    }
    const [matchResult, participantResult, eventResult] = await Promise.all([
      callRead(
        "live_matches",
        `id=eq.${matchId}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no`,
      ),
      callRead(
        "live_match_participants",
        `match_id=eq.${matchId}&user_id=eq.${playerId}&select=user_id,role,approval_status,joined_at`,
      ),
      callRead(
        "live_match_events",
        `match_id=eq.${matchId}&select=id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at&order=sequence_no.asc`,
      ),
    ]);
    if (matchResult.error || participantResult.error || eventResult.error) {
      return response(502, {
        error: "Could not validate the Points departure.",
      });
    }
    const match = (matchResult.data as MatchRow[] | undefined)?.[0];
    const participant = (participantResult.data as Participant[] | undefined)
      ?.[0];
    if (!match || !participant) {
      return response(404, { error: "Points player was not found." });
    }
    if (match.game_mode !== "points" || match.status !== "live") {
      return response(409, {
        error: "Only a live Points match accepts departures.",
      });
    }
    if (match.manager_id !== user.id) {
      return response(403, {
        error: "Only the match manager can approve a Points departure.",
      });
    }
    if (match.manager_id === playerId) {
      return response(409, {
        error: "Hand over match management before the manager leaves.",
      });
    }
    if (
      participant.role === "viewer" ||
      participant.approval_status !== "approved"
    ) {
      return response(409, {
        error: "Only an active approved Points player can leave.",
      });
    }
    const rows = eventResult.data as Json[];
    const existing = rows.find((event) =>
      event.actor_id === user.id && event.idempotency_key === idempotencyKey
    );
    if (existing) {
      const payload = isRecord(existing.payload) ? existing.payload : {};
      const wrapper = isRecord(payload.command) ? payload.command : {};
      const requestBody = isRecord(wrapper.request) ? wrapper.request : {};
      if (requestBody.playerId !== playerId) {
        return response(409, {
          error: "Idempotency key belongs to another player departure.",
        });
      }
      try {
        await replayCanonicalEventsWithHash(match, rows);
      } catch (error) {
        return response(409, {
          error: error instanceof Error
            ? error.message
            : "Match replay failed.",
        });
      }
      return response(200, {
        match_id: matchId,
        sequence_no: existing.sequence_no,
        event_id: existing.id,
        duplicate: true,
      });
    }
    if (!serviceKey) {
      return response(503, {
        error: "Trusted live match service is not configured.",
      });
    }
    let current: Record<string, unknown>;
    try {
      current = await replayCanonicalEventsWithHash(match, rows);
    } catch (error) {
      return response(409, {
        error: error instanceof Error ? error.message : "Match replay failed.",
      });
    }
    const points = current as unknown as PointsMatchState;
    if (!points.ledger.frameBoundary || points.ledger.matchEnded) {
      return response(409, {
        error: "Points players may leave only at a live frame boundary.",
      });
    }
    const activePlayer = points.ledger.players.find((player) =>
      player.id === playerId && player.active
    );
    if (!activePlayer) {
      return response(409, {
        error: "Player is not active in this Points ledger.",
      });
    }
    const nowMs = Date.now();
    const action = { type: "depart_player", playerId };
    const reduced = reducePointsMatch(points, action, {
      nowMs,
      eventId: idempotencyKey,
      replayVerified: true,
    });
    if (!reduced.ok) return response(409, { error: reduced.error });
    const audit = reduced.state.events.at(-1);
    if (!audit || audit.id !== idempotencyKey) {
      return response(409, {
        error: "Points reducer did not record the departure.",
      });
    }
    const result = await callServiceRpc("depart_live_points_player", {
      p_match_id: matchId,
      p_manager_id: user.id,
      p_player_id: playerId,
      p_expected_sequence: match.sequence_no,
      p_idempotency_key: idempotencyKey,
      p_command: {
        request: { playerId },
        command: audit.action,
      },
      p_audit_event: audit,
    });
    if (result.error) {
      return response(
        result.status >= 400 && result.status < 500 ? result.status : 502,
        {
          error: result.error,
        },
      );
    }
    return response(200, {
      ...(result.data as Json),
      audit,
    });
  };

  try {
    const action = body.action;
    if (typeof action !== "string") {
      return response(400, { error: "action is required." });
    }
    if (action === "create") {
      const validation = validateMatchEnvelope(body);
      if (validation) return response(400, { error: validation });
      if (
        body.initial_snapshot !== undefined &&
        Object.keys(body.initial_snapshot as Json).length > 0
      ) {
        return response(400, {
          error:
            "Shared match initial scores are server-owned and cannot be supplied by a client.",
        });
      }
      const token = randomHex(32);
      const backupCode = makeBackupCode();
      const result = await callRpc("create_live_match", {
        p_game_mode: body.game_mode,
        p_settings: body.settings ?? {},
        p_initial_snapshot: body.initial_snapshot ?? {},
        p_join_token_digest: await sha256Hex(token),
        p_backup_code_digest: await sha256Hex(normalizeBackupCode(backupCode)),
        p_join_expires_at: expiry(body),
      });
      return result.error
        ? response(
          result.status >= 400 && result.status < 500 ? result.status : 502,
          { error: result.error },
        )
        : response(201, {
          ...(result.data as Json),
          join_token: token,
          backup_code: backupCode,
        });
    }
    if (action === "join") {
      const token = typeof body.join_token === "string" ? body.join_token : "";
      const backup = typeof body.backup_code === "string"
        ? normalizeBackupCode(body.backup_code)
        : "";
      if (
        (!/^[a-f0-9]{64}$/i.test(token)) &&
        !/^[23456789ABCDEFGHJKLMNPQRSTUVWXYZ]{10}$/.test(backup)
      ) {
        return response(400, {
          error: "A valid join token or backup code is required.",
        });
      }
      const result = await callRpc("join_live_match", {
        p_token_digest: /^[a-f0-9]{64}$/i.test(token)
          ? await sha256Hex(token.toLowerCase())
          : null,
        p_backup_digest: backup ? await sha256Hex(backup) : null,
      });
      if (result.error) {
        return response(
          result.status >= 400 && result.status < 500 ? result.status : 502,
          { error: result.error },
        );
      }
      const joined = result.data as Json;
      if (typeof joined?.error === "string") {
        return response(joined.code === "rate_limited" ? 429 : 400, {
          error: joined.error,
          code: joined.code,
        });
      }
      return response(200, joined);
    }
    if (action === "list_mine") {
      const result = await callRead(
        "live_matches",
        "select=id,manager_id,game_mode,status,created_at,sequence_no&order=created_at.desc&limit=100",
      );
      if (result.error) return response(502, { error: result.error });
      return response(200, { matches: result.data ?? [] });
    }
    if (action === "read") {
      if (!isUuid(body.match_id)) {
        return response(400, { error: "Valid match_id required." });
      }
      const match = await callRead(
        "live_matches",
        `id=eq.${body.match_id}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no,join_open,join_expires_at,created_at,started_at,completed_at`,
      );
      if (match.error) return response(502, { error: match.error });
      const records = match.data as Json[];
      if (!records?.length) {
        return response(404, { error: "Match not found or not accessible." });
      }
      const [participants, events] = await Promise.all([
        callRead(
          "live_match_participants",
          `match_id=eq.${body.match_id}&select=id,user_id,role,approval_status,joined_at,last_seen_at&order=joined_at.asc`,
        ),
        callRead(
          "live_match_events",
          `match_id=eq.${body.match_id}&select=id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at&order=sequence_no.asc`,
        ),
      ]);
      if (participants.error || events.error) {
        return response(502, {
          error: "Could not load authorized match history.",
        });
      }
      const matchRow = records[0] as MatchRow;
      let canonicalState: Record<string, unknown> | null = null;
      if (matchRow.status === "live" || matchRow.status === "completed") {
        try {
          canonicalState = await replayCanonicalEventsWithHash(
            matchRow,
            events.data as Json[],
          );
        } catch (error) {
          return response(409, {
            error: error instanceof Error
              ? `Match history failed validation: ${error.message}`
              : "Match history failed canonical replay.",
          });
        }
      }
      return response(200, {
        match: matchRow,
        participants: participants.data,
        events: events.data,
        state: canonicalState,
      });
    }

    const matchId = body.match_id;
    if (!isUuid(matchId)) {
      return response(400, { error: "Valid match_id required." });
    }
    if (action === "start") {
      const user = await authenticatedUser();
      if (!user) {
        return response(401, { error: "Authenticated session required." });
      }
      const [matchResult, participantResult] = await Promise.all([
        callRead(
          "live_matches",
          `id=eq.${matchId}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no`,
        ),
        callRead(
          "live_match_participants",
          `match_id=eq.${matchId}&select=user_id,role,approval_status,joined_at&order=joined_at.asc`,
        ),
      ]);
      if (matchResult.error || participantResult.error) {
        return response(502, { error: "Could not load the match roster." });
      }
      const matchRows = matchResult.data as MatchRow[];
      const match = matchRows?.[0];
      if (!match) {
        return response(404, { error: "Match not found or not accessible." });
      }
      if (match.manager_id !== user.id) {
        return response(403, {
          error: "Only the match manager can start the match.",
        });
      }
      if (match.status === "live") {
        return response(200, {
          match_id: match.id,
          sequence_no: match.sequence_no,
          status: "live",
          duplicate: true,
        });
      }
      if (match.status !== "joining") {
        return response(409, {
          error: "Match cannot be started from its current state.",
        });
      }
      if (
        body.initial_snapshot !== undefined &&
        isRecord(body.initial_snapshot) &&
        Object.keys(body.initial_snapshot).length > 0
      ) {
        return response(400, { error: "Opening state is server-owned." });
      }
      const startSettings = body.start_settings === undefined
        ? {}
        : isRecord(body.start_settings)
        ? body.start_settings
        : null;
      if (!startSettings) {
        return response(400, { error: "start_settings must be an object." });
      }
      const approved = (participantResult.data as Participant[])
        ?.filter((participant) => participant.approval_status === "approved") ??
        [];
      const players = approved.filter((participant) =>
        participant.role !== "viewer"
      );
      if (players.some((participant) => !isUuid(participant.user_id))) {
        return response(409, { error: "The approved roster is invalid." });
      }
      if (!serviceKey) {
        return response(503, {
          error: "Trusted live match service is not configured.",
        });
      }
      const ids = players.map((participant) => participant.user_id);
      const query = new URLSearchParams({
        select: "id,display_name",
        id: `in.(${ids.join(",")})`,
      });
      const profileResult = ids.length
        ? await callServiceRead("profiles", query)
        : { error: "No approved players.", status: 400 };
      if (profileResult.error) {
        return response(409, {
          error: "Could not resolve the approved player profiles.",
        });
      }
      let initialSnapshot: Record<string, unknown>;
      try {
        initialSnapshot = createCanonicalInitialSnapshot(
          match,
          approved,
          profileResult.data as PlayerProfile[],
          Date.now(),
          startSettings,
        );
      } catch (error) {
        return response(400, {
          error: error instanceof Error
            ? error.message
            : "Invalid match setup.",
        });
      }
      const snapshotHash = await sha256Hex(stableJson(initialSnapshot));
      const result = await callServiceRpc("start_live_match_trusted", {
        p_match_id: matchId,
        p_actor_id: user.id,
        p_initial_snapshot: initialSnapshot,
        p_idempotency_key: crypto.randomUUID(),
        p_snapshot_sha256: snapshotHash,
      });
      if (result.error) {
        const freshMatch = await callRead(
          "live_matches",
          `id=eq.${matchId}&select=id,manager_id,status,sequence_no`,
        );
        const latest = (freshMatch.data as Array<Json> | undefined)?.[0];
        if (latest?.status === "live" && latest.manager_id === user.id) {
          return response(200, {
            match_id: matchId,
            sequence_no: latest.sequence_no,
            status: "live",
            duplicate: true,
          });
        }
        return response(
          result.status >= 400 && result.status < 500 ? result.status : 502,
          { error: result.error },
        );
      }
      return response(200, {
        ...(result.data as Json),
        status: "live",
      });
    }
    if (action === "append_event") {
      const user = await authenticatedUser();
      if (!user) {
        return response(401, { error: "Authenticated session required." });
      }
      const idempotencyKey = body.idempotency_key;
      const expectedSequence = body.expected_sequence;
      const command = body.command ?? body.payload;
      if (
        !isUuid(idempotencyKey) ||
        !boundedInteger(expectedSequence, 1, Number.MAX_SAFE_INTEGER) ||
        !isRecord(command)
      ) {
        return response(400, {
          error:
            "append_event requires a UUID idempotency_key, expected_sequence, and a mode command.",
        });
      }
      if (body.reference_event_id != null && !isUuid(body.reference_event_id)) {
        return response(400, { error: "reference_event_id must be a UUID." });
      }
      const [matchResult, participantResult, eventResult] = await Promise.all([
        callRead(
          "live_matches",
          `id=eq.${matchId}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no`,
        ),
        callRead(
          "live_match_participants",
          `match_id=eq.${matchId}&select=user_id,role,approval_status,joined_at&order=joined_at.asc`,
        ),
        callRead(
          "live_match_events",
          `match_id=eq.${matchId}&select=id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at&order=sequence_no.asc`,
        ),
      ]);
      if (matchResult.error || participantResult.error || eventResult.error) {
        return response(502, {
          error: "Could not load authorized match state.",
        });
      }
      const match = (matchResult.data as MatchRow[])?.[0];
      if (!match) {
        return response(404, { error: "Match not found or not accessible." });
      }
      if (match.status !== "live") {
        return response(409, {
          error: "Only a live match accepts scoring actions.",
        });
      }
      const participants = participantResult.data as Participant[];
      const caller = participants?.find((row) =>
        row.user_id === user.id && row.approval_status === "approved"
      );
      const canScore = match.manager_id === user.id ||
        caller?.role === "scorer";
      if (!canScore) {
        return response(403, {
          error: "Approved scorer permission is required.",
        });
      }
      const rows = eventResult.data as Json[];
      const retry = findIdempotentRetry(
        rows,
        user.id,
        idempotencyKey,
        command,
      );
      if (retry.kind === "conflict") {
        return response(409, {
          error: "Idempotency key was already used for another command.",
        });
      }
      if (retry.kind === "duplicate") {
        const prior = retry.row;
        try {
          await replayCanonicalEventsWithHash(match, rows);
        } catch (error) {
          return response(409, {
            error: error instanceof Error
              ? error.message
              : "Canonical event replay failed.",
          });
        }
        return response(200, {
          match_id: matchId,
          sequence_no: prior.sequence_no,
          event_id: prior.id,
          duplicate: true,
        });
      }
      if (!serviceKey) {
        return response(503, {
          error: "Trusted live match service is not configured.",
        });
      }
      if (expectedSequence !== match.sequence_no) {
        return response(409, {
          error: "Stale match sequence; reload before retrying.",
          current_sequence: match.sequence_no,
        });
      }
      let current: Record<string, unknown>;
      try {
        current = await replayCanonicalEventsWithHash(match, rows);
      } catch (error) {
        return response(409, {
          error: error instanceof Error
            ? error.message
            : "Canonical event replay failed.",
        });
      }
      const nowMs = Date.now();
      let reduced: ReducerApplyResult;
      try {
        reduced = reduceCanonicalCommand(
          match.game_mode,
          current,
          command,
          idempotencyKey,
          nowMs,
          true,
          false,
          true,
        );
      } catch (error) {
        return response(400, {
          error: error instanceof Error
            ? error.message
            : "Invalid game action.",
        });
      }
      const referenceEventId = reduced.audit.undoesEventId == null
        ? null
        : rows.find((row) =>
          row.idempotency_key === reduced.audit.undoesEventId
        )?.id ?? null;
      if (reduced.audit.undoesEventId != null && !referenceEventId) {
        return response(409, {
          error: "Undo reference is missing from the event history.",
        });
      }
      if (
        body.reference_event_id != null &&
        body.reference_event_id !== referenceEventId
      ) {
        return response(400, {
          error: "reference_event_id does not match the reducer's undo target.",
        });
      }
      const storedPayload = {
        request: command,
        command: reduced.command,
        audit: reduced.audit,
      };
      const result = await callServiceRpc("append_trusted_live_match_event", {
        p_match_id: matchId,
        p_expected_sequence: expectedSequence,
        p_actor_id: user.id,
        p_idempotency_key: idempotencyKey,
        p_command: storedPayload,
        p_audit_event: reduced.audit,
        p_reference_event_id: referenceEventId,
        p_complete: reduced.complete,
      });
      if (result.error) {
        // Concurrent identical retries can use a later ingress time (notably
        // for Shootout). If the first transaction committed, confirm the
        // persisted request and replay the new head before returning success.
        const [freshMatchResult, freshEventsResult] = await Promise.all([
          callRead(
            "live_matches",
            `id=eq.${matchId}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no`,
          ),
          callRead(
            "live_match_events",
            `match_id=eq.${matchId}&select=id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at&order=sequence_no.asc`,
          ),
        ]);
        const freshMatch = (freshMatchResult.data as MatchRow[] | undefined)
          ?.[0];
        const freshRows = freshEventsResult.data as Json[] | undefined;
        const committed = freshRows?.find((row) =>
          row.actor_id === user.id && row.idempotency_key === idempotencyKey
        );
        if (freshMatch && freshRows && committed) {
          const committedPayload = isRecord(committed.payload)
            ? committed.payload
            : {};
          const committedCommand = isRecord(committedPayload.command)
            ? committedPayload.command
            : {};
          if (stableJson(committedCommand.request) === stableJson(command)) {
            try {
              await replayCanonicalEventsWithHash(freshMatch, freshRows);
              return response(200, {
                match_id: matchId,
                sequence_no: committed.sequence_no,
                event_id: committed.id,
                duplicate: true,
              });
            } catch { /* preserve the original transactional error */ }
          }
        }
        const status = result.status === 409 || result.errorCode === "40001"
          ? 409
          : result.status >= 400 && result.status < 500
          ? result.status
          : 502;
        return response(status, { error: result.error });
      }
      return response(200, {
        ...(result.data as Json),
        match_id: matchId,
        audit: reduced.audit,
      });
    }
    const rpcByAction: Record<string, [string, Json]> = {
      approve_join: ["approve_live_match_join", {
        p_match_id: matchId,
        p_user_id: body.user_id,
        p_approve: body.approve === true,
      }],
      set_role: ["set_live_match_role", {
        p_match_id: matchId,
        p_user_id: body.user_id,
        p_role: body.role,
      }],
      revoke_invite: ["revoke_live_match_invite", { p_match_id: matchId }],
      end: ["end_live_match", { p_match_id: matchId }],
      heartbeat: ["heartbeat_live_match", { p_match_id: matchId }],
      handover: ["handover_live_match", {
        p_match_id: matchId,
        p_new_manager_id: body.user_id,
      }],
    };
    if (action === "rotate_invite") {
      const token = randomHex(32);
      const backupCode = makeBackupCode();
      const result = await callRpc("replace_live_match_invite", {
        p_match_id: matchId,
        p_token_digest: await sha256Hex(token),
        p_backup_digest: await sha256Hex(normalizeBackupCode(backupCode)),
        p_expires_at: expiry(body),
        p_join_open: body.join_open !== false,
      });
      return result.error
        ? response(
          result.status >= 400 && result.status < 500 ? result.status : 502,
          { error: result.error },
        )
        : response(200, {
          ...(result.data as Json),
          join_token: token,
          backup_code: backupCode,
        });
    }
    if (
      (action === "approve_join" || action === "set_role") &&
      isUuid(body.user_id)
    ) {
      const matchResult = await callRead(
        "live_matches",
        `id=eq.${matchId}&select=game_mode,status`,
      );
      const row = (matchResult.data as Array<Json> | undefined)?.[0];
      if (matchResult.error) {
        return response(502, {
          error: "Could not verify roster change permissions.",
        });
      }
      if (row?.status === "live" && action === "set_role") {
        let currentRole: unknown = null;
        if (action === "set_role") {
          const participantResult = await callRead(
            "live_match_participants",
            `match_id=eq.${matchId}&user_id=eq.${body.user_id}&select=role,approval_status`,
          );
          if (participantResult.error) {
            return response(502, {
              error: "Could not verify the joining player role.",
            });
          }
          const participant =
            (participantResult.data as Array<Json> | undefined)?.[0];
          currentRole = participant?.role;
        }
        const addsPlayerSlot = currentRole === "viewer" &&
          body.role !== "viewer";
        const departsPointsPlayer = row.game_mode === "points" &&
          currentRole !== "viewer" && body.role === "viewer";
        if (departsPointsPlayer) {
          return await departPointsPlayer(
            matchId,
            body.user_id,
            body.idempotency_key,
          );
        }
        if (addsPlayerSlot) {
          return response(409, {
            error: row.game_mode === "points"
              ? "Changing a live Points viewer into a player requires a pending join request and a transactional frame-boundary approval."
              : "The active game's player slots are fixed at start; late arrivals may join as viewers.",
          });
        }
      }
    }
    if (action === "approve_join") {
      if (!isUuid(body.user_id)) {
        return response(400, { error: "Valid user_id required." });
      }
      if (body.approve !== true) {
        // Rejections do not alter the canonical player roster.
      } else {
        const user = await authenticatedUser();
        if (!user) {
          return response(401, { error: "Authenticated session required." });
        }
        const [matchResult, participantResult, eventResult] = await Promise.all(
          [
            callRead(
              "live_matches",
              `id=eq.${matchId}&select=id,created_by,manager_id,game_mode,status,settings,initial_snapshot,sequence_no`,
            ),
            callRead(
              "live_match_participants",
              `match_id=eq.${matchId}&user_id=eq.${body.user_id}&select=user_id,role,approval_status,joined_at`,
            ),
            callRead(
              "live_match_events",
              `match_id=eq.${matchId}&select=id,sequence_no,actor_id,idempotency_key,event_type,payload,reference_event_id,created_at&order=sequence_no.asc`,
            ),
          ],
        );
        if (matchResult.error || participantResult.error || eventResult.error) {
          return response(502, {
            error: "Could not validate the pending join request.",
          });
        }
        const match = (matchResult.data as MatchRow[] | undefined)?.[0];
        const pending = (participantResult.data as Participant[] | undefined)
          ?.[0];
        if (!match || !pending) {
          return response(404, { error: "Pending player was not found." });
        }
        if (match.manager_id !== user.id) {
          return response(403, {
            error: "Only the match manager can approve joins.",
          });
        }
        const requestedRole = body.role ?? pending.role;
        if (
          requestedRole !== "participant" && requestedRole !== "scorer" &&
          requestedRole !== "viewer"
        ) return response(400, { error: "Invalid approved participant role." });
        if (match.status === "joining") {
          if (pending.approval_status !== "pending") {
            return response(409, { error: "Player is not awaiting approval." });
          }
          const result = await callRpc("approve_live_match_join_with_role", {
            p_match_id: matchId,
            p_user_id: body.user_id,
            p_approve: true,
            p_role: requestedRole,
          });
          return result.error
            ? response(
              result.status >= 400 && result.status < 500 ? result.status : 502,
              {
                error: result.error,
              },
            )
            : response(200, result.data as Json);
        }
        if (match.status !== "live") {
          return response(409, {
            error: "Only an active match can approve a join request.",
          });
        }
        if (requestedRole === "viewer") {
          const result = await callRpc("approve_live_match_join", {
            p_match_id: matchId,
            p_user_id: body.user_id,
            p_approve: true,
          });
          return result.error
            ? response(
              result.status >= 400 && result.status < 500 ? result.status : 502,
              {
                error: result.error,
              },
            )
            : response(200, result.data as Json);
        }
        if (match.game_mode !== "points") {
          return response(409, {
            error:
              "The active game's player slots are fixed at start; late arrivals may join as viewers.",
          });
        }
        if (pending.approval_status !== "pending") {
          return response(409, { error: "Player is not awaiting approval." });
        }
        const idempotencyKey = body.idempotency_key;
        if (!isUuid(idempotencyKey)) {
          return response(400, {
            error:
              "A stable idempotency_key is required for a Points player join.",
          });
        }
        const events = eventResult.data as Json[];
        const existing = events.find((event) =>
          event.actor_id === user.id &&
          event.idempotency_key === idempotencyKey
        );
        if (existing) {
          const payload = isRecord(existing.payload) ? existing.payload : {};
          const stored = isRecord(payload.command) ? payload.command : {};
          const request = isRecord(stored.request) ? stored.request : {};
          if (
            request.playerId !== body.user_id ||
            request.role !== requestedRole
          ) {
            return response(409, {
              error: "Idempotency key belongs to another player join.",
            });
          }
          try {
            await replayCanonicalEventsWithHash(match, events);
          } catch (error) {
            return response(409, {
              error: error instanceof Error
                ? error.message
                : "Match replay failed.",
            });
          }
          return response(200, {
            match_id: matchId,
            sequence_no: existing.sequence_no,
            event_id: existing.id,
            duplicate: true,
          });
        }
        if (!serviceKey) {
          return response(503, {
            error: "Trusted live match service is not configured.",
          });
        }
        let current: Record<string, unknown>;
        try {
          current = await replayCanonicalEventsWithHash(match, events);
        } catch (error) {
          return response(409, {
            error: error instanceof Error
              ? error.message
              : "Match replay failed.",
          });
        }
        const points = current as unknown as PointsMatchState;
        if (!points.ledger.frameBoundary || points.ledger.matchEnded) {
          return response(409, {
            error: "Points players may join only at a live frame boundary.",
          });
        }
        const profileResult = await callServiceRead(
          "profiles",
          new URLSearchParams({
            select: "id,display_name",
            id: `eq.${body.user_id}`,
          }),
        );
        const profile = (profileResult.data as PlayerProfile[] | undefined)
          ?.[0];
        if (profileResult.error || !profile?.display_name?.trim()) {
          return response(409, {
            error: "Could not resolve the joining player's profile.",
          });
        }
        const nowMs = Date.now();
        const rawJoin = {
          type: "join_player",
          player: { id: body.user_id, name: profile.display_name.trim() },
        };
        const reduced = reducePointsMatch(points, rawJoin, {
          nowMs,
          eventId: idempotencyKey,
          replayVerified: true,
        });
        if (!reduced.ok) {
          return response(409, { error: reduced.error });
        }
        const audit = reduced.state.events.at(-1);
        if (!audit || audit.id !== idempotencyKey) {
          return response(409, {
            error: "Points reducer did not record the join.",
          });
        }
        const result = await callServiceRpc("approve_live_points_player_join", {
          p_match_id: matchId,
          p_manager_id: user.id,
          p_player_id: body.user_id,
          p_new_role: requestedRole,
          p_expected_sequence: match.sequence_no,
          p_idempotency_key: idempotencyKey,
          p_command: {
            request: { playerId: body.user_id, role: requestedRole },
            command: audit.action,
          },
          p_audit_event: audit,
        });
        if (result.error) {
          return response(
            result.status >= 400 && result.status < 500 ? result.status : 502,
            {
              error: result.error,
            },
          );
        }
        return response(200, {
          ...(result.data as Json),
          audit,
        });
      }
    }
    if (Object.hasOwn(rpcByAction, action)) {
      const [name, args] = rpcByAction[action as string];
      if (
        (action === "approve_join" || action === "set_role") &&
        !isUuid(body.user_id)
      ) return response(400, { error: "Valid user_id required." });
      if (action === "handover" && !isUuid(body.user_id)) {
        return response(400, { error: "Valid user_id required." });
      }
      const result = await callRpc(name, args);
      return result.error
        ? response(
          result.status >= 400 && result.status < 500 ? result.status : 502,
          { error: result.error },
        )
        : response(200, result.data as Json);
    }
    return response(400, { error: "Unsupported live match action." });
  } catch (error) {
    const message = error instanceof Error
      ? error.message
      : "Live match request failed.";
    return response(400, { error: message });
  }
}

if (import.meta.main) Deno.serve(handleLiveMatchRequest);
