/**
 * Trusted canonical reducer for Standard Snooker and Doubles V1/V2.
 *
 * Snapshots must be reconstructed from accepted server events before use.
 * The reducer verifies the full event log and each derived projection before
 * accepting another action. Authorization values are resolved server-side.
 * Physical ball coordinates and external referee observations are not modeled;
 * the scorer supplies those observations as explicit actions/decisions.
 */
export type SnookerMode =
  | "snooker_standard"
  | "snooker_doubles_v1"
  | "snooker_doubles_v2";
export type Ball =
  | "red"
  | "yellow"
  | "green"
  | "brown"
  | "blue"
  | "pink"
  | "black";
export type PendingDecision =
  | "none"
  | "miss_resolution"
  | "free_ball"
  | "nominate_free_ball"
  | "respotted_striker";
export type PotAnnotation = "intentional" | "fluke";

export interface SnookerTableSnapshot {
  redsRemaining: number;
  nextColour: number;
  coloursPhase: boolean;
  awaitingColour: boolean;
  respottedBlack: boolean;
  blackOnTable: boolean;
  strikerSlot: number;
  visitStarterSlot: number;
  cueBallInHand: boolean;
  touchingBall: Ball | null;
  freeBall: boolean;
  nominatedBall: Ball | null;
  flukeArmed: boolean;
  snookerInPlay: boolean;
}
export interface SnookerFrameSnapshot extends SnookerTableSnapshot {
  breakerSlot: number;
  scores: [number, number];
  contributions: [number, number, number, number];
  currentBreak: number;
  frameHighestBreak: number;
  pending: PendingDecision;
  frameOver: boolean;
  frameWinner: number | null;
  endReason: string | null;
  replaceFrom: SnookerTableSnapshot | null;
  offenderSlot: number | null;
}
export interface SnookerBreakRecord {
  frameNumber: number;
  playerSlot: number;
  points: number;
}
export interface SnookerFrameResult {
  frameNumber: number;
  scores: [number, number];
  winner: number;
  highestBreak: number;
  endReason: string;
  breakerSlot: number;
}
export interface BreakOffRecord {
  frameNumber: number;
  openingEventId: string;
  openingPlayerSlot: number;
}
export interface SnookerEventRecord {
  id: string;
  index: number;
  frameNumber: number;
  type: string;
  actorSlot: number | null;
  action: Record<string, unknown>;
  pointsAwarded: number;
  awardedToSlot: number | null;
  undoesEventId: string | null;
  snapshotAfter: Record<string, unknown>;
}
interface SnookerSetup {
  version: 2;
  mode: SnookerMode;
  bestOf: number;
  playerIds: string[];
  frameNumber: number;
  frameWins: [number, number];
  completedFrames: SnookerFrameResult[];
  breaks: SnookerBreakRecord[];
  highestBreaks: number[];
  contributions: number[];
  lastBreak: number | null;
  lastBreakPlayer: number | null;
  matchOver: boolean;
  quickScoring: boolean;
  status: "live" | "completed";
  matchWinner: number | null;
  breakOffs: BreakOffRecord[];
  frame: SnookerFrameSnapshot;
}
export interface SnookerSnapshot extends SnookerSetup {
  events: SnookerEventRecord[];
  initialSnapshot: SnookerSetup;
}
export interface SnookerReduceOptions {
  eventId: string;
  /** Must be resolved from authenticated server-side scorer permissions. */
  canCorrect?: boolean;
  /** Set only when the trusted caller has already verified the event prefix. */
  replayVerified?: boolean;
  /** Points Mode embeds each frame as an isolated one-frame table. */
  isolatedFrame?: boolean;
}
export interface SnookerSuccess {
  ok: true;
  snapshot: SnookerSnapshot;
  event: SnookerEventRecord;
}
export interface SnookerFailure {
  ok: false;
  error: string;
}
export type SnookerResult = SnookerSuccess | SnookerFailure;
interface TransitionSuccess {
  ok: true;
  snapshot: SnookerSnapshot;
  type: string;
  actorSlot: number | null;
  action: Record<string, unknown>;
}
type TransitionResult = TransitionSuccess | SnookerFailure;

export const BALL_VALUES: Readonly<Record<Ball, number>> = {
  red: 1,
  yellow: 2,
  green: 3,
  brown: 4,
  blue: 5,
  pink: 6,
  black: 7,
};
const CLEARANCE: readonly Ball[] = [
  "yellow",
  "green",
  "brown",
  "blue",
  "pink",
  "black",
];
const FOUL_KINDS = [
  "failedToHitBallOn",
  "inOff",
  "wrongBall",
  "ballNotOnPotted",
  "ballOffTable",
  "cueBallOffTable",
  "pushStroke",
  "doubleHit",
  "jumpShot",
  "feetOffFloor",
  "ballNotAtRest",
  "touchingBall",
  "playedOutOfTurn",
] as const;
const MISS_CHOICES = [
  "opponentPlaysLie",
  "strikerPlaysAgain",
  "replaceAndStrikerPlaysAgain",
] as const;

/** Registered player order is slot order; server chooses the opening breaker. */
export function createOpeningSnapshot(input: {
  mode: SnookerMode;
  bestOf: number;
  playerIds: string[];
  breakerSlot: number;
}): SnookerSnapshot {
  const slots = input.mode === "snooker_standard" ? 2 : 4;
  const validBestOf = input.mode === "snooker_standard"
    ? Number.isSafeInteger(input.bestOf) && input.bestOf > 0 &&
      input.bestOf <= 32767 && input.bestOf % 2 === 1
    : Number.isInteger(input.bestOf) && input.bestOf >= 1 && input.bestOf <= 13;
  if (
    !Array.isArray(input.playerIds) || input.playerIds.length !== slots ||
    input.playerIds.some((id) => !validText(id)) ||
    new Set(input.playerIds).size !== slots
  ) {
    throw new Error(`Mode requires ${slots} unique registered player IDs.`);
  }
  if (!validBestOf) throw new Error("Invalid frame target for this mode.");
  if (
    !Number.isInteger(input.breakerSlot) || input.breakerSlot < 0 ||
    input.breakerSlot >= slots
  ) {
    throw new Error("Invalid breaker slot.");
  }
  const setup: SnookerSetup = {
    version: 2,
    mode: input.mode,
    bestOf: input.bestOf,
    playerIds: [...input.playerIds],
    frameNumber: 1,
    frameWins: [0, 0],
    completedFrames: [],
    breaks: [],
    highestBreaks: Array(slots).fill(0),
    contributions: Array(slots).fill(0),
    lastBreak: null,
    lastBreakPlayer: null,
    matchOver: false,
    quickScoring: false,
    status: "live",
    matchWinner: null,
    breakOffs: [],
    frame: openingFrame(input.breakerSlot),
  };
  return { ...setup, events: [], initialSnapshot: clone(setup) };
}

/**
 * actorSlot is resolved by the server from the authenticated participant or
 * authorized scorer. `eventId` is a stable ID created before persistence.
 */
export function reduceSnookerCommand(
  current: SnookerSnapshot,
  command: unknown,
  actorSlot: number,
  options: SnookerReduceOptions,
): SnookerResult {
  return reduceSnookerInternal(
    current,
    command,
    actorSlot,
    options,
    options.replayVerified !== true,
  );
}

function reduceSnookerInternal(
  current: SnookerSnapshot,
  command: unknown,
  actorSlot: number,
  options: SnookerReduceOptions,
  verifyLog: boolean,
): SnookerResult {
  const invalid = validateSnapshot(
    current,
    verifyLog,
    options.isolatedFrame === true,
  );
  if (invalid) return reject(invalid);
  if (verifyLog) {
    try {
      const rebuilt = replaySnookerSnapshot(
        current,
        current.events,
        options.isolatedFrame === true,
      );
      if (!sameJson(projection(rebuilt), projection(current))) {
        return reject("Snooker state does not match its event history.");
      }
    } catch {
      return reject("Snooker event history failed deterministic replay.");
    }
  }
  if (
    !validText(options?.eventId) ||
    current.events.some((event) => event.id === options.eventId)
  ) {
    return reject("This event identifier is invalid or repeated.");
  }
  const parsed = normalizeCommand(command);
  if (!parsed.ok) return parsed;
  const action = parsed.action;
  if (action.type === "escape_attempt" && action.successful === false) {
    return reject("Record a failed escape through the foul decision.");
  }
  if (action.type === "undo") {
    if (!options.canCorrect) {
      return reject("Only an authorized scorer may undo or correct a match.");
    }
    return undoLatest(current, options.eventId);
  }
  if (current.matchOver && action.type !== "concede_frame") {
    return reject("This match is already complete.");
  }
  if (action.type === "concede_frame") {
    const transition = concede(current, action, actorSlot);
    return transition.ok
      ? appendEvent(current, transition, options.eventId)
      : transition;
  }
  if (action.type === "break_off") {
    const transition = markBreakOff(current, action);
    return transition.ok
      ? appendEvent(current, transition, options.eventId)
      : transition;
  }
  if (actorSlot !== current.frame.strikerSlot) {
    return reject("Only the player at the table may submit this action.");
  }
  if (current.frame.frameOver) return reject("This frame is already complete.");

  const annotated = annotateFluke(current.frame, action);
  const transition = applyAction(current, annotated);
  return transition.ok
    ? appendEvent(current, transition, options.eventId)
    : transition;
}

