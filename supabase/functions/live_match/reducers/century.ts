/**
 * Trusted server-side reducers for Century and Team Century.
 *
 * A supplied snapshot must be a canonical server snapshot rebuilt from
 * accepted events. Validation checks shape and invariants; it cannot prove a
 * submitted score projection is genuine. Never deserialize `current` from an
 * untrusted client payload.
 */
export type CenturyBall =
  | "yellow"
  | "green"
  | "brown"
  | "blue"
  | "pink"
  | "black"
  | "red";
export type CenturySide = "a" | "b";
export type CenturyMode = "century" | "team_century";
export const CENTURY_BALL_VALUES: Readonly<Record<CenturyBall, number>> = {
  yellow: 2,
  green: 3,
  brown: 4,
  blue: 5,
  pink: 6,
  black: 7,
  red: 10,
};
const COLOURS: readonly CenturyBall[] = [
  "yellow",
  "green",
  "brown",
  "blue",
  "pink",
  "black",
];
const BALLS = Object.keys(CENTURY_BALL_VALUES) as CenturyBall[];

export interface CenturyPlayerSnapshot {
  id: string;
  name: string;
  target: number;
  score: number;
  completed: boolean;
}
export interface TeamCenturyPlayerSnapshot {
  id: string;
  name: string;
  team: CenturySide;
  score: number;
  pots: Partial<Record<CenturyBall, number>>;
  fouls: number;
  deductions: number;
}
export interface CenturyEventRecord {
  id: string;
  index: number;
  type: string;
  actorId: string | null;
  action: Record<string, unknown>;
  details: Record<string, unknown>;
  undoesEventId: string | null;
  snapshotAfter: Record<string, unknown>;
}
interface CenturyCoreData {
  version: 1;
  mode: "century";
  status: "live" | "completed";
  targetMode: "common" | "individual";
  commonTarget: number | null;
  redInPlay: boolean;
  players: CenturyPlayerSnapshot[];
  turnOrder: string[];
  turnIndex: number;
  coloursOnTable: CenturyBall[];
  redOnTable: boolean;
  pendingYellowDecision: boolean;
  pendingYellowActorId: string | null;
  currentVisitPoints: number;
  matchEnded: boolean;
  loserId: string | null;
}
interface TeamCenturyCoreData {
  version: 1;
  mode: "team_century";
  status: "live" | "completed";
  teamAName: string;
  teamBName: string;
  target: number;
  redInPlay: boolean;
  players: TeamCenturyPlayerSnapshot[];
  turnOrder: string[];
  turnIndex: number;
  coloursOnTable: CenturyBall[];
  redOnTable: boolean;
  pendingYellowDecision: boolean;
  pendingYellowActorId: string | null;
  currentVisitPoints: number;
  winner: CenturySide | null;
}
type CenturySetup = CenturyCoreData | TeamCenturyCoreData;
interface CenturyCore extends CenturyCoreData {
  events: CenturyEventRecord[];
  initialSnapshot: CenturySetup;
}
interface TeamCenturyCore extends TeamCenturyCoreData {
  events: CenturyEventRecord[];
  initialSnapshot: CenturySetup;
}
export type CenturySnapshot = CenturyCore | TeamCenturyCore;
export type CenturyCommand =
  | { type: "pot"; ball: CenturyBall }
  | { type: "miss" }
  | { type: "red_miss" }
  | { type: "foul"; ballInvolved?: CenturyBall }
  | { type: "yellow_decision"; respotColours: boolean }
  | { type: "end_match" };
export interface CenturySuccess {
  ok: true;
  snapshot: CenturySnapshot;
  event: {
    id: string;
    index: number;
    type: string;
    actorId: string | null;
    action: Record<string, unknown>;
    details: Record<string, unknown>;
    undoesEventId: string | null;
  };
}
export interface CenturyFailure {
  ok: false;
  error: string;
}
interface CenturyTransitionSuccess {
  ok: true;
  snapshot: CenturySnapshot;
  event: Omit<CenturySuccess["event"], "id" | "index" | "undoesEventId">;
}
type CenturyTransitionResult = CenturyTransitionSuccess | CenturyFailure;
export type CenturyResult = CenturySuccess | CenturyFailure;
export interface CenturyReduceOptions {
  eventId: string;
  /** Must be resolved from trusted server-side authorization. */
  canEndMatch?: boolean;
  /** Must be resolved from trusted server-side authorization. */
  canCorrect?: boolean;
  /** Set only when the trusted caller has already verified the event prefix. */
  replayVerified?: boolean;
}

