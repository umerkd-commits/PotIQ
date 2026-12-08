import {
  type Ball,
  createOpeningSnapshot,
  reduceSnookerCommand,
  type SnookerSnapshot,
} from "./snooker.ts";

export type PointsShotCommand = Record<string, unknown>;

/**
 * Pure Points Mode ledger reducer.
 *
 * Gameplay callers must first pass each physical action through a trusted
 * snooker reducer. This module accepts only a server-verified outcome and
 * derives every balance/settlement projection itself. Client-supplied scores,
 * balances, frame results, currency changes, and cash allocations are never
 * trusted.
 */
export type PointsPlayer = {
  id: string;
  name: string;
  active: boolean;
  balance: number;
};

export type PointsFrameHistory = {
  frame: number;
  order: string[];
  scores: Record<string, number>;
  differences: Record<string, number>;
  tPerPlayer: number;
  pointValueMinor: number;
  currency: string;
  moneyDifferencesMinor: Record<string, number>;
  playerBalancesAfter: Record<string, number>;
  tBalanceAfter: number;
};

export type PointsDeparture = {
  playerId: string;
  frame: number;
  pointsSettled: number;
  moneyByCurrencyMinor: Record<string, number>;
};

export type PointsState = {
  currency: string;
  pointValueMinor: number;
  tPerPlayer: number;
  players: PointsPlayer[];
  /** Immutable opening display seats; departed seats stay in the list. */
  seatOrder: string[];
  /** Stable seat numbers (1–12); a joining player may reuse a vacant number. */
  seatNumbers: Record<string, number>;
  /** True once the prospective per-player T deduction changes this match. */
  tDeductionChanged: boolean;
  frame: number;
  frameBoundary: boolean;
  matchEnded: boolean;
  currentFrameScores: Record<string, number>;
  frameOrder: string[];
  tBalance: number;
  history: PointsFrameHistory[];
  departures: PointsDeparture[];
  /** Points moved out to player departure settlement, preserving zero sum. */
  externalSettlementsPoints: number;
  /** Running adjusted frame scores; these are never actual bank balances. */
  liveAdjustments: Record<string, number>;
};

export type PointsAction =
  | { type: "verified_score"; playerId: string; points: number }
  | { type: "verified_foul"; offenderId: string; penalty: number }
  | { type: "verified_replay_miss"; giverId: string; pottedPoints: number }
  | { type: "verified_replay_foul"; giverId: string; penalty: number }
  | { type: "settle_frame" }
  | { type: "change_rates"; pointValueMinor: number; tPerPlayer: number }
  | { type: "join_player"; player: { id: string; name: string } }
  | { type: "depart_player"; playerId: string }
  | { type: "start_next_frame" }
  | { type: "end_match" };

export class PointsReducerError extends Error {
  readonly code: string;
  constructor(code: string, message: string) {
    super(message);
    this.name = "PointsReducerError";
    this.code = code;
  }
}

const fail = (code: string, message: string): never => {
  throw new PointsReducerError(code, message);
};
const isInt = (n: unknown): n is number => Number.isSafeInteger(n);
const clone = <T>(value: T): T => structuredClone(value);
const normalizeCurrency = (value: string): string => value.trim().toUpperCase();

export function createPointsState(input: {
  currency: string;
  pointValueMinor: number;
  tPerPlayer: number;
  players: Array<{ id: string; name: string }>;
  seatOrder?: string[];
}): PointsState {
  const currency = normalizeCurrency(input.currency);
  if (!/^[A-Z]{3}$/.test(currency)) {
    fail("invalid_currency", "Currency must be a three-letter code.");
  }
  if (!isInt(input.pointValueMinor) || input.pointValueMinor <= 0) {
    fail(
      "invalid_rate",
      "Point value must be a positive integer in minor units.",
    );
  }
  if (!isInt(input.tPerPlayer) || input.tPerPlayer < 0) {
    fail("invalid_rate", "T deduction cannot be negative.");
  }
  if (input.players.length < 2 || input.players.length > 12) {
    fail("player_limit", "Points Mode requires 2–12 players.");
  }
  const seen = new Set<string>();
  const players = input.players.map(({ id, name }) => {
    if (!id.trim() || seen.has(id)) {
      fail("duplicate_player", "Player IDs must be nonempty and unique.");
    }
    if (!name.trim()) fail("invalid_player", "Player name is required.");
    seen.add(id);
    return { id, name: name.trim(), active: true, balance: 0 };
  });
  const ids = players.map((p) => p.id);
  const seatOrder = input.seatOrder ? [...input.seatOrder] : [...ids];
  if (
    seatOrder.length !== ids.length || new Set(seatOrder).size !== ids.length ||
    seatOrder.some((id) => !seen.has(id))
  ) {
    fail("invalid_order", "Opening seat order must contain each player once.");
  }
  const seatNumbers = Object.fromEntries(
    seatOrder.map((id, index) => [id, index + 1]),
  );
  return {
    currency,
    pointValueMinor: input.pointValueMinor,
    tPerPlayer: input.tPerPlayer,
    players,
    seatOrder,
    seatNumbers,
    tDeductionChanged: false,
    frame: 1,
    frameBoundary: false,
    matchEnded: false,
    currentFrameScores: Object.fromEntries(ids.map((id) => [id, 0])),
    frameOrder: [...seatOrder],
    tBalance: 0,
    history: [],
    departures: [],
    externalSettlementsPoints: 0,
    liveAdjustments: Object.fromEntries(ids.map((id) => [id, 0])),
  };
}