/** Replays and validates every immutable event, including its score projection. */
export function replaySnookerSnapshot(
  source: SnookerSnapshot,
  log: SnookerEventRecord[] = source.events,
  isolatedFrame = false,
): SnookerSnapshot {
  if (!validSetup(source.initialSnapshot)) {
    throw new Error("Invalid snooker setup snapshot.");
  }
  let state = fromSetup(source.initialSnapshot);
  const openingError = validateSnapshot(state, true, isolatedFrame);
  if (openingError) throw new Error(openingError);
  const seen = new Set<string>();
  const active: SnookerEventRecord[] = [];
  const undone = new Set<string>();
  for (let index = 0; index < log.length; index++) {
    const event = log[index];
    if (!validEvent(event) || event.index !== index || seen.has(event.id)) {
      throw new Error("Snooker event ordering or identity is invalid.");
    }
    seen.add(event.id);
    if (event.undoesEventId !== null) {
      const target = active.find((entry) => entry.id === event.undoesEventId);
      if (
        !target || undone.has(target.id) ||
        target.actorSlot !== event.actorSlot ||
        !sameJson(target.action, event.action) || event.type !== "undo"
      ) {
        throw new Error(
          "Snooker undo record does not identify the latest active action.",
        );
      }
      const latest = active.filter((entry) => !undone.has(entry.id)).at(-1);
      if (latest?.id !== target.id) {
        throw new Error(
          "Snooker undo must target the latest effective action.",
        );
      }
      undone.add(target.id);
      state = replayActive(
        source.initialSnapshot,
        active.filter((entry) => !undone.has(entry.id)),
      );
      if (!sameJson(projection(state), event.snapshotAfter)) {
        throw new Error("Snooker undo snapshot is invalid.");
      }
      state = {
        ...state,
        events: [...log.slice(0, index + 1)],
        initialSnapshot: clone(source.initialSnapshot),
      };
      continue;
    }
    const action = normalizeCommand(event.action);
    if (!action.ok || action.action.type === "undo") {
      throw new Error("Snooker event action is invalid.");
    }
    const actor = event.actorSlot;
    const transition = action.action.type === "break_off"
      ? markBreakOff(state, action.action)
      : actor === null
      ? reject("Snooker event actor is missing.")
      : applyActionForReplay(state, action.action, actor);
    if (!transition.ok) {
      throw new Error(
        `Snooker event ${event.id} cannot be replayed: ${transition.error}`,
      );
    }
    const calculated = scoreDelta(state, transition.snapshot);
    if (
      event.type !== transition.type ||
      !sameJson(event.action, transition.action) ||
      event.actorSlot !== transition.actorSlot ||
      event.pointsAwarded !== calculated.points ||
      event.awardedToSlot !== calculated.slot
    ) {
      throw new Error("Snooker event audit fields do not match the action.");
    }
    const next = {
      ...transition.snapshot,
      events: [...state.events, event],
      initialSnapshot: clone(source.initialSnapshot),
    };
    if (!sameJson(projection(next), event.snapshotAfter)) {
      throw new Error("Snooker event projection is invalid.");
    }
    state = next;
    active.push(event);
  }
  return {
    ...state,
    events: [...log],
    initialSnapshot: clone(source.initialSnapshot),
  };
}

function applyActionForReplay(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
  actorSlot: number,
): TransitionResult {
  if (
    actorSlot !== current.frame.strikerSlot && action.type !== "concede_frame"
  ) return reject("Snooker event actor does not match the striker.");
  if (action.type === "break_off") return markBreakOff(current, action);
  if (action.type === "concede_frame") {
    return concede(current, action, actorSlot);
  }
  return applyAction(current, action);
}

function replayActive(
  initial: SnookerSetup,
  active: SnookerEventRecord[],
): SnookerSnapshot {
  let state = fromSetup(initial);
  for (const event of active) {
    const parsed = normalizeCommand(event.action);
    if (!parsed.ok || parsed.action.type === "undo") {
      throw new Error("Invalid active snooker action.");
    }
    const transition = parsed.action.type === "break_off"
      ? markBreakOff(state, parsed.action)
      : parsed.action.type === "concede_frame"
      ? concede(state, parsed.action, event.actorSlot ?? 0)
      : applyActionForReplay(state, parsed.action, event.actorSlot ?? -1);
    if (!transition.ok) throw new Error(transition.error);
    state = {
      ...transition.snapshot,
      events: [...state.events, event],
      initialSnapshot: clone(initial),
    };
  }
  return state;
}

function applyAction(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const frame = current.frame;
  if (action.type === "set_fluke_marker" || action.type === "fluke_marker") {
    if (frame.frameOver || frame.pending !== "none") {
      return reject(
        "Resolve the current frame decision before marking a fluke.",
      );
    }
    const next = clone(current);
    next.frame.flukeArmed = action.enabled as boolean;
    return transition(next, "fluke_marker", frame.strikerSlot, action);
  }
  if (action.type === "snooker_laid") {
    if (frame.frameOver || frame.pending !== "none" || frame.snookerInPlay) {
      return reject(
        "Resolve the current snooker before recording another one.",
      );
    }
    const ended = endVisit(current, "safety");
    if (!ended.ok) return ended;
    ended.snapshot.frame.snookerInPlay = true;
    return transition(
      ended.snapshot,
      "snooker_laid",
      frame.strikerSlot,
      action,
    );
  }
  if (action.type === "escape_attempt") {
    if (frame.frameOver || frame.pending !== "none" || !frame.snookerInPlay) {
      return reject("There is no active snooker to escape from.");
    }
    if (!(action.successful as boolean)) {
      return reject("A failed escape must use the foul decision flow.");
    }
    const cleared = clone(current);
    cleared.frame.snookerInPlay = false;
    cleared.frame.flukeArmed = false;
    const ended = endVisit(cleared, "safety");
    if (!ended.ok) return ended;
    return transition(
      ended.snapshot,
      "escape_attempt",
      frame.strikerSlot,
      action,
    );
  }
  if (action.type === "concede_frame") {
    return concede(current, action, frame.strikerSlot);
  }
  if (action.type === "quick_scoring_mode") {
    const enabled = action.enabled === true;
    const next = clone(current);
    next.quickScoring = enabled;
    next.frame.flukeArmed = false;
    return transition(next, "quick_scoring_mode", frame.strikerSlot, action);
  }
  if (action.type === "quick_add_points") {
    if (!current.quickScoring) return reject("Enable Quick Scoring first.");
    const side = action.side;
    const points = action.points;
    if (
      !Number.isInteger(side) || (side as number) < 0 || (side as number) > 1 ||
      !Number.isSafeInteger(points) || (points as number) <= 0
    ) {
      return reject("Choose a player or team and enter points above zero.");
    }
    if (frame.frameOver || frame.pending !== "none") {
      return reject("This frame is not accepting Quick Scoring.");
    }
    const next = clone(current);
    next.frame.scores[side as number] += points as number;
    next.frame.flukeArmed = false;
    return transition(next, "quick_add_points", frame.strikerSlot, action);
  }
  if (action.type === "quick_foul") {
    if (!current.quickScoring) return reject("Enable Quick Scoring first.");
    const offender = action.offender_side;
    const points = action.points;
    if (
      !Number.isInteger(offender) || (offender as number) < 0 ||
      (offender as number) > 1 ||
      !Number.isInteger(points) || (points as number) < 4 ||
      (points as number) > 7
    ) {
      return reject("A Quick Scoring foul must be from 4 to 7 points.");
    }
    if (frame.frameOver || frame.pending !== "none") {
      return reject("This frame is not accepting Quick Scoring.");
    }
    const next = clone(current);
    next.frame.scores[1 - (offender as number)] += points as number;
    next.frame.flukeArmed = false;
    return transition(next, "quick_foul", frame.strikerSlot, action);
  }
  if (action.type === "quick_end_frame") {
    if (!current.quickScoring) return reject("Enable Quick Scoring first.");
    const winner = action.winner_side;
    if (
      !Number.isInteger(winner) || (winner as number) < 0 ||
      (winner as number) > 1
    ) {
      return reject("Choose a valid frame winner.");
    }
    if (frame.frameOver || frame.pending !== "none") {
      return reject("This frame cannot be ended right now.");
    }
    const next = clone(current);
    next.frame.currentBreak = 0;
    const completed = completeFrame(
      next,
      winner as number,
      "Quick Scoring result",
    );
    completed.quickScoring = true;
    return transition(completed, "quick_end_frame", frame.strikerSlot, action);
  }
  if (
    frame.flukeArmed && action.type !== "pot" && action.type !== "multiple_reds"
  ) {
    current = clone(current);
    current.frame.flukeArmed = false;
  }
  const actionType = action.type as string;
  if (
    current.frame.pending !== "none" &&
    !resolves(current.frame.pending, actionType)
  ) return reject("Resolve the referee decision before the next shot.");
  if (current.frame.frameOver) return reject("This frame is already complete.");
  switch (action.type) {
    case "pot":
      return pot(current, action);
    case "multiple_reds":
      return multipleReds(current, action);
    case "safety":
      return endVisit(current, "safety");
    case "miss":
      return endVisit(current, "miss");
    case "foul":
    case "foul_and_miss":
      return foul(current, action);
    case "miss_resolution":
      return resolveMiss(current, action);
    case "free_ball_decision":
      return decideFreeBall(current, action);
    case "free_ball_nomination":
      return nominateFreeBall(current, action);
    case "touching_ball": {
      const next = clone(current);
      next.frame.touchingBall = action.ball as Ball;
      return transition(next, "touching_ball", next.frame.strikerSlot, action);
    }
    case "accidental_movement":
      return accidentalMovement(current, action);
    case "stalemate":
      return stalemate(current);
    case "respotted_striker":
      return chooseRespottedStriker(current, action);
    default:
      return reject("Unsupported scoring action.");
  }
}