/** Turn order is supplied by the server (and may be securely randomized there). */
export function createCenturySnapshot(input: {
  players: Array<{ id: string; name: string; target: number }>;
  targetMode: "common" | "individual";
  commonTarget: number | null;
  redInPlay: boolean;
  turnOrder: string[];
}): CenturySnapshot {
  const ids = input.players.map((p) => p.id);
  if (
    input.players.length < 2 || input.players.length > 10 ||
    (input.targetMode !== "common" && input.targetMode !== "individual") ||
    typeof input.redInPlay !== "boolean" ||
    !uniqueRoster(ids, input.turnOrder) ||
    input.players.some((p) =>
      !validText(p.id) || !validText(p.name) || !positiveInt(p.target)
    ) ||
    (input.targetMode === "common" &&
      (!positiveInt(input.commonTarget) ||
        input.players.some((p) => p.target !== input.commonTarget))) ||
    (input.targetMode === "individual" && input.commonTarget !== null)
  ) {
    throw new Error(
      "Century requires 2–10 players, valid targets, and a server-defined turn order.",
    );
  }
  const opening: CenturyCoreData = {
    version: 1,
    mode: "century",
    status: "live",
    targetMode: input.targetMode,
    commonTarget: input.commonTarget,
    redInPlay: input.redInPlay,
    players: input.players.map((p) => ({ ...p, score: 0, completed: false })),
    turnOrder: [...input.turnOrder],
    turnIndex: 0,
    coloursOnTable: [...COLOURS],
    redOnTable: input.redInPlay,
    pendingYellowDecision: false,
    pendingYellowActorId: null,
    currentVisitPoints: 0,
    matchEnded: false,
    loserId: null,
  };
  return { ...opening, events: [], initialSnapshot: clone(opening) };
}

/** Participant input order within each side determines the fixed A1/B1/A2/B2 rotation. */
export function createTeamCenturySnapshot(input: {
  players: Array<{ id: string; name: string; team: CenturySide }>;
  teamAName: string;
  teamBName: string;
  target: number;
  redInPlay: boolean;
}): CenturySnapshot {
  const count = input.players.length;
  const a = input.players.filter((p) => p.team === "a");
  const b = input.players.filter((p) => p.team === "b");
  if (
    ![2, 4, 6, 8].includes(count) || a.length !== b.length || a.length === 0 ||
    input.players.some((p) =>
      !validText(p.id) || !validText(p.name) ||
      (p.team !== "a" && p.team !== "b")
    ) ||
    new Set(input.players.map((p) => p.id)).size !== count ||
    !positiveInt(input.target) ||
    typeof input.redInPlay !== "boolean" ||
    !validText(input.teamAName) || !validText(input.teamBName)
  ) {
    throw new Error(
      "Team Century requires 2, 4, 6, or 8 uniquely assigned players, equal teams, and a valid target.",
    );
  }
  const turnOrder: string[] = [];
  for (let i = 0; i < a.length; i++) turnOrder.push(a[i].id, b[i].id);
  const players: TeamCenturyPlayerSnapshot[] = [
    ...a.map((p) => ({ ...p, score: 0, pots: {}, fouls: 0, deductions: 0 })),
    ...b.map((p) => ({ ...p, score: 0, pots: {}, fouls: 0, deductions: 0 })),
  ];
  const opening: TeamCenturyCoreData = {
    version: 1,
    mode: "team_century",
    status: "live",
    teamAName: input.teamAName.trim(),
    teamBName: input.teamBName.trim(),
    target: input.target,
    redInPlay: input.redInPlay,
    players,
    turnOrder,
    turnIndex: 0,
    coloursOnTable: [...COLOURS],
    redOnTable: input.redInPlay,
    pendingYellowDecision: false,
    pendingYellowActorId: null,
    currentVisitPoints: 0,
    winner: null,
  };
  return { ...opening, events: [], initialSnapshot: clone(opening) };
}

/**
 * actorId is resolved from the authenticated participant server-side.
 * canEndMatch is likewise an authorization result from the server, never a
 * client command flag. Team Century has no manual end command in its engine.
 */
export function reduceCenturyCommand(
  current: CenturySnapshot,
  command: unknown,
  actorId: string,
  options: CenturyReduceOptions,
): CenturyResult {
  return reduceCenturyCommandInternal(
    current,
    command,
    actorId,
    options,
    options.replayVerified !== true,
  );
}

