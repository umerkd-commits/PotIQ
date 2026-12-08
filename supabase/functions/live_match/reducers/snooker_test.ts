import {
  createOpeningSnapshot,
  reduceSnookerCommand,
  replaySnookerSnapshot,
  type SnookerMode,
  type SnookerSnapshot,
} from "./snooker.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}
let sequence = 0;
function apply(
  snapshot: SnookerSnapshot,
  command: unknown,
  slot = snapshot.frame.strikerSlot,
  canCorrect = false,
): SnookerSnapshot {
  const result = reduceSnookerCommand(snapshot, command, slot, {
    eventId: `event-${++sequence}`,
    canCorrect,
  });
  assert(result.ok, result.ok ? "" : result.error);
  return result.snapshot;
}
function rejected(
  snapshot: SnookerSnapshot,
  command: unknown,
  slot = snapshot.frame.strikerSlot,
): string {
  const result = reduceSnookerCommand(snapshot, command, slot, {
    eventId: `event-${++sequence}`,
  });
  assert(!result.ok, "Expected command to be rejected.");
  return result.error;
}
function opening(mode: SnookerMode, bestOf = 3): SnookerSnapshot {
  return createOpeningSnapshot({
    mode,
    bestOf,
    playerIds: mode === "snooker_standard"
      ? ["a", "b"]
      : ["a1", "b1", "a2", "b2"],
    breakerSlot: 0,
  });
}

Deno.test("Standard derives red-colour-red scores, ball-on, and missed-colour turn", () => {
  let state = apply(opening("snooker_standard"), { type: "pot", ball: "red" });
  assert(
    state.frame.scores[0] === 1 && state.frame.redsRemaining === 14,
    "red score/state wrong",
  );
  assert(
    state.frame.awaitingColour && state.frame.strikerSlot === 0,
    "a colour must be on and striker retained",
  );
  state = apply(state, { type: "pot", ball: "black" });
  assert(
    state.frame.scores[0] === 8 && !state.frame.awaitingColour,
    "colour score or next-red state wrong",
  );
  state = apply(state, { type: "miss" });
  assert(
    state.frame.strikerSlot === 1 && !state.frame.awaitingColour,
    "incoming player must be on a red",
  );
  assert(state.frame.scores[0] === 8, "miss must not score");
});

Deno.test("Quick scoreboard adds unrestricted totals and foul points without turn or table changes", () => {
  let state = apply(opening("snooker_standard"), {
    type: "quick_scoring_mode",
    enabled: true,
  });
  state = apply(state, { type: "quick_add_points", side: 1, points: 1000 });
  state = apply(state, { type: "quick_add_points", side: 1, points: 23 });
  state = apply(state, { type: "quick_foul", offender_side: 0, points: 5 });
  assert(
    state.frame.scores[0] === 0 && state.frame.scores[1] === 1028,
    "numerical entries or opposing foul award were incorrect",
  );
  assert(
    state.frame.strikerSlot === 0 && state.frame.redsRemaining === 15 &&
      state.frame.currentBreak === 0 && state.quickScoring,
    "Quick Scoring must not change turn, table state, or break statistics",
  );
  const undone = reduceSnookerCommand(state, { type: "undo" }, 0, {
    eventId: "undo-quick-foul",
    canCorrect: true,
  });
  assert(undone.ok, "Quick foul should be undoable");
  assert(
    undone.snapshot.frame.scores[1] === 1023 &&
      replaySnookerSnapshot(undone.snapshot).frame.scores[1] === 1023,
    "undo/replay did not reconstruct numerical scores",
  );
});