function pot(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const frame = current.frame;
  const ball = action.ball as Ball;
  if (frame.freeBall) return potFreeBall(current, action);
  if (action.alsoPottedBallOn) {
    return reject("Potting both balls only applies to a free-ball shot.");
  }
  const error = legalPotError(frame, ball);
  if (error) return reject(error);
  const points = BALL_VALUES[ball];
  let next = addPoints(current, frame.strikerSlot, points, true).snapshot;
  next.frame = afterLegalPot(next.frame, ball);
  next.frame.snookerInPlay = false;
  next = maybeFinishAfterPot(next, ball);
  if (
    next.mode === "snooker_doubles_v2" &&
    next.frameNumber === current.frameNumber && !next.matchOver &&
    next.frame.pending === "none"
  ) {
    const potter = current.frame.strikerSlot;
    next = closeBreak(next);
    next.frame.strikerSlot = teammate(potter);
  }
  return transition(next, "pot", frame.strikerSlot, action);
}

function multipleReds(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const frame = current.frame;
  const annotations = action.annotations as PotAnnotation[];
  if (current.mode === "snooker_standard" && frame.pending !== "none") {
    return reject("Resolve the current frame decision first.");
  }
  if (
    frame.freeBall || frame.respottedBlack || frame.coloursPhase ||
    frame.awaitingColour
  ) return reject("Multiple reds can only be recorded when a red is on.");
  if (annotations.length < 2) {
    return reject("Select at least two reds for one shot.");
  }
  if (annotations.length > frame.redsRemaining) {
    return reject("The shot cannot pot more reds than remain.");
  }
  let next =
    addPoints(current, frame.strikerSlot, annotations.length, true).snapshot;
  next.frame.redsRemaining = frame.redsRemaining - annotations.length;
  next.frame.awaitingColour = true;
  next.frame.snookerInPlay = false;
  next.frame.cueBallInHand = false;
  next.frame.touchingBall = null;
  next.frame.flukeArmed = false;
  if (next.mode === "snooker_doubles_v2") {
    next = closeBreak(next);
    next.frame.strikerSlot = teammate(frame.strikerSlot);
  }
  return transition(next, "multiple_reds", frame.strikerSlot, action);
}

function potFreeBall(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const frame = current.frame;
  const nominated = frame.nominatedBall;
  const on = actualBallOn(frame);
  const ball = action.ball as Ball;
  if (nominated === null) return reject("Nominate the free ball first.");
  const pottedNominated = ball === nominated ||
    action.alsoPottedBallOn === true;
  const pottedOn = action.alsoPottedBallOn === true ||
    (on !== null && ball === on && ball !== nominated);
  if (on === null && ball !== nominated) {
    return reject("Pot the nominated free ball.");
  }
  if (!pottedNominated && !pottedOn) {
    return reject(`Pot ${nominated} or the ball on.`);
  }
  const points = on === null ? BALL_VALUES[nominated] : BALL_VALUES[on];
  let next = addPoints(current, frame.strikerSlot, points, true).snapshot;
  next.frame.freeBall = false;
  next.frame.nominatedBall = null;
  next.frame.cueBallInHand = false;
  next.frame.touchingBall = null;
  next.frame.flukeArmed = false;
  next.frame.snookerInPlay = false;
  if (pottedOn && on === "red") {
    next.frame.redsRemaining -= 1;
    next.frame.awaitingColour = true;
  } else if (pottedOn && on !== null && isColour(on) && frame.coloursPhase) {
    next.frame = afterLegalPot(next.frame, on);
  } else if (pottedOn && on !== null && isColour(on) && frame.respottedBlack) {
    next.frame.blackOnTable = false;
  } else if (pottedNominated && on === "red") {
    next.frame.awaitingColour = true;
  } else if (pottedNominated && on === null) {
    next.frame.awaitingColour = false;
    if (next.frame.redsRemaining === 0) {
      next.frame.coloursPhase = true;
      next.frame.nextColour = 0;
    }
  }
  next = maybeFinishAfterPot(next, on ?? nominated);
  if (
    next.mode === "snooker_doubles_v2" &&
    next.frameNumber === current.frameNumber && !next.matchOver &&
    next.frame.pending === "none"
  ) {
    next = closeBreak(next);
    next.frame.strikerSlot = teammate(frame.strikerSlot);
  }
  return transition(next, "pot", frame.strikerSlot, action);
}

function afterLegalPot(
  frame: SnookerFrameSnapshot,
  ball: Ball,
): SnookerFrameSnapshot {
  const next = {
    ...frame,
    cueBallInHand: false,
    touchingBall: null,
    flukeArmed: false,
  };
  if (next.respottedBlack) return { ...next, blackOnTable: false };
  if (next.coloursPhase) {
    if (ball === "black") {
      return { ...next, blackOnTable: false, nextColour: CLEARANCE.length };
    }
    return { ...next, nextColour: next.nextColour + 1 };
  }
  if (ball === "red") {
    return {
      ...next,
      redsRemaining: next.redsRemaining - 1,
      awaitingColour: true,
    };
  }
  const cleared = { ...next, awaitingColour: false };
  return cleared.redsRemaining === 0
    ? { ...cleared, coloursPhase: true, nextColour: 0 }
    : cleared;
}

function maybeFinishAfterPot(
  current: SnookerSnapshot,
  ball: Ball,
): SnookerSnapshot {
  const frame = current.frame;
  const blackFinished = (frame.respottedBlack && !frame.blackOnTable) ||
    (ball === "black" && frame.coloursPhase && !frame.blackOnTable);
  if (!blackFinished) return current;
  if (frame.scores[0] === frame.scores[1]) {
    const next = clone(current);
    next.frame.respottedBlack = true;
    next.frame.coloursPhase = false;
    next.frame.blackOnTable = true;
    next.frame.nextColour = CLEARANCE.length - 1;
    next.frame.cueBallInHand = true;
    next.frame.pending = "respotted_striker";
    return next;
  }
  return completeFrame(
    current,
    frame.scores[0] > frame.scores[1] ? 0 : 1,
    "Black potted",
  );
}