function reduceCenturyCommandInternal(
  current: CenturySnapshot,
  command: unknown,
  actorId: string,
  options: CenturyReduceOptions,
  verifyEventLog: boolean,
): CenturyResult {
  let invalid: string | null;
  try {
    invalid = validateSnapshot(current);
  } catch {
    return reject("Invalid Century snapshot.");
  }
  if (invalid) return reject(invalid);
  if (verifyEventLog) {
    try {
      const rebuilt = replayCenturySnapshot(current);
      if (!sameJson(snapshotProjection(rebuilt), snapshotProjection(current))) {
        return reject(
          "Century current state does not match its event history.",
        );
      }
    } catch {
      return reject("Century event history failed deterministic replay.");
    }
  }
  if (
    !validText(options?.eventId) ||
    current.events.some((event) => event.id === options.eventId)
  ) {
    return reject("This event identifier is invalid or repeated.");
  }
  if (!isRecord(command) || typeof command.type !== "string") {
    return reject("Invalid Century command.");
  }
  const type = command.type;
  const permittedKeys: Record<string, string[]> = {
    pot: ["type", "ball"],
    miss: ["type"],
    red_miss: ["type"],
    foul: ["type", "ballInvolved"],
    yellow_decision: ["type", "respotColours"],
    end_match: ["type"],
    undo: ["type"],
  };
  if (
    !Object.hasOwn(permittedKeys, type) ||
    Object.keys(command).some((key) => !permittedKeys[type].includes(key))
  ) {
    return reject(
      "Unsupported command or client-supplied score/state projection.",
    );
  }
  if (type === "undo") {
    if (Object.keys(command).length !== 1) {
      return reject("Invalid undo command.");
    }
    if (!options.canCorrect) {
      return reject("Only an authorized scorer may correct the match.");
    }
    return undoLatest(current, options.eventId);
  }
  if (
    current.status !== "live" &&
    !(current.pendingYellowDecision && type === "yellow_decision")
  ) {
    return reject("Match is already complete.");
  }
  if (current.pendingYellowDecision && type !== "yellow_decision") {
    return reject("Resolve the yellow respot decision first.");
  }
  if (type === "yellow_decision") {
    if (!current.pendingYellowDecision) {
      return reject("No yellow respot decision is pending.");
    }
    if (typeof command.respotColours !== "boolean") {
      return reject("A respot choice is required.");
    }
    if (actorId !== current.pendingYellowActorId) {
      return reject(
        "Only the player who potted yellow may resolve this choice.",
      );
    }
    const next = clone(current);
    next.coloursOnTable = command.respotColours
      ? [...COLOURS]
      : COLOURS.filter((ball) => ball !== "yellow");
    next.pendingYellowDecision = false;
    next.pendingYellowActorId = null;
    return appendEvent(
      current,
      success(next, actorId, "yellow_respot_decision", command, {
        respotColours: command.respotColours,
        coloursReturned: command.respotColours ? 6 : 0,
      }),
      options.eventId,
    );
  }
  if (current.mode === "century" && type === "end_match") {
    if (!options.canEndMatch) {
      return reject("Only an authorized scorer may end the match manually.");
    }
    if (Object.keys(command).length !== 1) {
      return reject("Invalid end-match command.");
    }
    const next = clone(current);
    next.matchEnded = true;
    next.currentVisitPoints = 0;
    next.status = "completed";
    return appendEvent(
      current,
      success(next, null, "match_ended", command, {
        finalScores: Object.fromEntries(
          next.players.map((p) => [p.id, p.score]),
        ),
      }),
      options.eventId,
    );
  }
  if (type === "end_match") {
    return reject("Team Century does not support a manual end command.");
  }
  const currentPlayerId = current.turnOrder[current.turnIndex];
  if (actorId !== currentPlayerId) {
    return reject(
      "Only the player whose turn is active may submit this action.",
    );
  }
  let reduced: CenturyTransitionResult;
  if (type === "pot") reduced = reducePot(current, command, actorId);
  else if (type === "miss") reduced = reduceMiss(current, actorId);
  else if (type === "red_miss") reduced = reduceRedMiss(current, actorId);
  else if (type === "foul") reduced = reduceFoul(current, command, actorId);
  else return reject("Unsupported Century command.");
  return reduced.ok ? appendEvent(current, reduced, options.eventId) : reduced;
}

