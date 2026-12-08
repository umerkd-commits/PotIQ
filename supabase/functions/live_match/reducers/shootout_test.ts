import {
  correctShootout,
  createShootoutState,
  reduceShootout,
  replayShootout,
  SHOOTOUT_SHOT_MS,
  type ShootoutCommand,
  type ShootoutState,
} from "./shootout.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

const start = 1_800_000_000_000;
const eventId = (n: number) =>
  `00000000-0000-4000-8000-${n.toString().padStart(12, "0")}`;
function fresh(
  durationMinutes: number | null = null,
  bestOf = 3,
): ShootoutState {
  return createShootoutState({
    matchId: eventId(999),
    bestOf,
    playerIds: ["player-a", "player-b"],
    breakerSlot: 0,
    durationMinutes,
    nowMs: start,
  });
}
function reduce(
  state: ShootoutState,
  command: ShootoutCommand | unknown,
  at: number,
  id: number,
  actorSlot?: number,
  canCorrect?: boolean,
) {
  return reduceShootout(state, command, {
    serverNowMs: at,
    serverEventId: eventId(id),
    actorSlot,
    canCorrect,
  });
}

Deno.test("unified mode validates timed/unlimited setup and records server-owned event IDs", () => {
  const timed = fresh(15);
  assert(timed.shotStartedAtMs === start, "initial visit clock did not start");
  assert(timed.durationMinutes === 15, "overall duration was not retained");
  assert(
    fresh(null).durationMinutes === null,
    "unlimited mode was not accepted",
  );
  for (const invalid of [0, -1, 1.5, Number.MAX_SAFE_INTEGER]) {
    let threw = false;
    try {
      createShootoutState({
        bestOf: 3,
        playerIds: ["a", "b"],
        breakerSlot: 0,
        durationMinutes: invalid,
        nowMs: start,
      });
    } catch {
      threw = true;
    }
    assert(threw, `invalid duration ${invalid} was accepted`);
  }
  const potted = reduce(
    timed,
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 1,
    1,
    0,
  );
  assert(
    potted.ok && potted.state.events[0].id === eventId(1),
    "server event ID was not retained",
  );
});

Deno.test("each legal pot resets the shot clock, keeps the break, and misses pass the turn", () => {
  const potted = reduce(
    fresh(),
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 10_000,
    1,
    0,
  );
  assert(potted.ok, "legal pot was rejected");
  assert(
    potted.state.shotStartedAtMs === start + 10_000,
    "red pot did not reset the shot clock",
  );
  assert(
    potted.state.snooker.frame.scores[0] === 1,
    "pot score was not derived by snooker reducer",
  );
  const colour = reduce(
    potted.state,
    { type: "shot", action: { type: "pot", ball: "yellow" } },
    start + 20_000,
    2,
    0,
  );
  assert(colour.ok, "legal colour pot was rejected");
  assert(
    colour.state.shotStartedAtMs === start + 20_000 &&
      colour.state.snooker.frame.strikerSlot === 0 &&
      colour.state.snooker.frame.scores[0] === 3,
    "colour pot did not reset the shot while retaining the break",
  );
  const missed = reduce(
    colour.state,
    { type: "shot", action: { type: "miss" } },
    start + 22_000,
    3,
    0,
  );
  assert(missed.ok, "miss was rejected");
  assert(
    missed.state.snooker.frame.strikerSlot === 1,
    "miss did not pass the visit",
  );
  assert(
    missed.state.shotStartedAtMs === start + 22_000,
    "next visit clock did not reset",
  );
});

Deno.test("multiple reds reset one physical-shot clock and event replay preserves it", () => {
  const potted = reduce(
    fresh(),
    {
      type: "shot",
      action: {
        type: "multiple_reds",
        annotations: ["intentional", "fluke"],
      },
    },
    start + 8_000,
    4,
    0,
  );
  assert(potted.ok, "multi-red shot was rejected");
  assert(
    potted.state.shotStartedAtMs === start + 8_000 &&
      potted.state.snooker.frame.strikerSlot === 0 &&
      potted.state.snooker.frame.scores[0] === 2,
    "multi-red shot failed to reset clock or retain the break",
  );
  assert(
    JSON.stringify(replayShootout(potted.state)) ===
      JSON.stringify(potted.state),
    "reconnect/event replay lost the shot-clock reset",
  );
  const undone = reduce(
    potted.state,
    { type: "undo" },
    start + 9_000,
    5,
    undefined,
    true,
  );
  assert(undone.ok, "authorized undo failed");
  assert(
    undone.state.shotStartedAtMs === start &&
      undone.state.snooker.frame.scores[0] === 0,
    "undo did not restore the pre-pot clock and score",
  );
  assert(
    JSON.stringify(replayShootout(undone.state)) ===
      JSON.stringify(undone.state),
    "undo replay failed to preserve clock history",
  );
});