Deno.test("Quick frame winner is manually chosen even when trailing", () => {
  let state = apply(opening("snooker_standard", 1), {
    type: "quick_scoring_mode",
    enabled: true,
  });
  state = apply(state, { type: "quick_add_points", side: 0, points: 30 });
  state = apply(state, { type: "quick_add_points", side: 1, points: 10 });
  state = apply(state, { type: "quick_end_frame", winner_side: 1 });
  assert(
    state.matchOver && state.matchWinner === 1 &&
      state.completedFrames[0].winner === 1 &&
      state.completedFrames[0].scores[0] === 30 &&
      state.completedFrames[0].scores[1] === 10,
    "manual winner or final score was not preserved",
  );
  assert(
    replaySnookerSnapshot(state).matchWinner === 1,
    "authoritative replay did not preserve the manually selected winner",
  );
});

Deno.test("a successful escape without a pot passes the visit and supports undo/replay", () => {
  let state = apply(opening("snooker_standard"), { type: "snooker_laid" });
  assert(
    state.frame.snookerInPlay && state.frame.scores[0] === 0 &&
      state.frame.strikerSlot === 1,
    "marking a snooker must end the outgoing visit and activate it for the incoming player",
  );
  assert(
    rejected(state, { type: "escape_attempt", successful: false }).includes(
      "foul decision",
    ),
    "failed escapes must use the foul flow so a foul penalty is applied once",
  );
  state = apply(state, { type: "fluke_marker", enabled: true });
  state = apply(state, { type: "escape_attempt", successful: true });
  assert(
    !state.frame.snookerInPlay && state.frame.scores[0] === 0 &&
      state.frame.strikerSlot === 0 && !state.frame.flukeArmed &&
      state.frame.currentBreak === 0,
    "a successful no-pot escape should clear the snooker and end the visit",
  );
  const replayed = replaySnookerSnapshot(state);
  assert(
    !replayed.frame.snookerInPlay && !replayed.frame.flukeArmed &&
      replayed.events.length === 3,
    "snooker state did not survive event replay",
  );
  const undone = apply(state, { type: "undo" }, 0, true);
  assert(
    undone.frame.snookerInPlay && undone.events.length === 4,
    "undoing the successful escape did not restore the snookered player's visit",
  );
});

Deno.test("a legal pot while escaping clears snooker and keeps the visit", () => {
  let state = apply(opening("snooker_standard"), { type: "snooker_laid" });
  state = apply(state, { type: "pot", ball: "red" });
  assert(
    state.frame.strikerSlot === 1 && !state.frame.snookerInPlay &&
      state.frame.awaitingColour && state.frame.scores[1] === 1,
    "a legal escape pot should score normally and continue the break",
  );
  const replayed = replaySnookerSnapshot(state);
  assert(
    replayed.frame.strikerSlot === 1 && !replayed.frame.snookerInPlay,
    "replay lost successful pot escape state",
  );
});

Deno.test("failed escape is recorded as one foul and credits the opponent once", () => {
  const snookered = apply(opening("snooker_standard"), {
    type: "snooker_laid",
  });
  const failed = apply(snookered, {
    type: "foul",
    kind: "failedToHitBallOn",
    escapeAttempt: true,
    andMiss: false,
    freeBallTaken: false,
  });
  assert(
    failed.frame.scores[0] === 4 && failed.frame.scores[1] === 0,
    "failed escape must apply only the selected foul penalty once",
  );
  assert(
    failed.events.length === snookered.events.length + 1 &&
      failed.events.at(-1)?.type === "foul" &&
      failed.events.at(-1)?.action.escapeAttempt === true,
    "failed escape must be one auditable foul event",
  );
});

Deno.test("snooker-laid rotates Doubles V1 and V2 visit order", () => {
  for (const mode of ["snooker_doubles_v1", "snooker_doubles_v2"] as const) {
    const state = apply(opening(mode), { type: "snooker_laid" });
    assert(
      state.frame.snookerInPlay && state.frame.strikerSlot === 1,
      `${mode} did not pass the snooker to the next visit player`,
    );
    const escaped = apply(state, { type: "escape_attempt", successful: true });
    assert(
      escaped.frame.strikerSlot === 2 && !escaped.frame.snookerInPlay,
      `${mode} successful escape did not advance to the next eligible player`,
    );
    const failed = apply(state, {
      type: "foul",
      kind: "failedToHitBallOn",
      escapeAttempt: true,
      andMiss: false,
      freeBallTaken: false,
    });
    assert(
      failed.frame.scores[0] === 4 && failed.frame.scores[1] === 0 &&
        failed.events.at(-1)?.type === "foul",
      `${mode} failed escape did not record exactly one team foul penalty`,
    );
  }
});