/** Rebuilds a canonical projection and verifies every stored audit field. */
export function replayCenturySnapshot(
  source: CenturySnapshot,
  log: CenturyEventRecord[] = source.events,
): CenturySnapshot {
  const setup = source.initialSnapshot;
  if (!validSetup(setup)) throw new Error("Century setup snapshot is invalid.");
  let state = snapshotFromSetup(setup);
  const openingError = validateSnapshot(state);
  if (openingError) throw new Error(openingError);
  const ids = new Set<string>();
  for (let index = 0; index < log.length; index++) {
    const event = log[index];
    if (
      !validEvent(event) || event.index !== index || !validText(event.id) ||
      ids.has(event.id) || !isRecord(event.action) ||
      !isRecord(event.details) || !isRecord(event.snapshotAfter)
    ) {
      throw new Error("Century event ordering, identity, or shape is invalid.");
    }
    ids.add(event.id);
    const actionType = event.action.type;
    let result: CenturyResult;
    if (event.undoesEventId !== null) {
      if (actionType !== "undo") {
        throw new Error("Century undo action does not match its event record.");
      }
      result = reduceCenturyCommandInternal(
        state,
        event.action,
        event.actorId ?? "",
        {
          eventId: event.id,
          canCorrect: true,
        },
        false,
      );
    } else {
      if (actionType === "undo") {
        throw new Error("Century undo event is missing its target.");
      }
      result = reduceCenturyCommandInternal(
        state,
        event.action,
        event.actorId ?? "",
        {
          eventId: event.id,
          canEndMatch: actionType === "end_match",
        },
        false,
      );
    }
    if (!result.ok || !sameJson(result.event, event)) {
      throw new Error(
        `Century event ${event.id} does not replay to its recorded projection.`,
      );
    }
    state = result.snapshot;
  }
  return state;
}

function undoLatest(current: CenturySnapshot, eventId: string): CenturyResult {
  const undoneIds = new Set(
    current.events.flatMap((event) =>
      event.undoesEventId === null ? [] : [event.undoesEventId]
    ),
  );
  const active = current.events.filter((event) =>
    event.undoesEventId === null && !undoneIds.has(event.id)
  );
  const target = active.at(-1);
  if (!target) return reject("There is no action to undo.");
  const remaining = active.filter((event) => event.id !== target.id);
  const projected = projectActiveEvents(current.initialSnapshot, remaining);
  const event: CenturyEventRecord = {
    id: eventId,
    index: current.events.length,
    type: "undo",
    actorId: target.actorId,
    action: { type: "undo" },
    details: { undidType: target.type },
    undoesEventId: target.id,
    snapshotAfter: snapshotProjection(projected),
  };
  const snapshot = {
    ...projected,
    events: [...current.events, event],
    initialSnapshot: clone(current.initialSnapshot),
  } as CenturySnapshot;
  return {
    ok: true,
    snapshot,
    event: {
      ...event,
      id: event.id,
      index: event.index,
      actorId: event.actorId,
    },
  };
}

function projectActiveEvents(
  initial: CenturySetup,
  events: CenturyEventRecord[],
): CenturySnapshot {
  if (!validSetup(initial)) {
    throw new Error("Century setup snapshot is invalid.");
  }
  let state = snapshotFromSetup(initial);
  for (let index = 0; index < events.length; index++) {
    const event = events[index];
    if (!event.action || event.undoesEventId !== null) {
      throw new Error("Invalid active Century event.");
    }
    const result = reduceCenturyCommandInternal(
      state,
      event.action,
      event.actorId ?? "",
      {
        eventId: `projection-${index}-${event.id}`,
        canEndMatch: event.action.type === "end_match",
      },
      false,
    );
    if (!result.ok) {
      throw new Error(
        `Century event ${event.id} cannot be projected: ${result.error}`,
      );
    }
    state = result.snapshot;
  }
  return state;
}

function snapshotFromSetup(setup: CenturySetup): CenturySnapshot {
  const initial = clone(setup);
  return {
    ...initial,
    events: [],
    initialSnapshot: clone(setup),
  } as CenturySnapshot;
}

function appendEvent(
  current: CenturySnapshot,
  transition: CenturyTransitionSuccess,
  eventId: string,
): CenturySuccess {
  const event: CenturyEventRecord = {
    id: eventId,
    index: current.events.length,
    type: transition.event.type,
    actorId: transition.event.actorId,
    action: { ...transition.event.action },
    details: { ...transition.event.details },
    undoesEventId: null,
    snapshotAfter: snapshotProjection(transition.snapshot),
  };
  const snapshot = {
    ...transition.snapshot,
    events: [...current.events, event],
    initialSnapshot: clone(current.initialSnapshot),
  } as CenturySnapshot;
  return { ok: true, snapshot, event };
}