Deno.test("timeout is an immutable zero-point event followed by a three-second transition", () => {
  const expired = reduce(
    fresh(),
    { type: "tick" },
    start + SHOOTOUT_SHOT_MS,
    3,
  );
  assert(expired.ok, "timeout failed");
  assert(
    expired.state.events.length === 1 &&
      expired.state.events[0].type === "timeout",
    "timeout was not separately recorded",
  );
  assert(
    expired.state.events[0].details.points === 0 &&
      expired.state.events[0].details.isFoul === false,
    "timeout was scored as a foul",
  );
  assert(
    expired.state.events[0].atMs === start + 15_000,
    "timeout did not use its exact deadline",
  );
  assert(
    expired.state.events[0].command.type === "tick",
    "system timeout replay command was not canonicalized",
  );
  assert(
    expired.state.transitionUntilMs === start + 18_000 &&
      expired.state.shotStartedAtMs === null,
    "three-second transition was incorrect",
  );
  const noOp = reduce(expired.state, { type: "tick" }, start + 18_000, 4);
  assert(
    noOp.ok && noOp.state.events.length === 1,
    "transition poll created an unnecessary event",
  );
  const next = reduce(
    noOp.state,
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 18_000,
    5,
    1,
  );
  assert(
    next.ok && next.state.shotStartedAtMs === start + 18_000,
    "next active visit did not start at transition end",
  );
});

Deno.test("overall deadline freezes the current score, wins priority, and ties are draws", () => {
  const potted = reduce(
    fresh(1),
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 5_000,
    6,
    0,
  );
  assert(potted.ok, "setup pot failed");
  const ended = reduce(potted.state, { type: "tick" }, start + 60_000, 7);
  assert(
    ended.ok && ended.state.status === "completed",
    "overall deadline did not complete match",
  );
  assert(
    ended.state.completionReason === "overall_timeout" &&
      ended.state.completedAtMs === start + 60_000,
    "expiry time/reason was wrong",
  );
  assert(
    ended.state.winnerSlot === 0 && ended.state.snooker.frame.scores[0] === 1,
    "expiry did not freeze the leader's score",
  );
  assert(
    ended.state.events.at(-1)?.type === "overall_expired",
    "overall expiry event was not retained",
  );
  const draw = reduce(fresh(1), { type: "tick" }, start + 60_000, 8);
  assert(
    draw.ok && draw.state.winnerSlot === null,
    "tie did not end as a draw",
  );

  let timed = fresh(1);
  for (const [second, id] of [[15, 9], [33, 10], [51, 11]] as const) {
    const timeout = reduce(timed, { type: "tick" }, start + second * 1000, id);
    assert(
      timeout.ok && timeout.state.events.at(-1)?.type === "timeout",
      "expected scheduled timeout before overall deadline",
    );
    timed = timeout.state;
  }
  const final = reduce(timed, { type: "tick" }, start + 60_000, 12);
  assert(
    final.ok && final.state.events.at(-1)?.type === "overall_expired",
    "overall expiry did not take precedence over a pending clock",
  );
  assert(
    final.state.events.filter((event) => event.type === "timeout").length === 3,
    "expiry added an unfinished timeout",
  );
});

Deno.test("best-of frames are recorded in shot events and progress until the target is won", () => {
  const createClearance = (bestOf: number) => {
    const initial = fresh(null, bestOf);
    const table = {
      ...initial.snooker,
      frame: {
        ...initial.snooker.frame,
        coloursPhase: true,
        redsRemaining: 0,
        nextColour: 5,
        scores: [10, 10] as [number, number],
      },
    };
    table.initialSnapshot = { ...table.initialSnapshot, frame: table.frame };
    return {
      ...initial,
      snooker: table,
      initialSnapshot: { ...initial.initialSnapshot, snooker: table },
    };
  };
  const one = reduce(
    createClearance(1),
    { type: "shot", action: { type: "pot", ball: "black" } },
    start + 1,
    13,
    0,
  );
  assert(
    one.ok && one.state.status === "completed",
    "best-of-one did not complete",
  );
  assert(
    one.state.frameResults.length === 1 &&
      one.state.events[0].details.frameCompleted !== undefined,
    "frame result was omitted from append-only shot event",
  );
  const multi = reduce(
    createClearance(3),
    { type: "shot", action: { type: "pot", ball: "black" } },
    start + 1,
    14,
    0,
  );
  assert(
    multi.ok && multi.state.status === "live",
    "best-of-three ended before its target",
  );
  assert(
    multi.state.snooker.frameNumber === 2 &&
      multi.state.snooker.frame.strikerSlot === 1,
    "next standard frame was not initialized",
  );
});