/** Validate a persisted/cached projection before it can seed server state. */
export function validatePointsState(state: PointsState): void {
  if (!state.seatNumbers) {
    // Backward-compatible recovery for canonical snapshots written before
    // stable seat numbers were persisted. If a historical roster grew past
    // twelve, active players take their prior number when available, then the
    // first vacant number; departed players retain their old valid number.
    const byId = new Map(state.players.map((item) => [item.id, item]));
    const restored: Record<string, number> = {};
    const occupied = new Set<number>();
    for (let index = 0; index < state.seatOrder.length; index++) {
      const id = state.seatOrder[index];
      const existing = byId.get(id);
      if (!existing) continue;
      const preferred = index + 1;
      if (!existing.active) {
        restored[id] = preferred <= 12 ? preferred : 1;
        continue;
      }
      const seat = preferred <= 12 && !occupied.has(preferred)
        ? preferred
        : Array.from({ length: 12 }, (_, seatIndex) => seatIndex + 1)
          .find((candidate) => !occupied.has(candidate));
      const assignedSeat = seat ?? fail(
        "invalid_state",
        "Active Points players exceed the twelve fixed seats.",
      );
      restored[id] = assignedSeat;
      occupied.add(assignedSeat);
    }
    for (const player of state.players) {
      if (restored[player.id] !== undefined) continue;
      const seat = player.active
        ? Array.from({ length: 12 }, (_, seatIndex) => seatIndex + 1)
          .find((candidate) => !occupied.has(candidate))
        : 1;
      const assignedSeat = seat ?? fail(
        "invalid_state",
        "Active Points players exceed the twelve fixed seats.",
      );
      restored[player.id] = assignedSeat;
      if (player.active) occupied.add(assignedSeat);
    }
    state.seatNumbers = restored;
  }
  if (
    !/^[A-Z]{3}$/.test(state.currency) || !isInt(state.pointValueMinor) ||
    state.pointValueMinor <= 0 || !isInt(state.tPerPlayer) ||
    state.tPerPlayer < 0
  ) fail("invalid_state", "Invalid currency or Points Mode rates.");
  const active = state.players.filter((p) => p.active);
  const ids = new Set(state.players.map((p) => p.id));
  const assignedSeats = active.map((player) => state.seatNumbers[player.id]);
  if (
    ids.size !== state.players.length || active.length < 2 ||
    active.length > 12 ||
    !Array.isArray(state.seatOrder) ||
    state.seatOrder.length !== state.players.length ||
    new Set(state.seatOrder).size !== state.players.length ||
    state.seatOrder.some((id) => !ids.has(id)) ||
    Object.keys(state.seatNumbers).length !== state.players.length ||
    state.players.some((player) =>
      !isInt(state.seatNumbers[player.id]) ||
      state.seatNumbers[player.id] < 1 || state.seatNumbers[player.id] > 12
    ) || new Set(assignedSeats).size !== active.length ||
    typeof state.tDeductionChanged !== "boolean" ||
    state.frameOrder.length !== active.length ||
    new Set(state.frameOrder).size !== active.length ||
    state.frameOrder.some((id) => !active.some((p) => p.id === id))
  ) {
    fail(
      "invalid_state",
      "Active players and frame ordering are inconsistent.",
    );
  }
  if (
    state.players.some((p) =>
      !p.id.trim() || !p.name.trim() || !isInt(p.balance)
    ) || !isInt(state.tBalance) || !isInt(state.externalSettlementsPoints)
  ) fail("invalid_state", "Invalid balance projection.");
  if (state.frame < 1 || !isInt(state.frame)) {
    fail("invalid_state", "Invalid frame number.");
  }
  const liveScoreIds = Object.keys(state.currentFrameScores).sort();
  const liveAdjustmentIds = Object.keys(state.liveAdjustments).sort();
  const activeIds = active.map((p) => p.id).sort();
  if (
    JSON.stringify(liveScoreIds) !== JSON.stringify(activeIds) ||
    JSON.stringify(liveAdjustmentIds) !== JSON.stringify(activeIds) ||
    Object.values(state.currentFrameScores).some((v) => !isInt(v)) ||
    Object.values(state.liveAdjustments).some((v) => !isInt(v))
  ) {
    fail(
      "invalid_state",
      "Frame scores/adjustments must cover active players only.",
    );
  }
  const total =
    state.players.filter((p) => p.active).reduce((n, p) => n + p.balance, 0) +
    state.tBalance + state.externalSettlementsPoints;
  if (total !== 0) {
    fail(
      "zero_sum_violation",
      "Active player, T, and departure balances must sum to zero.",
    );
  }
  let expectedFrame = 1;
  for (const frame of state.history) {
    if (
      frame.frame !== expectedFrame++ || frame.currency !== state.currency ||
      !isInt(frame.pointValueMinor) || frame.pointValueMinor <= 0 ||
      !isInt(frame.tPerPlayer) || frame.tPerPlayer < 0
    ) fail("invalid_history", "Frame history rates/order are invalid.");
  }
}

/**
 * Apply one already-authorized event. Score/foul/replay events must be emitted
 * by a trusted mode reducer; this ledger verifies actor/range and computes its
 * own scores and settlement. Payloads containing client projection fields are
 * rejected by the Edge Function before calling this reducer.
 */