function snapshotProjection(
  snapshot: CenturySnapshot,
): Record<string, unknown> {
  const { events: _events, initialSnapshot: _initial, ...projection } =
    snapshot;
  return projection;
}

function validSetup(value: unknown): value is CenturySetup {
  if (
    !isRecord(value) || value.version !== 1 ||
    (value.mode !== "century" && value.mode !== "team_century")
  ) return false;
  return value.mode === "century"
    ? value.status === "live" && !value.matchEnded && value.loserId === null
    : value.status === "live" && value.winner === null;
}

function validEvent(value: unknown): value is CenturyEventRecord {
  return isRecord(value) && validText(value.id) &&
    Number.isSafeInteger(value.index) &&
    typeof value.type === "string" &&
    (value.actorId === null || validText(value.actorId)) &&
    (value.undoesEventId === null || validText(value.undoesEventId)) &&
    isRecord(value.action) && isRecord(value.details) &&
    isRecord(value.snapshotAfter);
}

function reducePot(
  current: CenturySnapshot,
  command: Record<string, unknown>,
  actorId: string,
): CenturyTransitionResult {
  if (
    typeof command.ball !== "string" ||
    !Object.hasOwn(CENTURY_BALL_VALUES, command.ball)
  ) return reject("Unknown Century ball.");
  const ball = command.ball as CenturyBall;
  if (
    ball === "red"
      ? (!current.redInPlay || !current.redOnTable)
      : !current.coloursOnTable.includes(ball)
  ) return reject("That ball is not on the table.");
  const points = CENTURY_BALL_VALUES[ball];
  let eventType = ball === "yellow" ? "yellow_pot" : "pot";
  let details: Record<string, unknown>;
  let reduced: CenturySnapshot;
  if (current.mode === "century") {
    const next = clone(current);
    const index = next.players.findIndex((p) => p.id === actorId);
    const before = next.players[index];
    const score = before.score + points;
    if (score > before.target) {
      return reject(
        "This pot would exceed the target; record an explicit foul.",
      );
    }
    const completed = score === before.target;
    next.players[index] = { ...before, score, completed };
    const active = next.players.filter((p) => !p.completed);
    const lastPlayerLoses = completed && active.length === 1;
    if (completed) next.turnIndex = nextCenturyTurn(next, next.turnIndex + 1);
    if (ball === "yellow") {
      next.coloursOnTable = next.coloursOnTable.filter((c) => c !== "yellow");
    }
    if (ball === "red") next.redOnTable = false;
    next.pendingYellowDecision = ball === "yellow";
    next.pendingYellowActorId = ball === "yellow" ? actorId : null;
    next.currentVisitPoints = completed || lastPlayerLoses
      ? 0
      : next.currentVisitPoints + points;
    if (lastPlayerLoses) {
      next.matchEnded = true;
      next.loserId = active[0].id;
      next.status = "completed";
      eventType = "target_reached_match_end";
    }
    details = {
      ball,
      points,
      respotOnOriginalSpot: ball !== "red" && ball !== "yellow",
      scoreBefore: before.score,
      scoreAfter: score,
      targetReached: completed,
      automaticMatchEnd: lastPlayerLoses,
      loserId: next.loserId,
      nextPlayerId: completed ? next.turnOrder[next.turnIndex] : null,
    };
    reduced = next;
  } else {
    const next = clone(current);
    const index = next.players.findIndex((p) => p.id === actorId);
    const player = next.players[index];
    const teamScore = next.players.filter((p) => p.team === player.team).reduce(
      (sum, p) => sum + p.score,
      0,
    );
    const afterScore = teamScore + points;
    if (afterScore > next.target) {
      return reject(
        "This pot would exceed the target; record an explicit foul.",
      );
    }
    const pots = { ...player.pots, [ball]: (player.pots[ball] ?? 0) + 1 };
    next.players[index] = { ...player, score: player.score + points, pots };
    const winner = afterScore === next.target;
    if (winner) {
      next.winner = player.team;
      next.status = "completed";
      eventType = "winning_pot";
    }
    if (ball === "yellow") {
      next.coloursOnTable = next.coloursOnTable.filter((c) => c !== "yellow");
    }
    if (ball === "red") next.redOnTable = false;
    next.pendingYellowDecision = ball === "yellow";
    next.pendingYellowActorId = ball === "yellow" ? actorId : null;
    next.currentVisitPoints = winner ? 0 : next.currentVisitPoints + points;
    details = {
      ball,
      points,
      team: player.team,
      teamScoreAfter: afterScore,
      targetReached: winner,
    };
    reduced = next;
  }
  return success(reduced, actorId, eventType, command, details);
}