function endVisit(
  current: SnookerSnapshot,
  type: "safety" | "miss",
): TransitionResult {
  const next = closeBreak(current);
  const incoming = next.mode === "snooker_standard"
    ? 1 - next.frame.strikerSlot
    : nextSlot(next.frame.visitStarterSlot);
  next.frame.strikerSlot = incoming;
  next.frame.visitStarterSlot = incoming;
  next.frame.cueBallInHand = false;
  next.frame.touchingBall = null;
  next.frame.freeBall = false;
  next.frame.nominatedBall = null;
  next.frame.flukeArmed = false;
  next.frame.awaitingColour = next.frame.awaitingColour &&
    next.frame.redsRemaining === 0;
  return transition(next, type, current.frame.strikerSlot, { type });
}

function foul(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const kind = action.kind as typeof FOUL_KINDS[number];
  if (action.escapeAttempt === true && !current.frame.snookerInPlay) {
    return reject("A failed escape requires an active snooker.");
  }
  const andMiss = action.andMiss as boolean;
  if (kind === "wrongBall" && action.ballInvolved === null) {
    return reject("Select the ball that was played.");
  }
  if (kind === "playedOutOfTurn" && andMiss) {
    return reject(
      "Foul and a miss does not apply to a shot played out of turn.",
    );
  }
  const before = tableSnapshot(current.frame);
  const striker = current.frame.strikerSlot;
  const outOfTurn = kind === "playedOutOfTurn";
  const offender = outOfTurn
    ? (current.mode === "snooker_standard"
      ? 1 - striker
      : nextSlot(current.frame.visitStarterSlot))
    : striker;
  const receiver = current.mode === "snooker_standard"
    ? 1 - offender
    : outOfTurn
    ? teamOf(striker)
    : 1 - teamOf(offender);
  const involved = [
    ...(action.ballInvolved === null
      ? []
      : [BALL_VALUES[action.ballInvolved as Ball]]),
    ...(action.objectBallsOff as Ball[]).map((ball) => BALL_VALUES[ball]),
    ...(action.ballsPotted as Ball[]).map((ball) => BALL_VALUES[ball]),
  ];
  const calculatedPenalty = foulPenalty(ballOnValue(current.frame), involved);
  if (
    current.mode === "snooker_standard" && action.automaticPenalty !== null &&
    action.automaticPenalty !== calculatedPenalty
  ) {
    return reject(
      "The recorded automatic foul value does not match the incident.",
    );
  }
  const penalty = current.mode === "snooker_standard"
    ? (action.confirmedPenalty as number | null) ?? calculatedPenalty
    : calculatedPenalty;
  if (penalty < 4 || penalty > 7) {
    return reject("A confirmed foul value must be from 4 to 7.");
  }
  let next = addPoints(current, receiver, penalty, false).snapshot;
  next.frame = ballsLeaving(next.frame, [
    ...action.objectBallsOff as Ball[],
    ...action.ballsPotted as Ball[],
  ]);
  const cueOff = action.cueBallOff === true || kind === "inOff" ||
    kind === "cueBallOffTable";
  next.frame.cueBallInHand = false;
  next.frame.touchingBall = null;
  next.frame.freeBall = current.mode === "snooker_standard"
    ? (action.freeBallTaken as boolean | null) ?? andMiss
    : false;
  next.frame.nominatedBall = null;
  next.frame.flukeArmed = false;
  next.frame.offenderSlot = offender;
  if (!outOfTurn) next = closeBreak(next);
  if (blackFoulEndsOrRespots(next.frame, action)) {
    if (next.frame.scores[0] === next.frame.scores[1]) {
      const incoming = current.mode === "snooker_standard"
        ? receiver
        : nextSlot(current.frame.visitStarterSlot);
      next.frame.respottedBlack = true;
      next.frame.coloursPhase = false;
      next.frame.blackOnTable = true;
      next.frame.cueBallInHand = true;
      next.frame.strikerSlot = incoming;
      if (current.mode !== "snooker_standard") {
        next.frame.visitStarterSlot = incoming;
      }
      next.frame.pending = "none";
      return transition(next, "foul", striker, action);
    }
    next.frame.blackOnTable = false;
    next = completeFrame(
      next,
      next.frame.scores[0] > next.frame.scores[1] ? 0 : 1,
      "Foul on the black",
    );
    return transition(next, "foul", striker, action);
  }
  if (andMiss) {
    next.frame.pending = "miss_resolution";
    next.frame.replaceFrom = before;
    next.frame.cueBallInHand = cueOff;
    next.frame.strikerSlot = striker;
    if (current.mode === "snooker_standard") {
      next.frame.freeBall = (action.freeBallTaken as boolean | null) ?? true;
    }
    return transition(next, "foul_and_miss", striker, action);
  }
  if (outOfTurn) {
    next.frame.strikerSlot = striker;
    next.frame.cueBallInHand = cueOff;
    if (current.mode === "snooker_standard") {
      const taken = action.freeBallTaken as boolean | null;
      next.frame.pending = taken === null
        ? "free_ball"
        : taken
        ? "nominate_free_ball"
        : "none";
    } else next.frame.pending = "free_ball";
    return transition(next, "foul", striker, action);
  }
  const incoming = current.mode === "snooker_standard"
    ? receiver
    : nextSlot(current.frame.visitStarterSlot);
  next.frame.strikerSlot = incoming;
  if (current.mode !== "snooker_standard") {
    next.frame.visitStarterSlot = incoming;
  }
  next.frame.cueBallInHand = cueOff;
  if (current.mode === "snooker_standard") {
    const taken = action.freeBallTaken as boolean | null;
    next.frame.pending = taken === null
      ? "free_ball"
      : taken
      ? "nominate_free_ball"
      : "none";
  } else next.frame.pending = "free_ball";
  return transition(next, "foul", striker, action);
}

function resolveMiss(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  if (current.frame.pending !== "miss_resolution") {
    return reject("There is no foul and a miss to resolve.");
  }
  const frame = current.frame;
  const offender = frame.offenderSlot ?? frame.strikerSlot;
  const choice = action.choice as typeof MISS_CHOICES[number];
  const next = clone(current);
  if (choice === "opponentPlaysLie") {
    const incoming = next.mode === "snooker_standard"
      ? 1 - offender
      : nextSlot(frame.visitStarterSlot);
    next.frame.strikerSlot = incoming;
    if (next.mode !== "snooker_standard") {
      next.frame.visitStarterSlot = incoming;
    }
    next.frame.pending = frame.freeBall ? "free_ball" : "none";
    if (next.mode !== "snooker_standard") next.frame.pending = "free_ball";
    next.frame.replaceFrom = null;
    next.frame.freeBall = false;
  } else if (choice === "strikerPlaysAgain") {
    next.frame.strikerSlot = offender;
    next.frame.pending = "none";
    next.frame.replaceFrom = null;
  } else {
    if (frame.replaceFrom === null) {
      return reject("The previous ball positions are not available.");
    }
    restoreTable(next.frame, frame.replaceFrom);
    next.frame.strikerSlot = offender;
    if (next.mode !== "snooker_standard") {
      next.frame.visitStarterSlot = frame.replaceFrom.visitStarterSlot;
    }
    next.frame.freeBall = false;
    next.frame.nominatedBall = null;
    next.frame.pending = "none";
    next.frame.replaceFrom = null;
  }
  return transition(next, "miss_resolution", frame.strikerSlot, action);
}

function decideFreeBall(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  if (current.frame.pending !== "free_ball") {
    return reject("A free ball has not been offered.");
  }
  if (!(action.awarded as boolean)) {
    const next = clone(current);
    next.frame.pending = "none";
    next.frame.freeBall = false;
    return transition(
      next,
      "free_ball_decision",
      current.frame.strikerSlot,
      action,
    );
  }
  if (current.frame.awaitingColour && !current.frame.coloursPhase) {
    return reject(
      "Every colour can be nominated in the normal way, so a free ball is not awarded.",
    );
  }
  const next = clone(current);
  next.frame.pending = "nominate_free_ball";
  return transition(
    next,
    "free_ball_decision",
    current.frame.strikerSlot,
    action,
  );
}