Deno.test("client cannot submit projected scores, illegal ball-on, or another actor's shot", () => {
  const state = opening("snooker_standard");
  assert(
    rejected(state, { type: "pot", ball: "red", points: 99, score: [99, 0] })
      .includes("projection"),
    "client projection accepted",
  );
  assert(
    rejected(state, { type: "pot", ball: "blue" }).includes("red is on"),
    "illegal ball-on accepted",
  );
  assert(
    rejected(state, { type: "pot", ball: "red" }, 1).includes("at the table"),
    "wrong actor accepted",
  );
  assert(
    rejected(state, { type: "pot", ball: "toString" }).includes("Unknown ball"),
    "unknown ball accepted",
  );
  assert(
    rejected(state, {
      type: "quick_visit",
      points: 40,
      table_state: "redsRemain",
      reds_remaining: 10,
      next_colour_index: null,
    }).includes("Unsupported action"),
    "client-supplied quick-visit score/projection accepted",
  );
});

Deno.test("Dart actionToJson snake_case payload is normalized and strictly replayable", () => {
  const state = apply(opening("snooker_standard"), {
    type: "pot",
    ball: "red",
    also_potted_ball_on: false,
    is_fluke: true,
  });
  assert(state.frame.scores[0] === 1, "wire-format pot did not score normally");
  assert(
    state.events[0].action.isFluke === true,
    "wire-format fluke annotation was dropped",
  );
  assert(
    replaySnookerSnapshot(state).frame.scores[0] === 1,
    "wire-format event cannot replay",
  );
  assert(
    rejected(opening("snooker_standard"), {
      type: "pot",
      ball: "red",
      is_fluke: false,
      isFluke: true,
    }).includes("Duplicate"),
    "conflicting wire and canonical fields were accepted",
  );
});

Deno.test("foul value uses maximum of four, ball on and involved ball; free-ball is referee selected", () => {
  let state = apply(opening("snooker_standard"), {
    type: "foul",
    kind: "wrongBall",
    ball_involved: "black",
    free_ball_taken: true,
  });
  assert(
    state.frame.scores[1] === 7,
    "involved black must set a seven point foul",
  );
  assert(
    state.frame.pending === "nominate_free_ball",
    "recorded awarded free ball should request nomination",
  );
  state = apply(state, { type: "free_ball_nomination", ball: "black" }, 1);
  state = apply(state, { type: "pot", ball: "black" }, 1);
  assert(
    state.frame.scores[1] === 8 && state.frame.redsRemaining === 15,
    "free ball scores red value and leaves reds",
  );
  assert(
    rejected(state, { type: "free_ball_decision", awarded: true }, 1).includes(
      "not been offered",
    ),
    "unsolicited decision accepted",
  );
});

Deno.test("foul-and-miss requires a referee choice and replay can retain the current table", () => {
  let state = apply(opening("snooker_standard"), {
    type: "foul",
    kind: "failedToHitBallOn",
    andMiss: true,
    freeBallTaken: false,
  });
  assert(
    state.frame.pending === "miss_resolution" && state.frame.scores[1] === 4,
    "foul-and-miss not recorded",
  );
  state = apply(
    state,
    { type: "miss_resolution", choice: "strikerPlaysAgain" },
    0,
  );
  assert(
    state.frame.strikerSlot === 0 && state.frame.pending === "none",
    "replay choice did not return striker",
  );
  assert(
    state.frame.redsRemaining === 15 && state.frame.scores[1] === 4,
    "replay altered the table or penalty",
  );
});