function reduceMiss(
  current: CenturySnapshot,
  actorId: string,
): CenturyTransitionResult {
  const next = clone(current);
  if (next.mode === "century") {
    next.turnIndex = nextCenturyTurn(next, next.turnIndex + 1);
  } else next.turnIndex = (next.turnIndex + 1) % next.turnOrder.length;
  next.currentVisitPoints = 0;
  return success(
    next,
    actorId,
    "miss",
    { type: "miss" },
    next.mode === "century"
      ? { nextPlayerId: next.turnOrder[next.turnIndex] }
      : {
        team:
          (current.players.find((p) =>
            p.id === actorId
          ) as TeamCenturyPlayerSnapshot)?.team,
        deduction: 0,
      },
  );
}

function reduceRedMiss(
  current: CenturySnapshot,
  actorId: string,
): CenturyTransitionResult {
  if (!current.redInPlay || !current.redOnTable) {
    return reject("There is no red in play to miss.");
  }
  let next: CenturySnapshot;
  let actorScore: number;
  if (current.mode === "century") {
    const state = clone(current) as CenturyCore;
    const index = state.players.findIndex((p) => p.id === actorId);
    const player = state.players[index];
    state.players[index] = {
      ...player,
      score: player.score - CENTURY_BALL_VALUES.red,
    };
    state.turnIndex = nextCenturyTurn(state, state.turnIndex + 1);
    actorScore = state.players[index].score;
    next = state;
  } else {
    const state = clone(current) as TeamCenturyCore;
    const index = state.players.findIndex((p) => p.id === actorId);
    const player = state.players[index];
    state.players[index] = {
      ...player,
      score: player.score - 10,
      deductions: player.deductions + 10,
    };
    state.turnIndex = (state.turnIndex + 1) % state.turnOrder.length;
    actorScore = state.players[index].score;
    next = state;
  }
  next.currentVisitPoints = 0;
  return success(
    next,
    actorId,
    "red_miss",
    { type: "red_miss" },
    next.mode === "century"
      ? {
        penalty: 10,
        scoreAfter: actorScore,
        nextPlayerId: next.turnOrder[next.turnIndex],
      }
      : {
        team:
          (next.players.find((p) =>
            p.id === actorId
          ) as TeamCenturyPlayerSnapshot).team,
        deduction: 10,
      },
  );
}

function reduceFoul(
  current: CenturySnapshot,
  command: Record<string, unknown>,
  actorId: string,
): CenturyTransitionResult {
  let ballInvolved: CenturyBall | null = null;
  if (command.ballInvolved !== undefined && command.ballInvolved !== null) {
    if (
      typeof command.ballInvolved !== "string" ||
      !Object.hasOwn(CENTURY_BALL_VALUES, command.ballInvolved)
    ) return reject("Unknown involved ball.");
    ballInvolved = command.ballInvolved as CenturyBall;
  }
  const penalty = Math.max(
    4,
    ballInvolved === null ? 0 : CENTURY_BALL_VALUES[ballInvolved],
  );
  let next: CenturySnapshot;
  let actorScore: number;
  let team: CenturySide | undefined;
  if (current.mode === "century") {
    const state = clone(current) as CenturyCore;
    const index = state.players.findIndex((p) => p.id === actorId);
    const player = state.players[index];
    state.players[index] = { ...player, score: player.score - penalty };
    state.turnIndex = nextCenturyTurn(state, state.turnIndex + 1);
    actorScore = state.players[index].score;
    next = state;
  } else {
    const state = clone(current) as TeamCenturyCore;
    const index = state.players.findIndex((p) => p.id === actorId);
    const player = state.players[index];
    state.players[index] = {
      ...player,
      score: player.score - penalty,
      fouls: player.fouls + 1,
      deductions: player.deductions + penalty,
    };
    state.turnIndex = (state.turnIndex + 1) % state.turnOrder.length;
    actorScore = state.players[index].score;
    team = state.players[index].team;
    next = state;
  }
  next.currentVisitPoints = 0;
  return success(
    next,
    actorId,
    "foul",
    command,
    next.mode === "century"
      ? {
        ballInvolved,
        penalty,
        scoreAfter: actorScore,
        nextPlayerId: next.turnOrder[next.turnIndex],
      }
      : { team, ballInvolved, penalty },
  );
}