export function reducePoints(
  stateInput: PointsState,
  action: PointsAction,
): PointsState {
  validatePointsState(stateInput);
  if (
    !action || typeof action !== "object" || typeof action.type !== "string"
  ) fail("invalid_action", "Invalid Points Mode event.");
  const allowedKeys: Record<string, string[]> = {
    verified_score: ["type", "playerId", "points"],
    verified_foul: ["type", "offenderId", "penalty"],
    verified_replay_miss: ["type", "giverId", "pottedPoints"],
    verified_replay_foul: ["type", "giverId", "penalty"],
    settle_frame: ["type"],
    change_rates: ["type", "pointValueMinor", "tPerPlayer"],
    join_player: ["type", "player"],
    depart_player: ["type", "playerId"],
    start_next_frame: ["type"],
    end_match: ["type"],
  };
  const allowed = allowedKeys[action.type];
  if (!allowed || Object.keys(action).some((key) => !allowed.includes(key))) {
    fail(
      "invalid_action",
      "Unsupported event or client-supplied projection field.",
    );
  }
  const state = clone(stateInput);
  if (state.matchEnded) fail("match_ended", "The match has ended.");
  const requireLive = () => {
    if (state.frameBoundary) {
      fail("frame_boundary", "Start the next frame before scoring.");
    }
  };
  const player = (id: string) => {
    const found = state.players.find((p) => p.id === id && p.active);
    if (!found) fail("unknown_player", "The player is not active.");
    return found!;
  };
  switch (action.type) {
    case "verified_score": {
      requireLive();
      player(action.playerId);
      if (!isInt(action.points) || action.points < 1 || action.points > 155) {
        fail(
          "invalid_score",
          "Scored points are outside the supported frame range.",
        );
      }
      state.currentFrameScores[action.playerId] = safeAdd(
        state.currentFrameScores[action.playerId],
        action.points,
      );
      break;
    }
    case "verified_foul": {
      requireLive();
      player(action.offenderId);
      if (!isInt(action.penalty) || action.penalty < 4 || action.penalty > 7) {
        fail(
          "invalid_foul",
          "Foul value must be the verified Standard Snooker value from 4 to 7.",
        );
      }
      state.currentFrameScores[action.offenderId] = safeAdd(
        state.currentFrameScores[action.offenderId],
        -action.penalty,
      );
      state.liveAdjustments[action.offenderId] = safeAdd(
        state.liveAdjustments[action.offenderId],
        -action.penalty,
      );
      break;
    }
    case "verified_replay_miss": {
      requireLive();
      player(action.giverId);
      if (
        !isInt(action.pottedPoints) || action.pottedPoints < 0 ||
        action.pottedPoints > 155
      ) {
        fail(
          "invalid_replay",
          "Replay points must be a verified nonnegative pot total.",
        );
      }
      state.currentFrameScores[action.giverId] = safeAdd(
        state.currentFrameScores[action.giverId],
        -action.pottedPoints,
      );
      state.liveAdjustments[action.giverId] = safeAdd(
        state.liveAdjustments[action.giverId],
        -action.pottedPoints,
      );
      break;
    }
    case "verified_replay_foul": {
      requireLive();
      player(action.giverId);
      if (!isInt(action.penalty) || action.penalty < 4 || action.penalty > 7) {
        fail(
          "invalid_foul",
          "Replay foul value must be the verified Standard Snooker value from 4 to 7.",
        );
      }
      state.currentFrameScores[action.giverId] = safeAdd(
        state.currentFrameScores[action.giverId],
        action.penalty,
      );
      state.liveAdjustments[action.giverId] = safeAdd(
        state.liveAdjustments[action.giverId],
        action.penalty,
      );
      break;
    }
    case "settle_frame": {
      requireLive();
      settle(state);
      state.frameBoundary = true;
      break;
    }
    case "change_rates": {
      if (
        !state.frameBoundary || !isInt(action.pointValueMinor) ||
        action.pointValueMinor <= 0 || !isInt(action.tPerPlayer) ||
        action.tPerPlayer < 0
      ) {
        fail(
          "invalid_rate_change",
          "Rates can change only at a frame boundary and must be valid.",
        );
      }
      if (
        action.tPerPlayer !== state.tPerPlayer && state.tDeductionChanged
      ) {
        fail(
          "t_rate_change_limit",
          "The Table Bank rate can be changed prospectively only once per match.",
        );
      }
      if (action.tPerPlayer !== state.tPerPlayer) {
        state.tDeductionChanged = true;
      }
      state.pointValueMinor = action.pointValueMinor;
      state.tPerPlayer = action.tPerPlayer;
      break;
    }
    case "join_player": {
      if (!state.frameBoundary) {
        fail("frame_boundary", "Players can join only at a frame boundary.");
      }
      if (
        state.players.filter((p) => p.active).length >= 12 ||
        !action.player.id.trim() || !action.player.name.trim() ||
        state.players.some((p) => p.id === action.player.id)
      ) {
        fail(
          "invalid_join",
          "Joining player must be new, named, and fit within the 12-player limit.",
        );
      }
      const occupiedSeats = new Set(
        state.players.filter((p) => p.active).map((p) =>
          state.seatNumbers[p.id]
        ),
      );
      const seatNumber = Array.from({ length: 12 }, (_, index) => index + 1)
        .find((seat) => !occupiedSeats.has(seat));
      const assignedSeat = seatNumber ??
        fail("invalid_join", "No fixed Points Mode seat is available.");
      state.players.push({
        id: action.player.id,
        name: action.player.name.trim(),
        active: true,
        balance: 0,
      });
      state.seatOrder.push(action.player.id);
      state.seatNumbers[action.player.id] = assignedSeat;
      state.frameOrder.push(action.player.id);
      state.currentFrameScores[action.player.id] = 0;
      state.liveAdjustments[action.player.id] = 0;
      break;
    }
    case "depart_player": {
      if (!state.frameBoundary) {
        fail("frame_boundary", "Players can leave only at a frame boundary.");
      }
      const active = state.players.filter((p) => p.active);
      if (active.length <= 2) {
        fail("minimum_players", "At least two active players must remain.");
      }
      const leaving = player(action.playerId);
      const moneyByCurrencyMinor: Record<string, number> = {};
      for (const history of state.history) {
        const amount = history.moneyDifferencesMinor[action.playerId] ?? 0;
        moneyByCurrencyMinor[history.currency] =
          (moneyByCurrencyMinor[history.currency] ?? 0) + amount;
      }
      state.departures.push({
        playerId: leaving.id,
        frame: state.frame,
        pointsSettled: leaving.balance,
        moneyByCurrencyMinor,
      });
      state.externalSettlementsPoints += leaving.balance;
      leaving.balance = 0;
      leaving.active = false;
      delete state.currentFrameScores[leaving.id];
      delete state.liveAdjustments[leaving.id];
      state.frameOrder = state.frameOrder.filter((id) => id !== leaving.id);
      break;
    }
    case "start_next_frame": {
      if (!state.frameBoundary) {
        fail("frame_boundary", "The current frame must settle first.");
      }
      state.frame += 1;
      state.frameBoundary = false;
      state.currentFrameScores = Object.fromEntries(
        state.frameOrder.map((id) => [id, 0]),
      );
      state.liveAdjustments = Object.fromEntries(
        state.frameOrder.map((id) => [id, 0]),
      );
      break;
    }
    case "end_match": {
      if (!state.frameBoundary) {
        fail("frame_boundary", "The match can end only at a frame boundary.");
      }
      state.matchEnded = true;
      break;
    }
    default:
      fail("unsupported_action", "Unsupported Points Mode event.");
  }
  validatePointsState(state);
  return state;
}

function settle(state: PointsState): void {
  const ids = state.frameOrder;
  if (
    ids.length !== state.players.filter((p) => p.active).length ||
    ids.length < 2 || new Set(ids).size !== ids.length
  ) {
    fail(
      "invalid_order",
      "Frame order must contain each active player exactly once.",
    );
  }
  if (
    Object.keys(state.currentFrameScores).length !== ids.length ||
    ids.some((id) => !isInt(state.currentFrameScores[id]))
  ) {
    fail(
      "invalid_frame_scores",
      "Every active player must have one adjusted frame score.",
    );
  }
  const previousOrder = [...ids];
  const order = [...ids].sort((a, b) =>
    state.currentFrameScores[b] - state.currentFrameScores[a] ||
    previousOrder.indexOf(a) - previousOrder.indexOf(b)
  );
  const scores: Record<string, number> = {};
  const differences: Record<string, number> = {};
  const moneyDifferencesMinor: Record<string, number> = {};
  for (let i = 0; i < order.length; i++) {
    const id = order[i];
    const nextId = order[(i + 1) % order.length];
    scores[id] = state.currentFrameScores[id];
    differences[id] = safeAdd(scores[id], -state.currentFrameScores[nextId]);
    moneyDifferencesMinor[id] = safeMultiply(
      differences[id],
      state.pointValueMinor,
    );
    const bank = state.players.find((p) => p.id === id)!;
    bank.balance = safeAdd(
      bank.balance,
      safeAdd(differences[id], -state.tPerPlayer),
    );
  }
  state.tBalance = safeAdd(
    state.tBalance,
    safeMultiply(ids.length, state.tPerPlayer),
  );
  const after =
    state.players.filter((p) => p.active).reduce((n, p) => n + p.balance, 0) +
    state.tBalance + state.externalSettlementsPoints;
  if (after !== 0) {
    fail(
      "zero_sum_violation",
      "Point settlement did not preserve the zero-sum bank.",
    );
  }
  state.history.push({
    frame: state.frame,
    order,
    scores,
    differences,
    tPerPlayer: state.tPerPlayer,
    pointValueMinor: state.pointValueMinor,
    currency: state.currency,
    moneyDifferencesMinor,
    playerBalancesAfter: Object.fromEntries(
      state.players.filter((p) => p.active).map((p) => [p.id, p.balance]),
    ),
    tBalanceAfter: state.tBalance,
  });
  state.frameOrder = order;
}

function safeAdd(a: number, b: number): number {
  const value = a + b;
  if (!Number.isSafeInteger(value)) {
    fail(
      "amount_overflow",
      "Points Mode settlement exceeds the safe integer range.",
    );
  }
  return value;
}

function safeMultiply(a: number, b: number): number {
  const value = a * b;
  if (!Number.isSafeInteger(value)) {
    fail(
      "amount_overflow",
      "Points Mode settlement exceeds the safe integer range.",
    );
  }
  return value;
}