Deno.test("touching ball and accidental movement preserve referee choice", () => {
  let state = apply(opening("snooker_standard"), {
    type: "touching_ball",
    ball: "red",
  });
  assert(state.frame.touchingBall === "red", "touching ball not recorded");
  state = apply(state, { type: "accidental_movement", isFoul: false });
  assert(
    state.frame.touchingBall === null && state.frame.scores[0] === 0,
    "non-foul movement changed score or touching state",
  );
});

Deno.test("fluke marker annotates next successful pot without changing scoring and supports undo/replay", () => {
  let state = apply(opening("snooker_standard"), {
    type: "fluke_marker",
    enabled: true,
  });
  state = apply(state, { type: "pot", ball: "red" });
  assert(
    state.frame.scores[0] === 1 && state.frame.flukeArmed === false,
    "fluke changed score or stayed armed",
  );
  assert(
    state.events.at(-1)?.action.isFluke === true,
    "fluke annotation was not stored",
  );
  assert(replaySnookerSnapshot(state).frame.scores[0] === 1, "replay differs");
  const undone = apply(state, { type: "undo" }, 0, true);
  assert(
    undone.frame.scores[0] === 0 && undone.frame.flukeArmed,
    "undo did not restore armed marker and score",
  );
  const redone = apply(undone, { type: "pot", ball: "red" });
  assert(
    redone.events.at(-1)?.action.isFluke === true &&
      redone.frame.scores[0] === 1,
    "post-undo replay lost fluke",
  );
});

Deno.test("fluke marker clears after a non-pot action", () => {
  let state = apply(opening("snooker_standard"), {
    type: "fluke_marker",
    enabled: true,
  });
  state = apply(state, { type: "safety" });
  assert(
    !state.frame.flukeArmed && state.frame.strikerSlot === 1,
    "marker carried beyond non-pot shot",
  );
});

Deno.test("multiple reds are one shot with per-red annotations and correct score", () => {
  const state = apply(opening("snooker_standard"), {
    type: "multiple_reds",
    annotations: ["intentional", "fluke", "intentional"],
  });
  assert(
    state.frame.scores[0] === 3 && state.frame.redsRemaining === 12,
    "multiple red score/count wrong",
  );
  assert(
    state.events.length === 1 &&
      state.events[0].action.annotations instanceof Array,
    "reds were not one audited event",
  );
  assert(
    replaySnookerSnapshot(state).frame.redsRemaining === 12,
    "multiple red replay differs",
  );
  assert(
    rejected(opening("snooker_standard"), {
      type: "multiple_reds",
      annotations: ["intentional"],
    })
      .includes("at least two"),
    "single-red multi action accepted",
  );
});

Deno.test("break-off marks the opening physical shot and undo removes its effective mark", () => {
  let state = apply(opening("snooker_standard"), { type: "safety" });
  const shotId = state.events[0].id;
  state = apply(state, { type: "break_off", openingEventId: shotId });
  assert(
    state.breakOffs.length === 1 && state.breakOffs[0].openingPlayerSlot === 0,
    "opening player/event not recorded",
  );
  state = apply(state, { type: "undo" }, 0, true);
  assert(
    state.breakOffs.length === 0,
    "undo did not remove break-off annotation",
  );
});

Deno.test("Stalemate re-racks to original breaker while preserving frame score", () => {
  let state = apply(opening("snooker_standard"), { type: "pot", ball: "red" });
  state = apply(state, { type: "stalemate" });
  assert(
    state.frame.redsRemaining === 15 && state.frame.strikerSlot === 0,
    "stalemate table/turn not reset",
  );
  assert(state.frame.scores[0] === 1, "stalemate erased frame score");
});