function validateSnapshot(snapshot: CenturySnapshot): string | null {
  if (
    !isRecord(snapshot) || snapshot.version !== 1 ||
    (snapshot.mode !== "century" && snapshot.mode !== "team_century") ||
    (snapshot.status !== "live" && snapshot.status !== "completed")
  ) return "Unsupported Century snapshot.";
  if (
    !Array.isArray(snapshot.players) || !Array.isArray(snapshot.turnOrder) ||
    snapshot.players.some((player) =>
      !isRecord(player) || !validText(player.id)
    ) ||
    !uniqueRoster(snapshot.players.map((p) => p.id), snapshot.turnOrder) ||
    !Number.isInteger(snapshot.turnIndex) || snapshot.turnIndex < 0 ||
    snapshot.turnIndex >= snapshot.turnOrder.length ||
    !Number.isSafeInteger(snapshot.currentVisitPoints) ||
    snapshot.currentVisitPoints < 0
  ) return "Invalid Century roster or turn state.";
  if (
    !validSetup(snapshot.initialSnapshot) ||
    snapshot.initialSnapshot.mode !== snapshot.mode ||
    !Array.isArray(snapshot.events) ||
    snapshot.events.some((event, index) =>
      !validEvent(event) || event.index !== index
    ) ||
    new Set(snapshot.events.map((event) => event.id)).size !==
      snapshot.events.length
  ) {
    return "Invalid Century event log or setup snapshot.";
  }
  const expectedProjection = snapshot.events.length === 0
    ? snapshot.initialSnapshot
    : snapshot.events[snapshot.events.length - 1].snapshotAfter;
  if (!sameJson(snapshotProjection(snapshot), expectedProjection)) {
    return "Century current state does not match its latest event projection.";
  }
  if (
    typeof snapshot.redInPlay !== "boolean" ||
    typeof snapshot.redOnTable !== "boolean" ||
    (!snapshot.redInPlay && snapshot.redOnTable) ||
    !validBallSet(snapshot.coloursOnTable) ||
    typeof snapshot.pendingYellowDecision !== "boolean" ||
    (snapshot.pendingYellowDecision
      ? !snapshot.pendingYellowActorId || !snapshot.players.some((p) =>
        p.id === snapshot.pendingYellowActorId
      ) || snapshot.coloursOnTable.includes("yellow")
      : snapshot.pendingYellowActorId !== null)
  ) return "Invalid Century table state.";
  if (snapshot.mode === "century") {
    if (
      snapshot.players.length < 2 || snapshot.players.length > 10 ||
      (snapshot.targetMode !== "common" &&
        snapshot.targetMode !== "individual") ||
      (snapshot.targetMode === "common"
        ? !positiveInt(snapshot.commonTarget)
        : snapshot.commonTarget !== null) ||
      snapshot.players.some((p) =>
        !validText(p.id) || !validText(p.name) || !positiveInt(p.target) ||
        !Number.isSafeInteger(p.score) || p.score > p.target ||
        p.completed !== (p.score === p.target)
      ) || (snapshot.targetMode === "common" && snapshot.players.some((p) =>
        p.target !== snapshot.commonTarget
      ))
    ) return "Invalid Century player or target state.";
    if (
      snapshot.matchEnded !== (snapshot.status === "completed") ||
      (snapshot.loserId !== null &&
        (!snapshot.matchEnded || !snapshot.players.some((p) =>
          p.id === snapshot.loserId && !p.completed
        ) || snapshot.players.filter((p) =>
              !p.completed
            ).length !== 1))
    ) return "Invalid Century result state.";
    const setup = snapshot.initialSnapshot as Omit<
      CenturyCore,
      "events" | "initialSnapshot"
    >;
    if (
      snapshot.targetMode !== setup.targetMode ||
      snapshot.commonTarget !== setup.commonTarget ||
      snapshot.redInPlay !== setup.redInPlay ||
      !sameJson(snapshot.turnOrder, setup.turnOrder) ||
      !sameJson(
        snapshot.players.map(({ id, name, target }) => ({ id, name, target })),
        setup.players.map(({ id, name, target }) => ({ id, name, target })),
      )
    ) {
      return "Century immutable setup does not match the current match.";
    }
  } else {
    if (
      ![2, 4, 6, 8].includes(snapshot.players.length) ||
      !positiveInt(snapshot.target) || !validText(snapshot.teamAName) ||
      !validText(snapshot.teamBName) ||
      (snapshot.winner !== null && snapshot.winner !== "a" &&
        snapshot.winner !== "b") ||
      (snapshot.winner !== null) !== (snapshot.status === "completed")
    ) return "Invalid Team Century match settings.";
    const players = snapshot.players as TeamCenturyPlayerSnapshot[];
    const a = players.filter((p) => p.team === "a").length;
    const b = players.filter((p) => p.team === "b").length;
    if (
      a === 0 || a !== b ||
      players.some((p) =>
        !validText(p.name) || (p.team !== "a" && p.team !== "b") ||
        !Number.isSafeInteger(p.score) || !nonNegativeInt(p.fouls) ||
        !nonNegativeInt(p.deductions) || !isRecord(p.pots) ||
        Object.entries(p.pots).some(([ball, count]) =>
          !BALLS.includes(ball as CenturyBall) || !nonNegativeInt(count)
        ) || p.score !== Object.entries(p.pots).reduce((sum, [ball, count]) =>
              sum +
              CENTURY_BALL_VALUES[ball as CenturyBall] * (count as number), 0) -
            p.deductions
      )
    ) return "Invalid Team Century player scoring state.";
    if (
      snapshot.turnOrder.some((id, i) =>
        players.find((p) => p.id === id)?.team !== (i % 2 === 0 ? "a" : "b")
      )
    ) return "Team Century rotation must alternate A/B.";
    const scores = { a: 0, b: 0 };
    for (const player of players) scores[player.team] += player.score;
    if (
      scores.a > snapshot.target || scores.b > snapshot.target ||
      (snapshot.winner !== null && scores[snapshot.winner] !== snapshot.target)
    ) return "Team Century target state is inconsistent.";
    const setup = snapshot.initialSnapshot as Omit<
      TeamCenturyCore,
      "events" | "initialSnapshot"
    >;
    if (
      snapshot.target !== setup.target ||
      snapshot.teamAName !== setup.teamAName ||
      snapshot.teamBName !== setup.teamBName ||
      snapshot.redInPlay !== setup.redInPlay ||
      !sameJson(snapshot.turnOrder, setup.turnOrder) ||
      !sameJson(
        snapshot.players.map(({ id, name, team }) => ({ id, name, team })),
        setup.players.map(({ id, name, team }) => ({ id, name, team })),
      )
    ) {
      return "Team Century immutable setup does not match the current match.";
    }
  }
  return null;
}