Deno.test("append-only events replay deterministically and identical retries are idempotent", () => {
  const first = reduce(
    fresh(),
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 2,
    15,
    0,
  );
  assert(first.ok, "pot was rejected");
  const retry = reduce(
    first.state,
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 2,
    15,
    0,
  );
  assert(
    retry.ok && retry.duplicate === true && retry.state.events.length === 1,
    "exact retry was applied twice",
  );
  const conflict = reduce(
    first.state,
    { type: "shot", action: { type: "pot", ball: "black" } },
    start + 2,
    15,
    0,
  );
  assert(!conflict.ok, "event ID was reused for a different command");
  const replayed = replayShootout(first.state);
  assert(
    JSON.stringify(replayed) === JSON.stringify(first.state),
    "event replay changed the match state",
  );
  const forgedHistory = structuredClone(first.state);
  forgedHistory.events[0].details.points = 99;
  const badHistory = reduce(
    forgedHistory,
    { type: "tick" },
    start + 3,
    29,
  );
  assert(!badHistory.ok, "tampered historical event was accepted");
  const forged = structuredClone(first.state);
  forged.snooker.frame.scores[0] = 100;
  const rejected = reduce(forged, { type: "tick" }, start + 3, 16);
  assert(!rejected.ok, "forged score projection was accepted");
});

Deno.test("undo and correction append events without changing event history or granting time", () => {
  const red = reduce(
    fresh(),
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 4_000,
    17,
    0,
  );
  assert(red.ok, "red pot failed");
  const yellow = reduce(
    red.state,
    { type: "shot", action: { type: "pot", ball: "yellow" } },
    start + 7_000,
    18,
    0,
  );
  assert(yellow.ok, "yellow pot failed");
  const unauthorized = reduce(
    yellow.state,
    { type: "undo" },
    start + 8_000,
    30,
    undefined,
    false,
  );
  assert(!unauthorized.ok, "unauthorized scorer undo was accepted");
  const corrected = correctShootout(yellow.state, {
    type: "shot",
    action: {
      type: "pot",
      ball: "green",
      alsoPottedBallOn: false,
      isFluke: false,
    },
  }, {
    serverNowMs: start + 9_000,
    undoEventId: eventId(19),
    replacementEventId: eventId(20),
    actorSlot: 0,
    canCorrect: true,
  });
  assert(corrected.ok, "undo plus replacement correction failed");
  assert(
    corrected.state.events.length === 4,
    "correction did not retain both prior actions and both corrective events",
  );
  assert(
    corrected.state.events[2].type === "undo" &&
      corrected.state.events[2].undoesEventId === eventId(18),
    "undo did not reference the last effective shot",
  );
  assert(
    corrected.state.snooker.frame.scores[0] === 4,
    "replacement pot did not replace the corrected pot",
  );
  assert(
    corrected.state.shotStartedAtMs === start + 9_000,
    "replacement legal pot did not receive a fresh per-shot clock",
  );
  assert(
    replayShootout(corrected.state).events.length === 4,
    "corrected event stream did not replay",
  );

  const timeout = reduce(fresh(), { type: "tick" }, start + 15_000, 21);
  assert(timeout.ok, "timeout setup failed");
  const attempted = reduce(
    timeout.state,
    { type: "undo" },
    start + 18_000,
    22,
    undefined,
    true,
  );
  assert(
    !attempted.ok && attempted.state.events.length === 1,
    "timeout was undoable or mutated event history",
  );
});