/** Historical frame money only: T is a separate account and never enters the bill. */
function activePointsMoneyBalances(
  ledger: PointsState,
): Record<string, number> {
  const activeIds = new Set(
    ledger.players.filter((player) => player.active).map((player) => player.id),
  );
  const balances = Object.fromEntries(
    [...activeIds].map((id) => [id, 0]),
  ) as Record<string, number>;
  for (const frame of ledger.history) {
    if (frame.currency !== ledger.currency) {
      fail(
        "club_bill_invariant_violation",
        "Club-bill invariant violation: historical frame currency differs from the match currency.",
      );
    }
    for (
      const [playerId, amount] of Object.entries(frame.moneyDifferencesMinor)
    ) {
      if (!isInt(amount)) {
        fail(
          "club_bill_invariant_violation",
          "Club-bill invariant violation: historical player money is invalid.",
        );
      }
      if (activeIds.has(playerId)) {
        balances[playerId] = safeAdd(balances[playerId], amount);
      }
    }
  }
  return balances;
}

/** Deterministic mirror of PointsClubBillAllocator for the trusted reducer. */
export function allocatePointsClubBill(
  currencyCode: string,
  billMinorUnits: number,
  playerMoneyBalances: Record<string, number>,
): PointsClubBillAllocation {
  const currency = currencyCode.trim().toUpperCase();
  if (
    !/^[A-Z]{3}$/.test(currency) || !isInt(billMinorUnits) ||
    billMinorUnits < 0 ||
    Object.entries(playerMoneyBalances).some(([id, amount]) =>
      !id.trim() || !isInt(amount)
    )
  ) {
    fail(
      "invalid_club_bill",
      "A valid currency, nonnegative bill, and integer player money balances are required.",
    );
  }

  const deficits: Record<string, number> = {};
  let totalDeficits = 0;
  for (const [id, balance] of Object.entries(playerMoneyBalances)) {
    if (balance < 0) {
      const deficit = -balance;
      if (!isInt(deficit)) {
        fail(
          "amount_overflow",
          "Club-bill amount exceeds the safe integer range.",
        );
      }
      deficits[id] = deficit;
      totalDeficits = safeAdd(totalDeficits, deficit);
    }
  }

  if (Object.keys(deficits).length === 0) {
    if (billMinorUnits > 0) {
      fail(
        "club_bill_invariant_violation",
        "Club-bill invariant violation: a positive bill has no eligible negative-balance player.",
      );
    }
    return {
      currencyCode: currency,
      billMinorUnits,
      amountDueByPlayer: {},
      playerDetails: {},
      totalDeficits: 0,
      creditsApplied: 0,
      totalDiscount: 0,
      totalShortfall: 0,
    };
  }

  const creditsApplied = 0;
  const totalDiscount = Math.max(0, totalDeficits - billMinorUnits);
  const totalShortfall = Math.max(0, billMinorUnits - totalDeficits);
  const discounts = equalCappedAllocation(totalDiscount, deficits);
  const amountDueByPlayer: Record<string, number> = {};
  const playerDetails: Record<string, PointsClubBillPlayerAllocation> = {};
  let allocated = 0;
  for (const id of Object.keys(deficits)) {
    const discount = discounts[id];
    const creditOffset = 0;
    const shortfall = 0;
    const amountDue = deficits[id] - discount;
    amountDueByPlayer[id] = amountDue;
    playerDetails[id] = {
      originalDeficit: deficits[id],
      creditOffset,
      discount,
      shortfall,
      amountDue,
    };
    allocated = safeAdd(allocated, amountDue);
  }
  if (
    safeAdd(allocated, totalShortfall) !== billMinorUnits ||
    Object.values(amountDueByPlayer).some((amount) => amount < 0)
  ) {
    fail(
      "club_bill_invariant_violation",
      "Club-bill invariant violation: eligible player allocations do not reconcile to the actual bill.",
    );
  }
  return {
    currencyCode: currency,
    billMinorUnits,
    amountDueByPlayer,
    playerDetails,
    totalDeficits,
    creditsApplied,
    totalDiscount,
    totalShortfall,
  };
}

function equalCappedAllocation(
  amount: number,
  caps: Record<string, number>,
): Record<string, number> {
  const result = Object.fromEntries(
    Object.keys(caps).map((id) => [id, 0]),
  ) as Record<string, number>;
  let remaining = amount;
  let eligible = Object.keys(caps).filter((id) => caps[id] > 0);
  while (remaining > 0 && eligible.length > 0) {
    const share = Math.floor(remaining / eligible.length);
    const remainder = remaining % eligible.length;
    const capped = eligible.filter((id) => caps[id] - result[id] < share);
    if (capped.length > 0) {
      for (const id of capped) {
        const applied = caps[id] - result[id];
        result[id] = caps[id];
        remaining -= applied;
      }
      eligible = eligible.filter((id) => !capped.includes(id));
      continue;
    }
    for (let index = 0; index < eligible.length; index++) {
      const id = eligible[index];
      const requested = share + (index < remainder ? 1 : 0);
      const applied = Math.min(requested, caps[id] - result[id]);
      result[id] += applied;
      remaining -= applied;
    }
    eligible = eligible.filter((id) => result[id] < caps[id]);
  }
  if (remaining !== 0) {
    fail(
      "club_bill_invariant_violation",
      "Club-bill invariant violation: capped allocation left an unassigned amount.",
    );
  }
  return result;
}

/** Core of a canonical Points Mode match, excluding its event log. */
export type PointsMatchCore = {
  id: string;
  createdBy: string;
  createdAtMs: number;
  plannedFrames: number;
  ledger: PointsState;
  table: SnookerSnapshot;
  turnOrder: string[];
  turnIndex: number;
  flukeArmed: boolean;
  replayPotterId: string | null;
  replayPotPoints: number;
  replayGiverId: string | null;
  clubBillMinorUnits: number | null;
  clubBillCurrency: string | null;
  clubBillAllocation: PointsClubBillAllocation | null;
};

export type PointsClubBillPlayerAllocation = {
  originalDeficit: number;
  creditOffset: number;
  discount: number;
  shortfall: number;
  amountDue: number;
};

export type PointsClubBillAllocation = {
  currencyCode: string;
  billMinorUnits: number;
  amountDueByPlayer: Record<string, number>;
  playerDetails: Record<string, PointsClubBillPlayerAllocation>;
  totalDeficits: number;
  creditsApplied: number;
  totalDiscount: number;
  totalShortfall: number;
};

export type PointsMatchEvent = {
  id: string;
  index: number;
  frame: number;
  type:
    | "shot"
    | "fluke_marker"
    | "break_off"
    | "rates_changed"
    | "player_joined"
    | "player_departed"
    | "frame_started"
    | "match_ended"
    | "undo";
  playerId: string | null;
  atMs: number;
  action: PointsMatchAction;
  details: Record<string, unknown>;
  snapshotAfter: PointsMatchCore;
  undoesEventId: string | null;
};

export type PointsMatchState = PointsMatchCore & {
  events: PointsMatchEvent[];
  initialSnapshot: PointsMatchCore;
};

export type PointsMatchAction =
  | { type: "shot"; command: PointsShotCommand }
  | { type: "set_fluke_marker"; enabled: boolean }
  | { type: "mark_break_off"; openingEventId: string }
  | { type: "change_rates"; pointValueMinor: number; tPerPlayer: number }
  | { type: "join_player"; player: { id: string; name: string } }
  | { type: "depart_player"; playerId: string }
  | { type: "start_next_frame" }
  | { type: "end_match"; clubBillMinorUnits: number }
  | { type: "undo" };

export type PointsMatchResult =
  | { ok: true; state: PointsMatchState }
  | { ok: false; state: PointsMatchState; error: string };

