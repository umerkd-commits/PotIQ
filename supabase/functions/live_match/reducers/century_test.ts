import {
  type CenturySnapshot,
  createCenturySnapshot,
  createTeamCenturySnapshot,
  reduceCenturyCommand,
  replayCenturySnapshot,
} from "./century.ts";

let eventSequence = 0;

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}
function reduce(
  state: CenturySnapshot,
  command: unknown,
  actor = state.turnOrder[state.turnIndex],
  canEnd = false,
): CenturySnapshot {
  const result = reduceCenturyCommand(state, command, actor, {
    eventId: `event-${eventSequence++}`,
    canEndMatch: canEnd,
    canCorrect: canEnd,
  });
  assert(result.ok, result.ok ? "" : result.error);
  return result.snapshot;
}
function century(
  players: Array<{ id: string; target: number }>,
  redInPlay = true,
): CenturySnapshot {
  return createCenturySnapshot({
    players: players.map((p) => ({ ...p, name: p.id })),
    targetMode: "individual",
    commonTarget: null,
    redInPlay,
    turnOrder: players.map((p) => p.id),
  });
}
function team(target = 100, redInPlay = true): CenturySnapshot {
  return createTeamCenturySnapshot({
    players: [
      { id: "a1", name: "A1", team: "a" },
      { id: "b1", name: "B1", team: "b" },
      { id: "a2", name: "A2", team: "a" },
      { id: "b2", name: "B2", team: "b" },
    ],
    teamAName: "Team A",
    teamBName: "Team B",
    target,
    redInPlay,
  });
}

Deno.test("Century derives red scoring, ball availability, and retained visit", () => {
  let state = century([{ id: "a", target: 100 }, { id: "b", target: 100 }]);
  state = reduce(state, { type: "pot", ball: "red" });
  assert(state.mode === "century", "wrong mode");
  assert(
    state.players[0].score === 10 && !state.redOnTable,
    "red score/table state was not derived",
  );
  assert(
    state.currentVisitPoints === 10 && state.turnIndex === 0,
    "successful pot must retain visit",
  );
  const invalid = reduceCenturyCommand(
    state,
    { type: "pot", ball: "red" },
    "a",
    { eventId: `event-${eventSequence++}` },
  );
  assert(!invalid.ok, "red was accepted twice");
});

Deno.test("Century colours respot except yellow; yellow decision controls all colours", () => {
  let state = century(
    [{ id: "a", target: 100 }, { id: "b", target: 100 }],
    false,
  );
  state = reduce(state, { type: "pot", ball: "blue" });
  assert(
    state.coloursOnTable.includes("blue"),
    "non-yellow colour must automatically respot",
  );
  state = reduce(state, { type: "pot", ball: "yellow" });
  assert(
    state.pendingYellowDecision && !state.coloursOnTable.includes("yellow"),
    "yellow pot should await decision",
  );
  const wrongActor = reduceCenturyCommand(
    state,
    {
      type: "yellow_decision",
      respotColours: true,
    },
    "b",
    { eventId: `event-${eventSequence++}` },
  );
  assert(!wrongActor.ok, "another player resolved the pending yellow decision");
  state = reduce(state, { type: "yellow_decision", respotColours: false }, "a");
  assert(
    !state.coloursOnTable.includes("yellow") &&
      state.coloursOnTable.includes("black"),
    "leave-yellow-off choice was not applied",
  );
  state = reduce(state, { type: "pot", ball: "black" });
  assert(
    state.coloursOnTable.includes("black"),
    "black did not respot to original spot",
  );
});

Deno.test("Century target exactness, miss, red-miss, foul values, and manual end", () => {
  let state = century([
    { id: "a", target: 80 },
    { id: "b", target: 80 },
    { id: "c", target: 90 },
  ]);
  state = reduce(state, { type: "pot", ball: "yellow" });
  assert(
    state.mode === "century" && !state.players[0].completed &&
      state.turnIndex === 0,
    "ordinary pot should retain the turn",
  );
  state = reduce(state, { type: "yellow_decision", respotColours: true }, "a");
  state = reduce(state, { type: "red_miss" });
  assert(
    state.mode === "century" && state.players[0].score === -8 &&
      state.turnIndex === 1,
    "red miss deduction/turn was wrong",
  );
  state = reduce(state, { type: "foul", ballInvolved: "blue" });
  assert(
    state.mode === "century" && state.players[1].score === -5 &&
      state.turnIndex === 2,
    "Century foul penalty should use at least four / involved ball value",
  );
  const deniedEnd = reduceCenturyCommand(
    state,
    { type: "end_match" },
    "a",
    { eventId: `event-${eventSequence++}` },
  );
  assert(!deniedEnd.ok, "unauthorized manual end was accepted");
  state = reduce(state, { type: "end_match" }, "scorer", true);
  assert(
    state.mode === "century" && state.matchEnded && state.loserId === null,
    "authorized manual end should end without assigning a loser",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "manual Century end did not replay",
  );
});