function nextCenturyTurn(state: CenturyCore, fromIndex: number): number {
  for (let offset = 0; offset < state.turnOrder.length; offset++) {
    const index = (fromIndex + offset) % state.turnOrder.length;
    if (
      !state.players.find((p) => p.id === state.turnOrder[index])?.completed
    ) return index;
  }
  return fromIndex % state.turnOrder.length;
}
function success(
  snapshot: CenturySnapshot,
  actorId: string | null,
  type: string,
  command: Record<string, unknown>,
  details: Record<string, unknown>,
): CenturyTransitionSuccess {
  return {
    ok: true,
    snapshot,
    event: { type, actorId, action: { ...command }, details },
  };
}
function reject(error: string): CenturyFailure {
  return { ok: false, error };
}
function clone<T>(value: T): T {
  return structuredClone(value);
}
function uniqueRoster(ids: string[], order: string[]): boolean {
  return ids.length > 0 && ids.every(validText) &&
    new Set(ids).size === ids.length && Array.isArray(order) &&
    order.length === ids.length && order.every(validText) &&
    new Set(order).size === order.length &&
    ids.every((id) => order.includes(id));
}
function validText(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}
function positiveInt(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) > 0;
}
function nonNegativeInt(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0;
}
function validBallSet(value: unknown): value is CenturyBall[] {
  return Array.isArray(value) &&
    value.every((ball) =>
      typeof ball === "string" && COLOURS.includes(ball as CenturyBall)
    ) && new Set(value).size === value.length;
}
function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}
function sameJson(first: unknown, second: unknown): boolean {
  if (first === second) return true;
  if (Array.isArray(first) && Array.isArray(second)) {
    return first.length === second.length &&
      first.every((value, i) => sameJson(value, second[i]));
  }
  if (isRecord(first) && isRecord(second)) {
    const a = Object.keys(first);
    const b = Object.keys(second);
    return a.length === b.length &&
      a.every((key) =>
        Object.hasOwn(second, key) && sameJson(first[key], second[key])
      );
  }
  return false;
}