const POINTS_TABLE_PLAYER_IDS = [
  "points-table-striker",
  "points-table-opponent",
];
const POINTS_BALLS: Ball[] = [
  "red",
  "yellow",
  "green",
  "brown",
  "blue",
  "pink",
  "black",
];
const REPLAY_MISS_CHOICES = [
  "opponentPlaysLie",
  "strikerPlaysAgain",
  "replaceAndStrikerPlaysAgain",
] as const;

export function createPointsMatchState(input: {
  id: string;
  createdBy: string;
  createdAtMs: number;
  plannedFrames: number;
  currency: string;
  pointValueMinor: number;
  tPerPlayer: number;
  players: Array<{ id: string; name: string }>;
  seatOrder?: string[];
}): PointsMatchState {
  if (
    !input.id.trim() || !input.createdBy.trim() || !isInt(input.createdAtMs) ||
    input.createdAtMs < 0 || !isInt(input.plannedFrames) ||
    input.plannedFrames < 1
  ) {
    fail(
      "invalid_creation",
      "Points Mode requires a match identity, server timestamp, and positive planned frame count.",
    );
  }
  const ledger = createPointsState({
    currency: input.currency,
    pointValueMinor: input.pointValueMinor,
    tPerPlayer: input.tPerPlayer,
    players: input.players,
    seatOrder: input.seatOrder,
  });
  const table = createOpeningSnapshot({
    mode: "snooker_standard",
    bestOf: 7,
    playerIds: POINTS_TABLE_PLAYER_IDS,
    breakerSlot: 0,
  });
  const core: PointsMatchCore = {
    id: input.id,
    createdBy: input.createdBy,
    createdAtMs: input.createdAtMs,
    plannedFrames: input.plannedFrames,
    ledger,
    table,
    turnOrder: [...ledger.frameOrder],
    turnIndex: 0,
    flukeArmed: false,
    replayPotterId: null,
    replayPotPoints: 0,
    replayGiverId: null,
    clubBillMinorUnits: null,
    clubBillCurrency: null,
    clubBillAllocation: null,
  };
  const state: PointsMatchState = {
    ...core,
    events: [],
    initialSnapshot: clone(core),
  };
  const invalid = validatePointsMatchState(state);
  if (invalid) fail("invalid_creation", invalid);
  return state;
}

/** Apply one authenticated Points Mode command; snapshots and balances are derived server-side. */
export function reducePointsMatch(
  input: PointsMatchState,
  action: unknown,
  context: {
    nowMs: number;
    eventId?: string;
    /** Set only when the trusted caller has already verified the event prefix. */
    replayVerified?: boolean;
  },
): PointsMatchResult {
  return reducePointsMatchInternal(
    input,
    action,
    context,
    context.replayVerified === true,
  );
}