function nominateFreeBall(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  if (current.frame.pending !== "nominate_free_ball") {
    return reject("Nominate a free ball only after the referee awards one.");
  }
  const ball = action.ball as Ball;
  if (!isColour(ball)) return reject("A free ball is a nominated colour.");
  const on = actualBallOn(current.frame);
  if (on !== null && ball === on) {
    return reject(`${ball} is already the ball on.`);
  }
  if (
    current.frame.coloursPhase &&
    CLEARANCE.indexOf(ball) < current.frame.nextColour
  ) return reject(`${ball} is no longer on the table.`);
  const next = clone(current);
  next.frame.pending = "none";
  next.frame.freeBall = true;
  next.frame.nominatedBall = ball;
  return transition(
    next,
    "free_ball_nomination",
    current.frame.strikerSlot,
    action,
  );
}

function accidentalMovement(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  if (!(action.isFoul as boolean)) {
    const next = clone(current);
    next.frame.touchingBall = null;
    return transition(
      next,
      "accidental_movement",
      current.frame.strikerSlot,
      action,
    );
  }
  return foul(
    current,
    normalizeFoulAction("touchingBall", action.ball as Ball | null),
  );
}

function stalemate(current: SnookerSnapshot): TransitionResult {
  const closed = closeBreak(current);
  const breaker = current.frame.breakerSlot;
  const next = clone(closed);
  const frame = openingFrame(breaker);
  frame.scores = [...current.frame.scores];
  frame.contributions = [...current.frame.contributions];
  frame.frameHighestBreak = current.frame.frameHighestBreak;
  next.frame = frame;
  return transition(next, "stalemate", current.frame.strikerSlot, {
    type: "stalemate",
  });
}

function chooseRespottedStriker(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  if (current.frame.pending !== "respotted_striker") {
    return reject("The re-spotted black striker has not been offered.");
  }
  const slot = action.slot as number;
  const count = current.mode === "snooker_standard" ? 2 : 4;
  if (!Number.isInteger(slot) || slot < 0 || slot >= count) {
    return reject(`Choose one of the ${count} players.`);
  }
  let next = clone(current);
  if (slot !== current.frame.strikerSlot) next = closeBreak(next);
  next.frame.strikerSlot = slot;
  if (next.mode !== "snooker_standard") next.frame.visitStarterSlot = slot;
  next.frame.pending = "none";
  next.frame.cueBallInHand = true;
  return transition(
    next,
    "respotted_striker",
    current.frame.strikerSlot,
    action,
  );
}

function concede(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
  actorSlot: number,
): TransitionResult {
  if (current.matchOver) return reject("This match is already complete.");
  const slot = action.slot === null
    ? (current.mode === "snooker_standard"
      ? current.frame.strikerSlot
      : teamOf(current.frame.strikerSlot))
    : action.slot as number;
  const max = current.mode === "snooker_standard" ? 1 : 1;
  if (!Number.isInteger(slot) || slot < 0 || slot > max) {
    return reject(
      current.mode === "snooker_standard"
        ? "Choose the player who is conceding."
        : "Choose the team that is conceding.",
    );
  }
  return transition(
    completeFrame(current, 1 - slot, "Frame conceded"),
    "concede_frame",
    actorSlot,
    action,
  );
}

function markBreakOff(
  current: SnookerSnapshot,
  action: Record<string, unknown>,
): TransitionResult {
  const openingEventId = action.openingEventId as string;
  const active = effectiveEvents(current.events);
  if (current.breakOffs.some((mark) => mark.frameNumber === 1)) {
    return reject("The opening break-off is already marked.");
  }
  const shots = active.filter((event) => isPhysicalShot(event.action));
  if (
    shots.length !== 1 || shots[0].id !== openingEventId ||
    shots[0].actorSlot === null
  ) {
    return reject(
      "Break-off can only mark the opening player's first physical shot.",
    );
  }
  const next = clone(current);
  next.breakOffs.push({
    frameNumber: 1,
    openingEventId,
    openingPlayerSlot: shots[0].actorSlot,
  });
  return transition(next, "break_off", shots[0].actorSlot, action);
}

function effectiveEvents(events: SnookerEventRecord[]): SnookerEventRecord[] {
  const undone = new Set(
    events.flatMap((event) =>
      event.undoesEventId === null ? [] : [event.undoesEventId]
    ),
  );
  return events.filter((event) =>
    event.undoesEventId === null && !undone.has(event.id)
  );
}

function isPhysicalShot(action: Record<string, unknown>): boolean {
  return [
    "pot",
    "multiple_reds",
    "safety",
    "miss",
    "foul",
    "foul_and_miss",
    "accidental_movement",
  ].includes(action.type as string);
}

function legalPotError(frame: SnookerFrameSnapshot, ball: Ball): string | null {
  if (frame.respottedBlack) {
    return ball === "black" ? null : "Only the re-spotted black is on.";
  }
  if (frame.coloursPhase) {
    return ball === CLEARANCE[frame.nextColour]
      ? null
      : `The ball on is ${CLEARANCE[frame.nextColour]}.`;
  }
  if (frame.awaitingColour) return isColour(ball) ? null : "A colour is on.";
  if (ball !== "red") return "A red is on.";
  if (frame.redsRemaining === 0) return "There are no reds left.";
  return null;
}

function actualBallOn(frame: SnookerFrameSnapshot): Ball | null {
  if (frame.respottedBlack) return "black";
  if (frame.coloursPhase) return CLEARANCE[frame.nextColour] ?? null;
  if (frame.awaitingColour) return null;
  return "red";
}

function ballOnValue(frame: SnookerFrameSnapshot): number {
  const on = actualBallOn(frame);
  return on === null ? 4 : BALL_VALUES[on];
}

function foulPenalty(ballOn: number, involved: number[]): number {
  const penalty = Math.max(4, ballOn, ...involved);
  return Math.min(penalty, 7);
}

function ballsLeaving(
  frame: SnookerFrameSnapshot,
  balls: Ball[],
): SnookerFrameSnapshot {
  let reds = frame.redsRemaining;
  for (const ball of balls) if (ball === "red" && reds > 0) reds--;
  const next = { ...frame, redsRemaining: reds };
  if (
    !next.coloursPhase && !next.respottedBlack && !next.awaitingColour &&
    reds === 0
  ) {
    next.coloursPhase = true;
    next.nextColour = 0;
  }
  return next;
}

function blackFoulEndsOrRespots(
  frame: SnookerFrameSnapshot,
  action: Record<string, unknown>,
): boolean {
  const blackPotted = (action.ballsPotted as Ball[]).includes("black") ||
    (action.objectBallsOff as Ball[]).includes("black");
  if (!blackPotted) return false;
  return frame.respottedBlack ||
    (frame.coloursPhase && frame.nextColour < CLEARANCE.length &&
      CLEARANCE[frame.nextColour] === "black");
}

function resolves(pending: PendingDecision, type: string): boolean {
  return pending === "miss_resolution"
    ? type === "miss_resolution"
    : pending === "free_ball"
    ? type === "free_ball_decision"
    : pending === "nominate_free_ball"
    ? type === "free_ball_nomination"
    : pending === "respotted_striker"
    ? type === "respotted_striker"
    : false;
}

function addPoints(
  current: SnookerSnapshot,
  recipient: number,
  points: number,
  countsAsBreak: boolean,
): { snapshot: SnookerSnapshot } {
  const next = clone(current);
  const frame = next.frame;
  const teamMode = next.mode !== "snooker_standard";
  // `recipient` is the acting player slot for pots, but a team slot for
  // fouls. Normalize only the score destination; individual contributions
  // and break attribution still belong to the player slot at the table.
  const scoreRecipient = teamMode ? teamOf(recipient) : recipient;
  frame.scores[scoreRecipient] += points;
  const currentBreak = countsAsBreak &&
      scoreRecipient ===
        (teamMode ? teamOf(frame.strikerSlot) : frame.strikerSlot)
    ? frame.currentBreak + points
    : frame.currentBreak;
  if (teamMode && countsAsBreak) {
    frame.contributions[frame.strikerSlot] += points;
    next.contributions[frame.strikerSlot] += points;
  }
  frame.currentBreak = currentBreak;
  frame.frameHighestBreak = Math.max(frame.frameHighestBreak, currentBreak);
  if (currentBreak > next.highestBreaks[frame.strikerSlot]) {
    next.highestBreaks[frame.strikerSlot] = currentBreak;
  }
  return { snapshot: next };
}