Deno.test("frame concession advances match result and completed match rejects play", () => {
  const state = apply(opening("snooker_standard", 1), {
    type: "concede_frame",
    slot: 0,
  });
  assert(
    state.matchOver && state.status === "completed" && state.matchWinner === 1,
    "concession did not complete match",
  );
  assert(
    rejected(state, { type: "pot", ball: "red" }).includes("already complete"),
    "completed match accepted a shot",
  );
  assert(
    replaySnookerSnapshot(state).matchWinner === 1,
    "completed match replay differs",
  );
});

Deno.test("non-final frame completion advances frame number and alternate breaker", () => {
  let state = apply(opening("snooker_standard"), {
    type: "concede_frame",
    slot: 0,
  });
  assert(
    state.frameNumber === 2 && state.frame.breakerSlot === 1 &&
      state.status === "live" && state.frameWins[1] === 1,
    "Standard next-frame breaker/result was wrong",
  );
  state = apply(state, { type: "concede_frame", slot: 1 }, 1);
  assert(
    state.frameNumber === 3 && state.frame.breakerSlot === 0 &&
      state.frameWins[0] === 1 && state.frameWins[1] === 1,
    "second frame failed to advance deterministic breaker",
  );
  assert(
    replaySnookerSnapshot(state).frameNumber === 3,
    "multi-frame event history did not replay",
  );
});

Deno.test("Doubles V1 retains break, credits individual contributions, then rotates on miss", () => {
  let state = apply(opening("snooker_doubles_v1"), {
    type: "pot",
    ball: "red",
  });
  assert(
    state.frame.scores[0] === 1 && state.frame.contributions[0] === 1,
    "team or player pot attribution wrong",
  );
  assert(state.frame.strikerSlot === 0, "V1 failed to retain the visit");
  state = apply(state, { type: "miss" });
  assert(
    state.frame.strikerSlot === 1 && state.frame.visitStarterSlot === 1,
    "V1 failed to rotate the visit",
  );
});

Deno.test("Doubles V2 attributes one pot and alternates to teammate while closing break", () => {
  const state = apply(opening("snooker_doubles_v2"), {
    type: "pot",
    ball: "red",
  });
  assert(
    state.frame.scores[0] === 1 && state.frame.contributions[0] === 1,
    "V2 contribution wrong",
  );
  assert(
    state.frame.strikerSlot === 2 && state.frame.currentBreak === 0,
    "V2 did not rotate after pot",
  );
  assert(
    replaySnookerSnapshot(state).frame.strikerSlot === 2,
    "V2 replay differs",
  );
});

Deno.test("Doubles V2 multiple reds count as one physical shot and rotate once", () => {
  const state = apply(opening("snooker_doubles_v2"), {
    type: "multiple_reds",
    annotations: ["fluke", "intentional"],
  });
  assert(
    state.frame.scores[0] === 2 && state.frame.contributions[0] === 2,
    "V2 multiple-red score wrong",
  );
  assert(
    state.frame.strikerSlot === 2 && state.events.length === 1,
    "V2 rotated per red instead of per shot",
  );
});

Deno.test("undo is permission gated and event replay rejects a corrupted score projection", () => {
  const state = apply(opening("snooker_standard"), {
    type: "pot",
    ball: "red",
  });
  assert(
    rejected(state, { type: "undo" }).includes("authorized scorer"),
    "unauthorized undo accepted",
  );
  const corrupted = structuredClone(state);
  corrupted.events[0].pointsAwarded = 50;
  assert(
    rejected(corrupted, { type: "safety" }).includes("event history"),
    "corrupt history accepted",
  );
});

Deno.test("setup rejects invalid mode roster and best-of format", () => {
  let failed = false;
  try {
    createOpeningSnapshot({
      mode: "snooker_standard",
      bestOf: 4,
      playerIds: ["a", "b"],
      breakerSlot: 0,
    });
  } catch {
    failed = true;
  }
  assert(failed, "invalid Standard best-of accepted");
});