Deno.test("Century exact target completes player and skips them in future turn order", () => {
  let state = century([
    { id: "a", target: 2 },
    { id: "b", target: 40 },
    { id: "c", target: 50 },
  ], false);
  state = reduce(state, { type: "pot", ball: "yellow" });
  assert(
    state.mode === "century" && state.players[0].completed &&
      state.turnIndex === 1,
    "exact target did not complete and rotate player",
  );
  state = reduce(state, { type: "yellow_decision", respotColours: true }, "a");
  state = reduce(state, { type: "miss" });
  assert(
    state.mode === "century" && state.turnIndex === 2,
    "completed player was not skipped after a miss",
  );
});

Deno.test("Century rejects target overshoots and client score projections", () => {
  const state = century([{ id: "a", target: 3 }, { id: "b", target: 100 }]);
  const overshoot = reduceCenturyCommand(
    state,
    { type: "pot", ball: "blue" },
    "a",
    { eventId: `event-${eventSequence++}` },
  );
  assert(
    !overshoot.ok && overshoot.error.includes("exceed"),
    "overshoot pot was accepted",
  );
  const forged = reduceCenturyCommand(
    state,
    {
      type: "pot",
      ball: "yellow",
      score: 1000,
    },
    "a",
    { eventId: `event-${eventSequence++}` },
  );
  assert(!forged.ok, "client-supplied score projection was accepted");
});

Deno.test("Century event log replays and undo restores state before a correction", () => {
  let state = century([{ id: "a", target: 100 }, { id: "b", target: 100 }]);
  const setup = structuredClone(state);
  state = reduce(state, { type: "pot", ball: "red" });
  state = reduce(state, { type: "pot", ball: "black" });
  state = reduce(state, { type: "foul", ballInvolved: "yellow" });
  const beforeUndo = structuredClone(state);
  state = reduce(state, { type: "undo" }, "scorer", true);
  assert(
    state.mode === "century" && state.players[0].score === 17 &&
      state.turnIndex === 0 && state.events.at(-1)?.undoesEventId ===
        beforeUndo.events.at(-1)?.id,
    "undo did not restore the latest effective Century event",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "Century replay did not reconstruct the undo projection",
  );
  state = reduce(state, { type: "pot", ball: "pink" });
  assert(
    state.mode === "century" && state.players[0].score === 23,
    "replacement action after correction did not use restored state",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "replacement action did not replay from immutable setup",
  );
  const duplicateId = reduceCenturyCommand(state, { type: "miss" }, "a", {
    eventId: state.events[0].id,
  });
  assert(!duplicateId.ok, "duplicate event identity was accepted");
  const forgedProjection = structuredClone(state);
  if (forgedProjection.mode === "century") {
    forgedProjection.players[0].score += 1;
  }
  const forgedStateResult = reduceCenturyCommand(
    forgedProjection,
    { type: "miss" },
    "a",
    { eventId: `event-${eventSequence++}` },
  );
  assert(
    !forgedStateResult.ok,
    "client-supplied current projection was accepted",
  );
  const forged = structuredClone(state);
  forged.events[0].details.points = 999;
  let rejected = false;
  try {
    replayCenturySnapshot(forged);
  } catch {
    rejected = true;
  }
  assert(rejected, "forged Century event details passed deterministic replay");
  const unordered = structuredClone(state);
  unordered.events[0].index = 4;
  rejected = false;
  try {
    replayCenturySnapshot(unordered);
  } catch {
    rejected = true;
  }
  assert(rejected, "misordered Century event log was accepted");
  const noEventId = reduceCenturyCommand(setup, { type: "miss" }, "a", {
    eventId: "",
  });
  assert(!noEventId.ok, "missing stable event identity was accepted");
});

Deno.test("Century ends when a target completion leaves one loser", () => {
  let state = century([{ id: "a", target: 2 }, { id: "b", target: 2 }, {
    id: "c",
    target: 90,
  }], false);
  state = reduce(state, { type: "pot", ball: "yellow" });
  state = reduce(state, { type: "yellow_decision", respotColours: true }, "a");
  const finalPot = reduceCenturyCommand(
    state,
    { type: "pot", ball: "yellow" },
    "b",
    { eventId: `event-${eventSequence++}` },
  );
  assert(
    finalPot.ok && finalPot.event.type === "target_reached_match_end",
    "final Century target pot event type was not preserved",
  );
  state = finalPot.snapshot;
  state = reduce(state, { type: "yellow_decision", respotColours: true }, "b");
  assert(
    state.mode === "century" && state.status === "completed" &&
      state.matchEnded && state.loserId === "c",
    "remaining incomplete player was not declared loser",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "automatic Century match end/yellow choice did not replay",
  );
});