function closeBreak(current: SnookerSnapshot): SnookerSnapshot {
  if (current.frame.currentBreak <= 0) {
    return {
      ...clone(current),
      frame: { ...clone(current.frame), currentBreak: 0 },
    };
  }
  const next = clone(current);
  const points = next.frame.currentBreak;
  const slot = next.frame.strikerSlot;
  next.breaks.push({ frameNumber: next.frameNumber, playerSlot: slot, points });
  next.lastBreak = points;
  next.lastBreakPlayer = slot;
  next.frame.frameHighestBreak = Math.max(next.frame.frameHighestBreak, points);
  next.highestBreaks[slot] = Math.max(next.highestBreaks[slot], points);
  next.frame.currentBreak = 0;
  return next;
}

function completeFrame(
  current: SnookerSnapshot,
  winner: number,
  reason: string,
): SnookerSnapshot {
  const closed = closeBreak(current);
  const finished = clone(closed.frame);
  finished.frameOver = true;
  finished.frameWinner = winner;
  finished.endReason = reason;
  finished.pending = "none";
  finished.currentBreak = 0;
  const result: SnookerFrameResult = {
    frameNumber: closed.frameNumber,
    scores: [...finished.scores],
    winner,
    highestBreak: finished.frameHighestBreak,
    endReason: reason,
    breakerSlot: finished.breakerSlot,
  };
  closed.completedFrames.push(result);
  closed.frameWins[winner]++;
  closed.frame = finished;
  if (closed.frameWins[winner] >= Math.floor(closed.bestOf / 2) + 1) {
    closed.matchOver = true;
    closed.status = "completed";
    closed.matchWinner = winner;
    return closed;
  }
  const loser = 1 - winner;
  const breaker = closed.mode === "snooker_standard"
    ? 1 - finished.breakerSlot
    : nextOnTeam(finished.breakerSlot, loser);
  closed.frameNumber++;
  closed.status = "live";
  closed.frame = openingFrame(breaker);
  return closed;
}

function openingFrame(breaker: number): SnookerFrameSnapshot {
  return {
    redsRemaining: 15,
    nextColour: 0,
    coloursPhase: false,
    awaitingColour: false,
    respottedBlack: false,
    blackOnTable: true,
    strikerSlot: breaker,
    visitStarterSlot: breaker,
    breakerSlot: breaker,
    scores: [0, 0],
    contributions: [0, 0, 0, 0],
    currentBreak: 0,
    frameHighestBreak: 0,
    cueBallInHand: true,
    touchingBall: null,
    freeBall: false,
    nominatedBall: null,
    flukeArmed: false,
    snookerInPlay: false,
    pending: "none",
    frameOver: false,
    frameWinner: null,
    endReason: null,
    replaceFrom: null,
    offenderSlot: null,
  };
}

function transition(
  snapshot: SnookerSnapshot,
  type: string,
  actorSlot: number | null,
  action: Record<string, unknown>,
): TransitionSuccess {
  return { ok: true, snapshot, type, actorSlot, action: { ...action } };
}

function appendEvent(
  current: SnookerSnapshot,
  value: TransitionSuccess,
  eventId: string,
): SnookerSuccess {
  const points = scoreDelta(current, value.snapshot);
  const event: SnookerEventRecord = {
    id: eventId,
    index: current.events.length,
    frameNumber: current.frameNumber,
    type: value.type,
    actorSlot: value.actorSlot,
    action: { ...value.action },
    pointsAwarded: points.points,
    awardedToSlot: points.slot,
    undoesEventId: null,
    snapshotAfter: projection(value.snapshot),
  };
  const snapshot = {
    ...value.snapshot,
    events: [...current.events, event],
    initialSnapshot: clone(current.initialSnapshot),
  };
  return { ok: true, snapshot, event };
}

function scoreDelta(
  before: SnookerSnapshot,
  after: SnookerSnapshot,
): { points: number; slot: number | null } {
  const sameFrame = before.frameNumber === after.frameNumber &&
    !after.matchOver;
  const scoresBefore = before.frame.scores;
  const scoresAfter = sameFrame
    ? after.frame.scores
    : after.completedFrames.at(-1)?.scores ?? after.frame.scores;
  const changes = [
    scoresAfter[0] - scoresBefore[0],
    scoresAfter[1] - scoresBefore[1],
  ];
  if (changes[0] > 0 && changes[1] === 0) {
    return { points: changes[0], slot: 0 };
  }
  if (changes[1] > 0 && changes[0] === 0) {
    return { points: changes[1], slot: 1 };
  }
  return {
    points: Math.max(0, changes[0]) + Math.max(0, changes[1]),
    slot: null,
  };
}

function undoLatest(current: SnookerSnapshot, eventId: string): SnookerResult {
  const active = effectiveEvents(current.events);
  const target = active.at(-1);
  if (!target) return reject("There is nothing to undo.");
  const kept = active.filter((event) => event.id !== target.id);
  const state = replayActive(current.initialSnapshot, kept);
  const event: SnookerEventRecord = {
    id: eventId,
    index: current.events.length,
    frameNumber: target.frameNumber,
    type: "undo",
    actorSlot: target.actorSlot,
    action: { ...target.action },
    pointsAwarded: 0,
    awardedToSlot: null,
    undoesEventId: target.id,
    snapshotAfter: projection(state),
  };
  const snapshot = {
    ...state,
    events: [...current.events, event],
    initialSnapshot: clone(current.initialSnapshot),
  };
  return { ok: true, snapshot, event };
}