function reducePointsMatchInternal(
  input: PointsMatchState,
  action: unknown,
  context: {
    nowMs: number;
    eventId?: string;
    replayVerified?: boolean;
  },
  replayVerified: boolean,
): PointsMatchResult {
  const invalid = validatePointsMatchState(input);
  if (invalid) return pointsReject(input, invalid);
  if (!replayVerified) {
    try {
      const rebuilt = replayPointsMatch(input);
      if (stableJson(rebuilt) !== stableJson(input)) {
        return pointsReject(
          input,
          "Points Mode state differs from its event history.",
        );
      }
    } catch (error) {
      return pointsReject(
        input,
        `Points Mode event history failed deterministic replay: ${
          errorMessage(error)
        }`,
      );
    }
  }
  if (!isInt(context.nowMs) || context.nowMs < input.createdAtMs) {
    return pointsReject(input, "Invalid server event time.");
  }
  if (!isRecord(action) || typeof action.type !== "string") {
    return pointsReject(input, "Invalid Points Mode command.");
  }
  const id = context.eventId ?? crypto.randomUUID();
  if (!id.trim() || input.events.some((event) => event.id === id)) {
    return pointsReject(input, "Event identity is empty or already recorded.");
  }
  const previousEvent = input.events.at(-1);
  if (previousEvent && context.nowMs < previousEvent.atMs) {
    return pointsReject(input, "Event time cannot move backwards.");
  }

  if (action.type === "undo") {
    if (Object.keys(action).length !== 1) {
      return pointsReject(
        input,
        "Client-supplied undo targets and projections are forbidden.",
      );
    }
    return undoPointsMatch(input, id, context.nowMs);
  }

  let nextCore: PointsMatchCore;
  let eventType: PointsMatchEvent["type"];
  let playerId: string | null = null;
  let details: Record<string, unknown> = {};
  switch (action.type) {
    case "shot": {
      if (
        Object.keys(action).some((key) => !["type", "command"].includes(key)) ||
        !isRecord(action.command)
      ) {
        return pointsReject(
          input,
          "Client-supplied score, turn, table, or balance projections are forbidden.",
        );
      }
      const shot = parsePointsCommand(action.command, input.flukeArmed);
      if (!shot) {
        return pointsReject(
          input,
          "Malformed or unsupported snooker action.",
        );
      }
      if (input.ledger.frameBoundary || input.ledger.matchEnded) {
        return pointsReject(input, "Start the next frame before scoring.");
      }
      playerId = input.turnOrder[input.turnIndex] ?? null;
      if (!playerId) {
        return pointsReject(
          input,
          "The active turn does not identify a player.",
        );
      }
      const applied = reduceSnookerCommand(
        input.table,
        shot,
        input.table.frame.strikerSlot,
        {
          eventId: id,
          canCorrect: false,
          replayVerified,
          isolatedFrame: true,
        },
      );
      if (!applied.ok) return pointsReject(input, applied.error);
      const ledger = clone(input.ledger);
      const replayWasActive = input.replayPotterId === playerId &&
        input.replayGiverId !== null;
      const earned = (applied.event.type === "pot" ||
          applied.event.type === "multiple_reds") &&
          isInt(applied.event.pointsAwarded)
        ? applied.event.pointsAwarded
        : 0;
      if (earned > 0 && !replayWasActive) {
        ledger.currentFrameScores[playerId] = safeAdd(
          ledger.currentFrameScores[playerId],
          earned,
        );
      }
      let replayPotterId = input.replayPotterId;
      let replayGiverId = input.replayGiverId;
      let replayPotPoints = input.replayPotPoints;
      const foul = applied.event.type === "foul" ||
        applied.event.type === "foul_and_miss";
      const penalty = foul ? applied.event.pointsAwarded : 0;
      const scoreChanges: Record<string, number> = {};
      let replayAdjustment: Record<string, unknown> | null = null;
      if (foul) {
        if (!isInt(penalty) || penalty < 4 || penalty > 7) {
          return pointsReject(input, "Snooker returned an invalid foul value.");
        }
        const outOfTurn = shot.type === "foul" &&
          shot.kind === "playedOutOfTurn";
        const offenderId = outOfTurn
          ? input.turnOrder[(input.turnIndex + 1) % input.turnOrder.length]
          : playerId;
        if (outOfTurn) playerId = offenderId;
        if (replayWasActive) {
          const giver = replayGiverId!;
          ledger.currentFrameScores[giver] = safeAdd(
            ledger.currentFrameScores[giver],
            penalty,
          );
          scoreChanges[giver] = penalty;
          replayAdjustment = {
            type: "replay_foul_credit",
            playerId: giver,
            points: penalty,
          };
        } else {
          ledger.currentFrameScores[offenderId] = safeAdd(
            ledger.currentFrameScores[offenderId],
            -penalty,
          );
          scoreChanges[offenderId] = -penalty;
        }
        replayPotterId = null;
        replayGiverId = null;
        replayPotPoints = 0;
      } else if (replayWasActive && shot.type === "miss") {
        const giver = replayGiverId!;
        ledger.currentFrameScores[giver] = safeAdd(
          ledger.currentFrameScores[giver],
          -replayPotPoints,
        );
        scoreChanges[giver] = -replayPotPoints;
        replayAdjustment = {
          type: "replay_miss_deduction",
          playerId: giver,
          points: replayPotPoints,
        };
        replayPotterId = null;
        replayGiverId = null;
        replayPotPoints = 0;
      } else if (replayWasActive && earned > 0) {
        replayPotPoints = safeAdd(replayPotPoints, earned);
      } else if (replayWasActive && shot.type === "safety") {
        replayPotterId = null;
        replayGiverId = null;
        replayPotPoints = 0;
      }

      if (shot.type === "miss_resolution") {
        const choice = shot.choice as typeof REPLAY_MISS_CHOICES[number];
        if (!REPLAY_MISS_CHOICES.includes(choice)) {
          return pointsReject(input, "Invalid Foul and Miss resolution.");
        }
        if (choice === "replaceAndStrikerPlaysAgain") {
          replayPotterId = playerId;
          replayPotPoints = 0;
          replayGiverId =
            input.turnOrder[(input.turnIndex + 1) % input.turnOrder.length];
        } else {
          replayPotterId = null;
          replayPotPoints = 0;
          replayGiverId = null;
        }
      }

      const missChoice = shot.type === "miss_resolution" ? shot.choice : null;
      const visitPasses = shot.type === "miss" || shot.type === "safety" ||
        foul && applied.event.type !== "foul_and_miss" ||
        missChoice === "opponentPlaysLie";
      let turnIndex = visitPasses
        ? (input.turnIndex + 1) % input.turnOrder.length
        : input.turnIndex;
      let table = applied.snapshot;
      let frameSettled = false;
      const frameCompleted = applied.snapshot.completedFrames.length >
        input.table.completedFrames.length;
      if (frameCompleted) {
        settle(ledger);
        ledger.frameBoundary = true;
        frameSettled = true;
        turnIndex = 0;
        table = openingPointsTable(ledger.frame + 1, 0);
        replayPotterId = null;
        replayPotPoints = 0;
        replayGiverId = null;
      }
      nextCore = {
        ...input,
        ledger,
        table,
        turnOrder: frameSettled ? [...ledger.frameOrder] : [...input.turnOrder],
        turnIndex,
        flukeArmed: false,
        replayPotterId,
        replayPotPoints,
        replayGiverId,
      };
      eventType = "shot";
      details = {
        command: shot,
        snookerEvent: applied.event,
        pointsDerived: earned,
        foulPenalty: penalty,
        foulOffenderId: foul
          ? shot.type === "foul" && shot.kind === "playedOutOfTurn"
            ? input.turnOrder[(input.turnIndex + 1) % input.turnOrder.length]
            : playerId
          : null,
        replayGiverId: input.replayGiverId,
        replayTakerId: replayWasActive ? playerId : null,
        replayPotPoints: input.replayPotPoints,
        replayPotPointsAfter: replayPotPoints,
        replayAdjustment,
        frameScoreChanges: scoreChanges,
        frameSettled,
        ballOn: {
          coloursPhase: table.frame.coloursPhase,
          awaitingColour: table.frame.awaitingColour,
          redsRemaining: table.frame.redsRemaining,
          nextColour: table.frame.nextColour,
          pending: table.frame.pending,
        },
      };
      break;
    }
    case "set_fluke_marker": {
      if (
        Object.keys(action).some((key) => !["type", "enabled"].includes(key)) ||
        typeof action.enabled !== "boolean"
      ) return pointsReject(input, "Invalid fluke-marker command.");
      if (input.ledger.frameBoundary || input.ledger.matchEnded) {
        return pointsReject(
          input,
          "Fluke marker can only be changed during an active frame.",
        );
      }
      nextCore = { ...input, flukeArmed: action.enabled };
      playerId = currentPointsPlayer(input);
      eventType = "fluke_marker";
      details = { enabled: action.enabled };
      break;
    }
    case "mark_break_off": {
      if (
        Object.keys(action).some((key) =>
          !["type", "openingEventId"].includes(key)
        ) || typeof action.openingEventId !== "string"
      ) return pointsReject(input, "Invalid break-off marker.");
      const shots = currentFrameEvents(input).filter((event) =>
        event.type === "shot"
      );
      if (
        input.ledger.frameBoundary || shots.length !== 1 ||
        shots[0].id !== action.openingEventId ||
        currentFrameEvents(input).some((event) => event.type === "break_off")
      ) {
        return pointsReject(
          input,
          "Break-off can only mark the first physical shot once.",
        );
      }
      nextCore = input;
      playerId = shots[0].playerId;
      eventType = "break_off";
      details = { openingEventId: action.openingEventId };
      break;
    }
    case "change_rates": {
      if (
        Object.keys(action).some((key) =>
          !["type", "pointValueMinor", "tPerPlayer"].includes(key)
        )
      ) {
        return pointsReject(
          input,
          "Client-supplied rate projections are forbidden.",
        );
      }
      try {
        const ledger = reducePoints(input.ledger, {
          type: "change_rates",
          pointValueMinor: action.pointValueMinor as number,
          tPerPlayer: action.tPerPlayer as number,
        });
        nextCore = { ...input, ledger };
      } catch (error) {
        return pointsReject(input, errorMessage(error));
      }
      eventType = "rates_changed";
      details = {
        pointValueMinor: nextCore.ledger.pointValueMinor,
        tPerPlayer: nextCore.ledger.tPerPlayer,
        currency: nextCore.ledger.currency,
      };
      break;
    }
    case "join_player": {
      if (
        Object.keys(action).some((key) => !["type", "player"].includes(key)) ||
        !isRecord(action.player) ||
        Object.keys(action.player).some((key) => !["id", "name"].includes(key))
      ) return pointsReject(input, "Invalid player-join command.");
      try {
        const ledger = reducePoints(input.ledger, {
          type: "join_player",
          player: {
            id: action.player.id as string,
            name: action.player.name as string,
          },
        });
        nextCore = {
          ...input,
          ledger,
          turnOrder: [...ledger.frameOrder],
          turnIndex: input.turnIndex,
        };
      } catch (error) {
        return pointsReject(input, errorMessage(error));
      }
      playerId = action.player.id as string;
      eventType = "player_joined";
      details = { name: action.player.name };
      break;
    }
    case "depart_player": {
      if (
        Object.keys(action).some((key) =>
          !["type", "playerId"].includes(key)
        ) || typeof action.playerId !== "string"
      ) return pointsReject(input, "Invalid player-departure command.");
      try {
        const ledger = reducePoints(input.ledger, {
          type: "depart_player",
          playerId: action.playerId,
        });
        const activeCount = ledger.players.filter((player) =>
          player.active
        ).length;
        nextCore = {
          ...input,
          ledger,
          turnOrder: [...ledger.frameOrder],
          turnIndex: Math.min(input.turnIndex, activeCount - 1),
        };
      } catch (error) {
        return pointsReject(input, errorMessage(error));
      }
      playerId = action.playerId;
      eventType = "player_departed";
      details = { departure: nextCore.ledger.departures.at(-1) };
      break;
    }
    case "start_next_frame": {
      if (Object.keys(action).length !== 1) {
        return pointsReject(input, "Invalid frame-start command.");
      }
      try {
        const ledger = reducePoints(input.ledger, { type: "start_next_frame" });
        nextCore = {
          ...input,
          ledger,
          turnOrder: [...ledger.frameOrder],
          table: openingPointsTable(ledger.frame, 0),
          // The settled ranking leads the next frame; pass/visit rules then
          // advance within this order as usual.
          turnIndex: 0,
          flukeArmed: false,
        };
      } catch (error) {
        return pointsReject(input, errorMessage(error));
      }
      eventType = "frame_started";
      details = {
        frame: nextCore.ledger.frame,
        plannedFrames: nextCore.plannedFrames,
      };
      break;
    }
    case "end_match": {
      if (
        Object.keys(action).some((key) =>
          key !== "type" && key !== "clubBillMinorUnits"
        ) || !isInt(action.clubBillMinorUnits) || action.clubBillMinorUnits < 0
      ) {
        return pointsReject(
          input,
          "A nonnegative actual club bill in currency minor units is required.",
        );
      }
      try {
        const currencyCode = input.ledger.currency;
        const playerMoneyBalances = activePointsMoneyBalances(input.ledger);
        const allocation = allocatePointsClubBill(
          currencyCode,
          action.clubBillMinorUnits,
          playerMoneyBalances,
        );
        nextCore = {
          ...input,
          ledger: reducePoints(input.ledger, { type: "end_match" }),
          clubBillMinorUnits: action.clubBillMinorUnits,
          clubBillCurrency: currencyCode,
          clubBillAllocation: allocation,
        };
      } catch (error) {
        return pointsReject(input, errorMessage(error));
      }
      eventType = "match_ended";
      details = {
        completedFrames: nextCore.ledger.history.length,
        plannedFrames: nextCore.plannedFrames,
        clubBillMinorUnits: nextCore.clubBillMinorUnits,
        currencyCode: nextCore.clubBillCurrency,
        clubBillAllocation: nextCore.clubBillAllocation,
      };
      break;
    }
    default:
      return pointsReject(input, "Unsupported Points Mode command.");
  }
  const next = recordPointsMatch(
    input,
    nextCore,
    eventType,
    playerId,
    action as PointsMatchAction,
    details,
    id,
    context.nowMs,
  );
  const nextInvalid = validatePointsMatchState(next);
  return nextInvalid
    ? pointsReject(input, nextInvalid)
    : { ok: true, state: next };
}