Deno.test("rejects client time, actor, state, score projections, and unsupported referee decisions", () => {
  const state = fresh();
  const badTime = reduceShootout(state, { type: "tick" }, {
    serverNowMs: -1,
    serverEventId: eventId(23),
  });
  assert(!badTime.ok, "invalid server timestamp was accepted");
  const forgedTime = reduce(
    state,
    { type: "tick", nowMs: start + 15_000 },
    start + 1,
    24,
  );
  assert(!forgedTime.ok, "client clock projection was accepted");
  const wrongActor = reduce(
    state,
    { type: "shot", action: { type: "pot", ball: "red" } },
    start + 1,
    25,
    1,
  );
  assert(!wrongActor.ok, "wrong striker was accepted");
  const score = reduce(
    state,
    { type: "shot", action: { type: "pot", ball: "red" }, score: 999 },
    start + 1,
    26,
    0,
  );
  assert(!score.ok, "client score projection was accepted");
  const foul = reduce(
    state,
    { type: "shot", action: { type: "foul", penalty: 4 } },
    start + 1,
    27,
    0,
  );
  assert(!foul.ok, "unsupported referee action was accepted");
  const legacy = reduce(
    state,
    { type: "shootout_v1", clockSeconds: 10 },
    start + 1,
    28,
  );
  assert(!legacy.ok, "superseded V1 variant was accepted");
});

Deno.test("fouls and referee decisions are delegated to canonical Snooker events", () => {
  const foul = reduce(
    fresh(),
    {
      type: "shot",
      action: {
        type: "foul",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
        confirmedPenalty: 4,
        freeBallTaken: false,
      },
    },
    start + 1,
    40,
    0,
  );
  assert(foul.ok, "canonical foul action was rejected");
  assert(
    foul.state.snooker.events.at(-1)?.type === "foul" &&
      foul.state.snooker.events.at(-1)?.pointsAwarded === 4 &&
      foul.state.snooker.frame.scores[1] === 4,
    "foul score was not computed by the Snooker reducer",
  );
  assert(
    foul.state.shotStartedAtMs === start + 1,
    "foul did not restart the incoming player's shot clock",
  );

  const freeBallPending = reduce(
    fresh(),
    {
      type: "shot",
      action: {
        type: "foul",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
      },
    },
    start + 5,
    44,
    0,
  );
  assert(
    freeBallPending.ok &&
      freeBallPending.state.snooker.frame.pending === "free_ball",
    "foul did not retain the canonical free-ball decision",
  );
  const freeBallDecision = reduce(
    freeBallPending.state,
    { type: "shot", action: { type: "free_ball_decision", awarded: true } },
    start + 6,
    45,
    1,
  );
  assert(
    freeBallDecision.ok &&
      freeBallDecision.state.snooker.frame.pending === "nominate_free_ball",
    "free-ball award decision was not delegated",
  );
  const nomination = reduce(
    freeBallDecision.state,
    { type: "shot", action: { type: "free_ball_nomination", ball: "blue" } },
    start + 7,
    46,
    1,
  );
  assert(
    nomination.ok && nomination.state.snooker.frame.nominatedBall === "blue",
    "free-ball nomination was not retained",
  );
  const freeBallPot = reduce(
    nomination.state,
    {
      type: "shot",
      action: {
        type: "pot",
        ball: "blue",
        alsoPottedBallOn: false,
        isFluke: false,
      },
    },
    start + 8,
    47,
    1,
  );
  assert(
    freeBallPot.ok && freeBallPot.state.snooker.frame.scores[1] === 5,
    `free-ball score did not come from Standard Snooker: ${
      freeBallPot.ok
        ? freeBallPot.state.snooker.frame.scores.join(",")
        : freeBallPot.error
    }`,
  );

  const touching = reduce(
    fresh(),
    { type: "shot", action: { type: "touching_ball", ball: "red" } },
    start + 9,
    48,
    0,
  );
  assert(
    touching.ok && touching.state.snooker.frame.touchingBall === "red",
    "touching-ball observation was rejected",
  );

  const pending = reduce(
    fresh(),
    {
      type: "shot",
      action: {
        type: "foul_and_miss",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
      },
    },
    start + 2,
    41,
    0,
  );
  assert(
    pending.ok && pending.state.snooker.frame.pending === "miss_resolution",
    "Foul and Miss did not retain the referee decision state",
  );
  const replayChoice = reduce(
    pending.state,
    {
      type: "shot",
      action: {
        type: "miss_resolution",
        choice: "replaceAndStrikerPlaysAgain",
      },
    },
    start + 3,
    42,
    0,
  );
  assert(
    replayChoice.ok && replayChoice.state.snooker.frame.pending === "none" &&
      replayChoice.state.shotStartedAtMs === start,
    "referee input incorrectly reset the active visit clock",
  );
  assert(
    replayShootout(replayChoice.state).events.length === 2,
    "foul/referee decision event sequence did not replay",
  );

  const forged = reduce(
    fresh(),
    {
      type: "shot",
      action: {
        type: "foul",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
        confirmedPenalty: 4,
        score: 999,
      },
    },
    start + 4,
    43,
    0,
  );
  assert(!forged.ok, "client score projection was accepted with a foul");
});