function normalizeCommand(
  raw: unknown,
): { ok: true; action: Record<string, unknown> } | SnookerFailure {
  if (!isRecord(raw) || typeof raw.type !== "string") {
    return reject("Invalid scoring command.");
  }
  const aliases: Record<string, string> = {
    also_potted_ball_on: "alsoPottedBallOn",
    is_fluke: "isFluke",
    opening_event_id: "openingEventId",
    table_state: "tableState",
    reds_remaining: "redsRemaining",
    next_colour_index: "nextColourIndex",
    ball_involved: "ballInvolved",
    cue_ball_off: "cueBallOff",
    object_balls_off: "objectBallsOff",
    balls_potted: "ballsPotted",
    and_miss: "andMiss",
    automatic_penalty: "automaticPenalty",
    confirmed_penalty: "confirmedPenalty",
    free_ball_taken: "freeBallTaken",
    escape_attempt: "escapeAttempt",
    is_foul: "isFoul",
  };
  const canonical: Record<string, unknown> = {};
  for (const [key, item] of Object.entries(raw)) {
    const mapped = aliases[key] ?? key;
    if (Object.hasOwn(canonical, mapped)) {
      return reject("Duplicate action fields are not allowed.");
    }
    canonical[mapped] = item;
  }
  const value: Record<string, unknown> = canonical;
  const type = value.type as string;
  const keys: Record<string, string[]> = {
    pot: ["type", "ball", "alsoPottedBallOn", "isFluke"],
    multiple_reds: ["type", "annotations"],
    fluke_marker: ["type", "enabled"],
    set_fluke_marker: ["type", "enabled"],
    break_off: ["type", "openingEventId"],
    snooker_laid: ["type"],
    escape_attempt: ["type", "successful"],
    quick_scoring_mode: ["type", "enabled"],
    quick_add_points: ["type", "side", "points"],
    quick_foul: ["type", "offender_side", "points"],
    quick_end_frame: ["type", "winner_side"],
    safety: ["type"],
    miss: ["type"],
    foul: [
      "type",
      "kind",
      "ballInvolved",
      "cueBallOff",
      "objectBallsOff",
      "ballsPotted",
      "andMiss",
      "automaticPenalty",
      "confirmedPenalty",
      "freeBallTaken",
      "escapeAttempt",
    ],
    foul_and_miss: [
      "type",
      "kind",
      "ballInvolved",
      "cueBallOff",
      "objectBallsOff",
      "ballsPotted",
      "andMiss",
      "automaticPenalty",
      "confirmedPenalty",
      "freeBallTaken",
      "escapeAttempt",
    ],
    miss_resolution: ["type", "choice"],
    free_ball_decision: ["type", "awarded"],
    free_ball_nomination: ["type", "ball"],
    touching_ball: ["type", "ball"],
    accidental_movement: ["type", "isFoul", "ball"],
    stalemate: ["type"],
    concede_frame: ["type", "slot"],
    respotted_striker: ["type", "slot"],
    undo: ["type"],
  };
  if (
    !Object.hasOwn(keys, type) ||
    Object.keys(value).some((key) => !keys[type].includes(key))
  ) {
    return reject(
      "Unsupported action or client-supplied score/state projection.",
    );
  }
  const ball = (v: unknown) =>
    typeof v === "string" && Object.hasOwn(BALL_VALUES, v);
  if (
    type === "pot" || type === "free_ball_nomination" ||
    type === "touching_ball"
  ) {
    if (!ball(value.ball)) return reject("Unknown ball.");
  }
  if (
    type === "pot" &&
    (typeof value.alsoPottedBallOn !== "boolean" &&
        value.alsoPottedBallOn !== undefined ||
      typeof value.isFluke !== "boolean" && value.isFluke !== undefined)
  ) return reject("Invalid pot options.");
  if (type === "multiple_reds") {
    if (
      !Array.isArray(value.annotations) ||
      value.annotations.some((a) => a !== "intentional" && a !== "fluke")
    ) return reject("Invalid multiple-red annotations.");
  }
  if (
    (type === "fluke_marker" || type === "set_fluke_marker") &&
    typeof value.enabled !== "boolean"
  ) return reject("Invalid fluke marker action.");
  if (type === "quick_scoring_mode" && typeof value.enabled !== "boolean") {
    return reject("Invalid Quick Scoring mode.");
  }
  if (
    type === "quick_add_points" &&
    (!Number.isInteger(value.side) || (value.side as number) < 0 ||
      (value.side as number) > 1 || !Number.isSafeInteger(value.points) ||
      (value.points as number) <= 0)
  ) {
    return reject("Invalid Quick Scoring points entry.");
  }
  if (
    type === "quick_foul" &&
    (!Number.isInteger(value.offender_side) ||
      (value.offender_side as number) < 0 ||
      (value.offender_side as number) > 1 ||
      !Number.isInteger(value.points) || (value.points as number) < 4 ||
      (value.points as number) > 7)
  ) {
    return reject("Invalid Quick Scoring foul.");
  }
  if (
    type === "quick_end_frame" &&
    (!Number.isInteger(value.winner_side) ||
      (value.winner_side as number) < 0 ||
      (value.winner_side as number) > 1)
  ) {
    return reject("Invalid Quick Scoring frame winner.");
  }
  if (type === "break_off" && !validText(value.openingEventId)) {
    return reject("Invalid opening-shot event reference.");
  }
  if (type === "escape_attempt" && typeof value.successful !== "boolean") {
    return reject("Invalid escape result.");
  }
  if (type === "foul" || type === "foul_and_miss") {
    if (!FOUL_KINDS.includes(value.kind as typeof FOUL_KINDS[number])) {
      return reject("Unknown foul kind.");
    }
    for (const key of ["ballInvolved"]) {
      if (value[key] != null && !ball(value[key])) {
        return reject("Unknown involved ball.");
      }
    }
    for (const key of ["objectBallsOff", "ballsPotted"]) {
      if (
        value[key] !== undefined &&
        (!Array.isArray(value[key]) || value[key].some((b) => !ball(b)))
      ) return reject("Unknown potted or off-table ball.");
    }
    for (const key of ["cueBallOff", "andMiss"]) {
      if (value[key] !== undefined && typeof value[key] !== "boolean") {
        return reject("Invalid foul detail.");
      }
    }
    if (
      value.escapeAttempt !== undefined &&
      typeof value.escapeAttempt !== "boolean"
    ) return reject("Invalid escape attempt detail.");
    for (const key of ["automaticPenalty", "confirmedPenalty"]) {
      if (value[key] != null && !Number.isInteger(value[key])) {
        return reject("Invalid foul penalty.");
      }
    }
    if (
      value.freeBallTaken != null && typeof value.freeBallTaken !== "boolean"
    ) return reject("Invalid free-ball choice.");
  }
  if (
    type === "miss_resolution" &&
    !MISS_CHOICES.includes(value.choice as typeof MISS_CHOICES[number])
  ) return reject("Invalid foul-and-miss resolution.");
  if (type === "free_ball_decision" && typeof value.awarded !== "boolean") {
    return reject("Invalid free-ball decision.");
  }
  if (
    type === "accidental_movement" &&
    (typeof value.isFoul !== "boolean" ||
      (value.ball != null && !ball(value.ball)))
  ) return reject("Invalid accidental-movement details.");
  for (const key of ["slot"]) {
    if (
      (type === "concede_frame" || type === "respotted_striker") &&
      value[key] != null && !Number.isInteger(value[key])
    ) return reject("Invalid player slot.");
  }
  if (type === "respotted_striker" && !Number.isInteger(value.slot)) {
    return reject("Choose a player for the respotted black.");
  }
  if (type === "foul_and_miss") value.andMiss = true;
  if (type === "foul" && value.andMiss === true) value.type = "foul_and_miss";
  if (type === "pot") {
    value.alsoPottedBallOn ??= false;
    value.isFluke ??= false;
  }
  if (type === "foul" || type === "foul_and_miss") {
    value.ballInvolved ??= null;
    value.cueBallOff ??= false;
    value.objectBallsOff ??= [];
    value.ballsPotted ??= [];
    value.andMiss ??= false;
    value.automaticPenalty ??= null;
    value.confirmedPenalty ??= null;
    value.freeBallTaken ??= null;
  }
  if (type === "concede_frame") value.slot ??= null;
  return { ok: true, action: { ...value } };
}

function annotateFluke(
  frame: SnookerFrameSnapshot,
  action: Record<string, unknown>,
): Record<string, unknown> {
  if (!frame.flukeArmed) return action;
  if (action.type === "pot") return { ...action, isFluke: true };
  if (action.type === "multiple_reds") {
    const annotations = action.annotations as PotAnnotation[];
    if (annotations.includes("fluke")) return action;
    return { ...action, annotations: ["fluke", ...annotations.slice(1)] };
  }
  return action;
}

function normalizeFoulAction(
  kind: string,
  ball: Ball | null,
): Record<string, unknown> {
  return {
    type: "foul",
    kind,
    ballInvolved: ball,
    cueBallOff: false,
    objectBallsOff: [],
    ballsPotted: [],
    andMiss: false,
    automaticPenalty: null,
    confirmedPenalty: null,
    freeBallTaken: null,
  };
}