export function replayPointsMatch(source: PointsMatchState): PointsMatchState {
  const invalid = validatePointsMatchState(source);
  if (invalid) fail("invalid_match", invalid);
  let replayed: PointsMatchState = {
    ...clone(source.initialSnapshot),
    events: [],
    initialSnapshot: clone(source.initialSnapshot),
  };
  for (const event of source.events) {
    const result = reducePointsMatchInternal(replayed, event.action, {
      nowMs: event.atMs,
      eventId: event.id,
      replayVerified: true,
    }, true);
    if (!result.ok) {
      fail(
        "replay_failed",
        `Points Mode event ${event.index} failed replay: ${result.error}`,
      );
    }
    const last = result.state.events.at(-1)!;
    if (stableJson(last) !== stableJson(event)) {
      fail(
        "replay_failed",
        `Points Mode event ${event.index} differs from its recorded projection.`,
      );
    }
    replayed = result.state;
  }
  if (stableJson(coreOnly(replayed)) !== stableJson(coreOnly(source))) {
    fail(
      "replay_failed",
      "Replayed Points Mode events do not reconstruct the current match state.",
    );
  }
  return replayed;
}

export function validatePointsMatchState(
  state: PointsMatchState,
): string | null {
  if (
    !isRecord(state) || !state.id?.trim() || !state.createdBy?.trim() ||
    !isInt(state.createdAtMs) || !isInt(state.plannedFrames) ||
    state.plannedFrames < 1
  ) return "Invalid Points Mode match metadata.";
  try {
    validatePointsState(state.ledger);
  } catch (error) {
    return errorMessage(error);
  }
  const activeCount =
    state.ledger.players.filter((player) => player.active).length;
  if (
    state.turnOrder.length !== activeCount ||
    new Set(state.turnOrder).size !== activeCount ||
    state.turnOrder.some((id) =>
      !state.ledger.players.some((p) => p.id === id && p.active)
    )
  ) {
    return "Turn order must include every active player once.";
  }
  if (
    !isInt(state.turnIndex) || state.turnIndex < 0 ||
    state.turnIndex >= activeCount
  ) return "Invalid current player index.";
  if (typeof state.flukeArmed !== "boolean") {
    return "Invalid fluke marker state.";
  }
  if (
    state.replayPotterId !== null &&
      !state.ledger.players.some((player) =>
        player.id === state.replayPotterId
      ) ||
    state.replayGiverId !== null &&
      !state.ledger.players.some((player) =>
        player.id === state.replayGiverId
      ) ||
    !isInt(state.replayPotPoints) || state.replayPotPoints < 0 ||
    (state.replayPotterId === null) !== (state.replayGiverId === null)
  ) return "Invalid replay settlement state.";
  if (
    state.table.mode !== "snooker_standard" ||
    state.table.playerIds.length !== 2 ||
    state.table.frameNumber !==
      state.ledger.frame + (state.ledger.frameBoundary ? 1 : 0) ||
    state.table.playerIds.join("|") !== POINTS_TABLE_PLAYER_IDS.join("|") ||
    state.table.matchOver || state.table.frame.frameOver
  ) return "Invalid Points Mode snooker table state.";
  if (state.ledger.matchEnded && !state.ledger.frameBoundary) {
    return "Points Mode can end only at a frame boundary.";
  }
  if (state.ledger.matchEnded) {
    const allocation = state.clubBillAllocation;
    if (
      !isRecord(allocation) ||
      !isRecord(allocation.amountDueByPlayer) ||
      !isRecord(allocation.playerDetails)
    ) return "Invalid final club-bill allocation shape.";
    let allocationTotal = 0;
    for (const amount of Object.values(allocation.amountDueByPlayer)) {
      if (!isInt(amount) || amount < 0) {
        return "Invalid final club-bill allocation amount.";
      }
      allocationTotal += amount;
      if (!isInt(allocationTotal)) {
        return "Final club-bill allocation exceeds the safe integer range.";
      }
    }
    if (
      !isInt(state.clubBillMinorUnits) || state.clubBillMinorUnits < 0 ||
      state.clubBillCurrency !== state.ledger.currency ||
      !allocation || allocation.currencyCode !== state.ledger.currency ||
      allocation.billMinorUnits !== state.clubBillMinorUnits ||
      safeAdd(allocationTotal, allocation.totalShortfall) !==
        state.clubBillMinorUnits
    ) return "Invalid final club-bill settlement.";
  } else if (
    state.clubBillMinorUnits !== null || state.clubBillCurrency !== null ||
    state.clubBillAllocation !== null
  ) return "A club bill cannot be recorded before match completion.";
  if (
    !Array.isArray(state.events) ||
    state.events.some((event, index) =>
      event.index !== index || !event.id || !isInt(event.atMs) ||
      event.atMs < state.createdAtMs || event.frame < 1
    ) ||
    new Set(state.events.map((event) => event.id)).size !== state.events.length
  ) return "Invalid Points Mode event identity or ordering.";
  if (
    state.events.length > 0 &&
    state.events.some((event, index) =>
      index > 0 && event.atMs < state.events[index - 1].atMs
    )
  ) return "Points Mode event times are not ordered.";
  const initial = state.initialSnapshot;
  if (
    !isRecord(initial) || initial.ledger.frame !== 1 ||
    initial.ledger.history.length !== 0 || initial.ledger.players.length < 2
  ) return "Invalid Points Mode initial snapshot.";
  if (
    initial.id !== state.id || initial.createdBy !== state.createdBy ||
    initial.createdAtMs !== state.createdAtMs ||
    initial.plannedFrames !== state.plannedFrames
  ) return "Initial Points Mode identity does not match the match.";
  const expectedCore = state.events.length
    ? state.events.at(-1)!.snapshotAfter
    : initial as PointsMatchCore;
  if (stableJson(coreOnly(state)) !== stableJson(coreOnly(expectedCore))) {
    return "Current Points Mode projections do not match the latest recorded event.";
  }
  return null;
}