Deno.test("Team Century uses fixed A1/B1/A2/B2 order and team target", () => {
  let state = team(3, false);
  assert(
    state.mode === "team_century" &&
      state.turnOrder.join(",") === "a1,b1,a2,b2",
    "fixed team rotation was not derived",
  );
  state = reduce(state, { type: "pot", ball: "green" });
  assert(
    state.mode === "team_century" && state.players[0].score === 3 &&
      state.turnIndex === 0,
    "pot attribution or visit retention is wrong",
  );
  assert(
    state.winner === "a" && state.status === "completed",
    "exact team target did not complete match",
  );
});

Deno.test("Team Century yellow decision can leave yellow off or restore all colours", () => {
  let state = team(100, false);
  state = reduce(state, { type: "pot", ball: "yellow" });
  assert(
    state.mode === "team_century" && state.pendingYellowDecision &&
      !state.coloursOnTable.includes("yellow"),
    "Team Century yellow pot did not pause for the respot choice",
  );
  state = reduce(
    state,
    { type: "yellow_decision", respotColours: false },
    "a1",
  );
  assert(
    state.mode === "team_century" && !state.coloursOnTable.includes("yellow") &&
      state.coloursOnTable.includes("blue"),
    "Team Century did not preserve the leave-yellow-off choice",
  );
  state = reduce(state, { type: "pot", ball: "blue" });
  assert(
    state.mode === "team_century" && state.coloursOnTable.includes("blue"),
    "Team Century non-yellow colour did not respot to its original spot",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "Team Century yellow/colour events did not replay",
  );
});

Deno.test("Team Century fouls and red misses debit the active player; misses do not", () => {
  let state = team(100);
  state = reduce(state, { type: "miss" });
  assert(
    state.mode === "team_century" && state.turnIndex === 1 &&
      state.players[0].score === 0,
    "ordinary miss changed score or rotation",
  );
  state = reduce(state, { type: "red_miss" });
  assert(
    state.mode === "team_century" && state.players[2].score === -10 &&
      state.players[2].deductions === 10 && state.turnIndex === 2,
    "red-miss accounting was wrong",
  );
  state = reduce(state, { type: "foul", ballInvolved: "black" });
  assert(
    state.mode === "team_century" && state.players[1].score === -7 &&
      state.players[1].fouls === 1 && state.players[1].deductions === 7 &&
      state.turnIndex === 3,
    "Team Century foul penalty was wrong",
  );
});

Deno.test("Team Century rejects overshoots, invalid roster, and manual end", () => {
  const state = team(2, false);
  const overshoot = reduceCenturyCommand(
    state,
    { type: "pot", ball: "green" },
    "a1",
    { eventId: `event-${eventSequence++}` },
  );
  assert(
    !overshoot.ok && overshoot.error.includes("exceed"),
    "Team Century overshoot was accepted",
  );
  const manualEnd = reduceCenturyCommand(
    state,
    { type: "end_match" },
    "a1",
    { eventId: `event-${eventSequence++}`, canEndMatch: true },
  );
  assert(!manualEnd.ok, "unsupported Team Century manual end was accepted");
  let failed = false;
  try {
    createTeamCenturySnapshot({
      players: [{ id: "a", name: "A", team: "a" }, {
        id: "b",
        name: "B",
        team: "b",
      }, { id: "c", name: "C", team: "b" }],
      teamAName: "A",
      teamBName: "B",
      target: 100,
      redInPlay: true,
    });
  } catch {
    failed = true;
  }
  assert(failed, "unbalanced Team Century roster was accepted");
});

Deno.test("Team Century event replay and undo preserve contribution projections", () => {
  let state = team(100);
  state = reduce(state, { type: "pot", ball: "red" });
  state = reduce(state, { type: "miss" });
  state = reduce(state, { type: "foul", ballInvolved: "pink" });
  state = reduce(state, { type: "undo" }, "scorer", true);
  assert(
    state.mode === "team_century" && state.turnIndex === 1 &&
      state.players.find((p) => p.id === "b1")?.fouls === 0 &&
      state.players.find((p) => p.id === "b1")?.score === 0,
    "Team Century undo did not restore foul and visit state",
  );
  assert(
    JSON.stringify(replayCenturySnapshot(state)) === JSON.stringify(state),
    "Team Century log did not reconstruct after undo",
  );
});