function validateSnapshot(
  value: unknown,
  verifyEventHistory = true,
  isolatedFrame = false,
): string | null {
  if (
    !isRecord(value) || value.version !== 2 ||
    !["snooker_standard", "snooker_doubles_v1", "snooker_doubles_v2"].includes(
      value.mode as string,
    )
  ) return "Unsupported snooker snapshot.";
  const s = value as unknown as SnookerSnapshot;
  const slots = s.mode === "snooker_standard" ? 2 : 4;
  if (
    !Array.isArray(s.playerIds) || s.playerIds.length !== slots ||
    s.playerIds.some((p) => !validText(p)) ||
    new Set(s.playerIds).size !== slots
  ) return "Invalid registered roster.";
  if (
    !validBestOf(s.mode, s.bestOf) || !Number.isInteger(s.frameNumber) ||
    s.frameNumber < 1 || !Array.isArray(s.frameWins) ||
    s.frameWins.length !== 2 || s.frameWins.some((v) => !nonNegativeInt(v))
  ) return "Invalid match settings or frame score.";
  const latestEvent = Array.isArray(s.events) ? s.events.at(-1) : undefined;
  if (
    !Array.isArray(s.events) ||
    !validSetup(s.initialSnapshot) || s.initialSnapshot.mode !== s.mode ||
    (verifyEventHistory
      ? s.events.some((e, i) => !validEvent(e) || e.index !== i) ||
        new Set(s.events.map((e) => e.id)).size !== s.events.length
      : latestEvent !== undefined &&
        (!validEvent(latestEvent) || latestEvent.index !== s.events.length - 1))
  ) return "Invalid event history or initial snapshot.";
  const expected = s.events.length
    ? s.events[s.events.length - 1].snapshotAfter
    : s.initialSnapshot;
  if (!sameJson(projection(s), expected)) {
    return "Current snooker state does not match its latest event.";
  }
  const f = s.frame;
  if (
    !isRecord(f) || !nonNegativeInt(f.redsRemaining) || f.redsRemaining > 15 ||
    !Number.isInteger(f.nextColour) || f.nextColour < 0 ||
    f.nextColour > CLEARANCE.length || !validSlot(f.strikerSlot, slots) ||
    !validSlot(f.visitStarterSlot, slots) || !validSlot(f.breakerSlot, slots)
  ) return "Invalid frame table/turn state.";
  if (
    !Array.isArray(f.scores) || f.scores.length !== 2 ||
    f.scores.some((v) => !nonNegativeInt(v)) ||
    !Array.isArray(f.contributions) || f.contributions.length !== 4 ||
    f.contributions.some((v) => !nonNegativeInt(v)) ||
    !nonNegativeInt(f.currentBreak) || !nonNegativeInt(f.frameHighestBreak) ||
    f.currentBreak > f.frameHighestBreak
  ) return "Invalid score or break projection.";
  if (
    f.coloursPhase && (f.redsRemaining !== 0 || f.awaitingColour) ||
    f.respottedBlack && (!f.blackOnTable || f.coloursPhase) ||
    f.pending === "respotted_striker" && !f.respottedBlack ||
    f.awaitingColour && f.redsRemaining === 0 && f.coloursPhase
  ) return "Inconsistent ball-on state.";
  if (
    f.freeBall !== (f.nominatedBall !== null) && f.pending !== "free_ball" &&
    f.pending !== "nominate_free_ball" &&
    f.pending !== "miss_resolution"
  ) return "Invalid free-ball nomination state.";
  if (
    f.pending === "miss_resolution" &&
    (!f.replaceFrom || f.offenderSlot === null)
  ) return "Foul-and-miss requires the prior table state and offender.";
  if (f.replaceFrom !== null && !validTableSnapshot(f.replaceFrom, slots)) {
    return "Invalid replace-position snapshot.";
  }
  if (
    s.mode === "snooker_standard" &&
    (f.contributions.some((v) => v !== 0) ||
      s.contributions.some((v) => v !== 0))
  ) return "Standard Snooker has no Doubles contributions.";
  if (
    s.mode !== "snooker_standard" &&
    (f.scores[0] < f.contributions[0] + f.contributions[2] ||
      f.scores[1] < f.contributions[1] + f.contributions[3])
  ) return "Doubles scores cannot be below attributed pots.";
  if (s.status !== (s.matchOver ? "completed" : "live")) {
    return "Match status does not match completion state.";
  }
  if (
    s.matchOver !== (s.matchWinner !== null) ||
    s.matchOver && (!f.frameOver || f.frameWinner !== s.matchWinner)
  ) return "Invalid completed match result.";
  if (
    s.completedFrames.length !==
      (isolatedFrame ? 0 : s.frameNumber - (s.matchOver ? 0 : 1)) ||
    s.completedFrames.some((r, i) =>
      r.frameNumber !== i + 1 || !validSlot(r.winner, 2) ||
      !r.scores.every(nonNegativeInt)
    )
  ) return "Invalid frame history.";
  return null;
}

function validSetup(value: unknown): value is SnookerSetup {
  if (
    !isRecord(value) || value.version !== 2 ||
    !["snooker_standard", "snooker_doubles_v1", "snooker_doubles_v2"].includes(
      value.mode as string,
    )
  ) return false;
  const frameWins = value.frameWins as [unknown, unknown] | undefined;
  // Points Mode creates a fresh canonical snooker table at each frame
  // boundary. Its embedded opening snapshot therefore carries that frame's
  // number, while the independent match-level frame wins remain zero.
  return typeof value.frameNumber === "number" &&
    Number.isInteger(value.frameNumber) && value.frameNumber >= 1 &&
    !value.matchOver &&
    value.status === "live" &&
    frameWins?.[0] === 0 && frameWins?.[1] === 0 &&
    value.events === undefined;
}
function validEvent(value: unknown): value is SnookerEventRecord {
  return isRecord(value) && validText(value.id) &&
    nonNegativeInt(value.index) && nonNegativeInt(value.frameNumber) &&
    typeof value.type === "string" &&
    (value.actorSlot === null || Number.isInteger(value.actorSlot)) &&
    isRecord(value.action) && Number.isInteger(value.pointsAwarded) &&
    (value.awardedToSlot === null || Number.isInteger(value.awardedToSlot)) &&
    (value.undoesEventId === null || validText(value.undoesEventId)) &&
    isRecord(value.snapshotAfter);
}
function validTableSnapshot(
  value: unknown,
  slots: number,
): value is SnookerTableSnapshot {
  if (!isRecord(value)) return false;
  const nextColour = value.nextColour as number;
  return nonNegativeInt(value.redsRemaining) && value.redsRemaining <= 15 &&
    Number.isInteger(nextColour) && nextColour >= 0 &&
    nextColour <= CLEARANCE.length &&
    typeof value.coloursPhase === "boolean" &&
    typeof value.awaitingColour === "boolean" &&
    typeof value.respottedBlack === "boolean" &&
    typeof value.blackOnTable === "boolean" &&
    validSlot(value.strikerSlot, slots) &&
    validSlot(value.visitStarterSlot, slots) &&
    typeof value.cueBallInHand === "boolean" &&
    (value.touchingBall === null || isBall(value.touchingBall)) &&
    typeof value.freeBall === "boolean" &&
    (value.nominatedBall === null || isBall(value.nominatedBall)) &&
    typeof value.flukeArmed === "boolean" &&
    typeof value.snookerInPlay === "boolean";
}
function tableSnapshot(frame: SnookerFrameSnapshot): SnookerTableSnapshot {
  return {
    redsRemaining: frame.redsRemaining,
    nextColour: frame.nextColour,
    coloursPhase: frame.coloursPhase,
    awaitingColour: frame.awaitingColour,
    respottedBlack: frame.respottedBlack,
    blackOnTable: frame.blackOnTable,
    strikerSlot: frame.strikerSlot,
    visitStarterSlot: frame.visitStarterSlot,
    cueBallInHand: frame.cueBallInHand,
    touchingBall: frame.touchingBall,
    freeBall: frame.freeBall,
    nominatedBall: frame.nominatedBall,
    flukeArmed: frame.flukeArmed,
    snookerInPlay: frame.snookerInPlay,
  };
}
function restoreTable(
  frame: SnookerFrameSnapshot,
  table: SnookerTableSnapshot,
): void {
  Object.assign(frame, clone(table));
}
function fromSetup(setup: SnookerSetup): SnookerSnapshot {
  return { ...clone(setup), events: [], initialSnapshot: clone(setup) };
}
function projection(snapshot: SnookerSnapshot): Record<string, unknown> {
  const { events: _events, initialSnapshot: _initial, ...rest } = snapshot;
  return rest;
}
function validBestOf(mode: SnookerMode, bestOf: number): boolean {
  return mode === "snooker_standard"
    ? Number.isSafeInteger(bestOf) && bestOf > 0 && bestOf <= 32767 &&
      bestOf % 2 === 1
    : Number.isInteger(bestOf) && bestOf >= 1 && bestOf <= 13;
}
function validSlot(value: unknown, max: number): value is number {
  return Number.isInteger(value) && (value as number) >= 0 &&
    (value as number) < max;
}
function nextSlot(slot: number): number {
  return (slot + 1) % 4;
}
function teammate(slot: number): number {
  return (slot + 2) % 4;
}
function teamOf(slot: number): number {
  return slot % 2;
}
function nextOnTeam(after: number, team: number): number {
  let slot = after;
  for (let i = 0; i < 4; i++) {
    slot = nextSlot(slot);
    if (teamOf(slot) === team) return slot;
  }
  throw new Error("No player on team.");
}
function isColour(ball: Ball): boolean {
  return ball !== "red";
}
function isBall(value: unknown): value is Ball {
  return typeof value === "string" && Object.hasOwn(BALL_VALUES, value);
}
function validText(value: unknown): value is string {
  return typeof value === "string" && value.trim().length > 0;
}
function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}
function nonNegativeInt(value: unknown): value is number {
  return Number.isSafeInteger(value) && (value as number) >= 0;
}
function sameJson(a: unknown, b: unknown): boolean {
  if (a === b) return true;
  if (Array.isArray(a) && Array.isArray(b)) {
    return a.length === b.length && a.every((v, i) => sameJson(v, b[i]));
  }
  if (isRecord(a) && isRecord(b)) {
    const ak = Object.keys(a);
    const bk = Object.keys(b);
    return ak.length === bk.length &&
      ak.every((k) => Object.hasOwn(b, k) && sameJson(a[k], b[k]));
  }
  return false;
}
function clone<T>(value: T): T {
  return structuredClone(value);
}
function reject(error: string): SnookerFailure {
  return { ok: false, error };
}