function openingPointsTable(
  frame: number,
  breakerSlot: number,
): SnookerSnapshot {
  const table = createOpeningSnapshot({
    mode: "snooker_standard",
    bestOf: 7,
    playerIds: POINTS_TABLE_PLAYER_IDS,
    breakerSlot,
  });
  const initialSnapshot = {
    ...table.initialSnapshot,
    frameNumber: frame,
    frameWins: [0, 0] as [number, number],
    completedFrames: [],
  };
  return { ...initialSnapshot, events: [], initialSnapshot };
}

function parsePointsCommand(
  command: Record<string, unknown>,
  flukeArmed: boolean,
): Record<string, unknown> | null {
  if (
    ["break_off", "fluke_marker", "set_fluke_marker", "undo"].includes(
      command.type as string,
    )
  ) return null;
  if (command.type === "pot") {
    if (!POINTS_BALLS.includes(command.ball as Ball)) return null;
    if (
      Object.keys(command).some((key) =>
        !["type", "ball", "alsoPottedBallOn", "isFluke"].includes(key)
      ) ||
      typeof command.alsoPottedBallOn !== "boolean" &&
        command.alsoPottedBallOn !== undefined ||
      typeof command.isFluke !== "boolean" && command.isFluke !== undefined
    ) return null;
    return {
      type: "pot",
      ball: command.ball,
      alsoPottedBallOn: command.alsoPottedBallOn ?? false,
      isFluke: flukeArmed || command.isFluke === true,
    };
  }
  if (command.type === "multiple_reds") {
    if (
      Object.keys(command).some((key) =>
        !["type", "annotations"].includes(key)
      ) ||
      !Array.isArray(command.annotations) || command.annotations.length < 2 ||
      command.annotations.some((annotation) =>
        annotation !== "intentional" && annotation !== "fluke"
      )
    ) return null;
  }
  // The canonical Snooker reducer validates all remaining action shapes and
  // rejects client-supplied scores, table state, and unknown projections.
  return { ...command };
}

function currentPointsPlayer(state: PointsMatchState): string | null {
  return state.turnOrder[state.turnIndex] ?? null;
}

function currentFrameEvents(state: PointsMatchState): PointsMatchEvent[] {
  const undone = new Set(
    state.events.flatMap((event) =>
      event.undoesEventId ? [event.undoesEventId] : []
    ),
  );
  return state.events.filter((event) =>
    event.frame === state.ledger.frame && event.type !== "undo" &&
    !undone.has(event.id)
  );
}

function recordPointsMatch(
  previous: PointsMatchState,
  core: PointsMatchCore,
  type: PointsMatchEvent["type"],
  playerId: string | null,
  action: PointsMatchAction,
  details: Record<string, unknown>,
  id: string,
  atMs: number,
  undoesEventId: string | null = null,
): PointsMatchState {
  const cleanCore = coreOnly(core);
  const event: PointsMatchEvent = {
    id,
    index: previous.events.length,
    frame: type === "frame_started"
      ? cleanCore.ledger.frame
      : previous.ledger.frame,
    type,
    playerId,
    atMs,
    action: clone(action),
    details: clone(details),
    snapshotAfter: clone(cleanCore),
    undoesEventId,
  };
  return {
    ...cleanCore,
    events: [...previous.events, event],
    initialSnapshot: clone(previous.initialSnapshot),
  };
}

function coreOnly(core: PointsMatchCore): PointsMatchCore {
  return {
    id: core.id,
    createdBy: core.createdBy,
    createdAtMs: core.createdAtMs,
    plannedFrames: core.plannedFrames,
    ledger: clone(core.ledger),
    table: clone(core.table),
    turnOrder: [...core.turnOrder],
    turnIndex: core.turnIndex,
    flukeArmed: core.flukeArmed,
    replayPotterId: core.replayPotterId,
    replayPotPoints: core.replayPotPoints,
    replayGiverId: core.replayGiverId,
    clubBillMinorUnits: core.clubBillMinorUnits,
    clubBillCurrency: core.clubBillCurrency,
    clubBillAllocation: core.clubBillAllocation === null
      ? null
      : clone(core.clubBillAllocation),
  };
}

function undoPointsMatch(
  state: PointsMatchState,
  eventId: string,
  nowMs: number,
): PointsMatchResult {
  const undone = new Set(
    state.events.flatMap((event) =>
      event.undoesEventId ? [event.undoesEventId] : []
    ),
  );
  const target = [...state.events].reverse().find((event) =>
    event.type !== "undo" && !undone.has(event.id)
  );
  if (!target) return pointsReject(state, "There is nothing to undo.");
  const priorUndos = new Set([...undone, target.id]);
  let core = clone(state.initialSnapshot);
  for (const event of state.events) {
    if (event.type === "undo") core = clone(event.snapshotAfter);
    else if (!priorUndos.has(event.id)) core = clone(event.snapshotAfter);
  }
  const next = recordPointsMatch(
    state,
    core,
    "undo",
    target.playerId,
    { type: "undo" },
    { undoesEventId: target.id },
    eventId,
    nowMs,
    target.id,
  );
  return { ok: true, state: next };
}

function pointsReject(
  state: PointsMatchState,
  error: string,
): PointsMatchResult {
  return { ok: false, state, error };
}

function errorMessage(error: unknown): string {
  return error instanceof Error ? error.message : "Invalid Points Mode state.";
}

function stableJson(value: unknown): string {
  const normalize = (item: unknown): unknown => {
    if (Array.isArray(item)) return item.map(normalize);
    if (isRecord(item)) {
      return Object.fromEntries(
        Object.keys(item).sort().map((key) => [key, normalize(item[key])]),
      );
    }
    return item;
  };
  return JSON.stringify(normalize(value));
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}
