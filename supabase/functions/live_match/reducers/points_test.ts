import {
  allocatePointsClubBill,
  createPointsMatchState,
  createPointsState,
  type PointsAction,
  type PointsState,
  reducePoints,
  reducePointsMatch,
  replayPointsMatch,
  validatePointsState,
} from "./points.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

function assertThrowsCode(action: () => unknown, code: string): void {
  try {
    action();
  } catch (error) {
    assert(
      (error as { code?: string }).code === code,
      `expected ${code}, got ${(error as Error).message}`,
    );
    return;
  }
  throw new Error(`expected ${code} validation failure`);
}

function state(ids = ["a", "b", "c", "d"]): PointsState {
  return createPointsState({
    currency: "PKR",
    pointValueMinor: 2000,
    tPerPlayer: 5,
    players: ids.map((id) => ({ id, name: id.toUpperCase() })),
  });
}

function run(s: PointsState, ...actions: PointsAction[]): PointsState {
  return actions.reduce((current, action) => reducePoints(current, action), s);
}

Deno.test("circular settlement ranks descending, wraps last to first, and stays zero-sum with T", () => {
  const next = run(
    state(),
    { type: "verified_score", playerId: "a", points: 50 },
    { type: "verified_score", playerId: "b", points: 40 },
    { type: "verified_score", playerId: "c", points: 30 },
    { type: "verified_score", playerId: "d", points: 20 },
    { type: "settle_frame" },
  );
  const frame = next.history[0];
  assert(frame.order.join(",") === "a,b,c,d", "ranking order was wrong");
  assert(
    JSON.stringify(frame.differences) ===
      JSON.stringify({ a: 10, b: 10, c: 10, d: -30 }),
    "circular differences were wrong",
  );
  assert(
    JSON.stringify(next.players.map((p) => p.balance)) ===
      JSON.stringify([5, 5, 5, -35]),
    "T deductions were not charged to each player",
  );
  assert(next.tBalance === 20, "T did not receive each per-player deduction");
  assert(
    next.players.reduce((sum, p) => sum + p.balance, 0) + next.tBalance === 0,
    "player plus T balances are not zero-sum",
  );
  assert(
    frame.moneyDifferencesMinor.d === -60000,
    "frame money value did not use its historical point rate",
  );
});

Deno.test("ties preserve prior order and zero/negative circular differences remain valid", () => {
  const first = run(
    state(["a", "b", "c"]),
    { type: "verified_score", playerId: "a", points: 10 },
    { type: "verified_score", playerId: "b", points: 10 },
    { type: "settle_frame" },
  );
  assert(
    first.history[0].order.join(",") === "a,b,c",
    "tie did not preserve opening order",
  );
  assert(
    first.history[0].differences.a === 0,
    "zero difference was rejected or changed",
  );
  assert(
    first.history[0].differences.c === -10,
    "negative difference was rejected or changed",
  );
  const second = run(
    first,
    { type: "start_next_frame" },
    { type: "verified_score", playerId: "b", points: 8 },
    { type: "verified_score", playerId: "a", points: 8 },
    { type: "settle_frame" },
  );
  assert(
    second.history[1].order.join(",") === "a,b,c",
    "second-frame tie ignored the prior frame order",
  );
});

Deno.test("foul, replay miss, and replay foul are separate adjusted-score events", () => {
  const next = run(
    state(["a", "b"]),
    { type: "verified_score", playerId: "a", points: 7 },
    { type: "verified_foul", offenderId: "b", penalty: 4 },
    { type: "verified_replay_miss", giverId: "a", pottedPoints: 7 },
    { type: "verified_replay_foul", giverId: "a", penalty: 5 },
  );
  assert(
    next.currentFrameScores.a === 5,
    "replay deductions/credit did not apply to the giver",
  );
  assert(
    next.currentFrameScores.b === -4,
    "ordinary foul was not debited from its offender",
  );
  assert(
    next.liveAdjustments.a === -2 && next.liveAdjustments.b === -4,
    "auditable adjustment totals are incorrect",
  );
});

Deno.test("per-point and T rates change only at boundaries and preserve frame history", () => {
  const first = run(
    state(["a", "b"]),
    { type: "verified_score", playerId: "a", points: 20 },
    { type: "verified_score", playerId: "b", points: 10 },
    { type: "settle_frame" },
  );
  assertThrowsCode(
    () =>
      reducePoints(state(["a", "b"]), {
        type: "change_rates",
        pointValueMinor: 3000,
        tPerPlayer: 2,
      }),
    "invalid_rate_change",
  );
  const second = run(
    first,
    { type: "change_rates", pointValueMinor: 3000, tPerPlayer: 2 },
    { type: "start_next_frame" },
    { type: "verified_score", playerId: "b", points: 12 },
    { type: "verified_score", playerId: "a", points: 2 },
    { type: "settle_frame" },
  );
  assert(
    second.history[0].pointValueMinor === 2000 &&
      second.history[1].pointValueMinor === 3000,
    "historical point rates were overwritten",
  );
  assert(
    second.history[0].tPerPlayer === 5 && second.history[1].tPerPlayer === 2,
    "historical T rates were overwritten",
  );
  assert(
    second.history[0].currency === "PKR" &&
      second.history[1].currency === "PKR",
    "match currency changed",
  );
  assertThrowsCode(
    () =>
      reducePoints(second, {
        type: "change_rates",
        pointValueMinor: 4000,
        tPerPlayer: 3,
      }),
    "t_rate_change_limit",
  );
  const pointOnly = reducePoints(second, {
    type: "change_rates",
    pointValueMinor: 4000,
    tPerPlayer: 2,
  });
  assert(
    pointOnly.pointValueMinor === 4000 && pointOnly.tPerPlayer === 2,
    "point value could not change independently after the single T change",
  );
});

Deno.test("joining and departing players are boundary-only and retain historical money settlement", () => {
  const first = run(
    state(["a", "b", "c"]),
    { type: "verified_score", playerId: "a", points: 30 },
    { type: "verified_score", playerId: "b", points: 20 },
    { type: "verified_score", playerId: "c", points: 10 },
    { type: "settle_frame" },
  );
  const withD = reducePoints(first, {
    type: "join_player",
    player: { id: "d", name: "D" },
  });
  assert(
    withD.players.find((p) => p.id === "d")?.balance === 0,
    "joining player did not start at zero",
  );
  assert(
    withD.frameOrder.join(",") === "a,b,c,d",
    "joining player was not inserted into next-frame order",
  );
  assertThrowsCode(
    () =>
      reducePoints(run(withD, { type: "start_next_frame" }), {
        type: "depart_player",
        playerId: "a",
      }),
    "frame_boundary",
  );
  const second = run(withD, { type: "start_next_frame" }, {
    type: "verified_score",
    playerId: "d",
    points: 10,
  }, { type: "settle_frame" });
  const departed = reducePoints(second, {
    type: "depart_player",
    playerId: "a",
  });
  assert(
    departed.players.find((p) => p.id === "a")?.balance === 0,
    "departing active bank was not cleared",
  );
  assert(
    departed.departures[0].moneyByCurrencyMinor.PKR === 20000,
    "departure did not use full historical frame money values",
  );
  assert(
    departed.externalSettlementsPoints ===
      second.players.find((p) => p.id === "a")?.balance,
    "departure did not transfer the full point bank",
  );
  assert(
    departed.players.filter((p) => p.active).reduce(
          (sum, p) => sum + p.balance,
          0,
        ) +
        departed.tBalance + departed.externalSettlementsPoints === 0,
    "departure broke zero-sum conservation",
  );
});

Deno.test("fixed display seats persist independently from active and ranked order", () => {
  for (let count = 2; count <= 12; count++) {
    const ids = Array.from({ length: count }, (_, index) => `p${index}`);
    const seats = [...ids].reverse();
    const created = createPointsState({
      currency: "PKR",
      pointValueMinor: 2000,
      tPerPlayer: 0,
      players: ids.map((id) => ({ id, name: id })),
      seatOrder: seats,
    });
    assert(
      created.seatOrder.join(",") === seats.join(","),
      `fixed seats changed for ${count} players`,
    );
    assert(
      seats.every((id, index) => created.seatNumbers[id] === index + 1),
      `seat labels did not follow the server opening order for ${count} players`,
    );
  }

  const boundary = run(
    createPointsState({
      currency: "PKR",
      pointValueMinor: 2000,
      tPerPlayer: 0,
      players: ["a", "b", "c"].map((id) => ({ id, name: id })),
      seatOrder: ["c", "b", "a"],
    }),
    { type: "settle_frame" },
  );
  const departed = reducePoints(boundary, {
    type: "depart_player",
    playerId: "b",
  });
  const joined = reducePoints(departed, {
    type: "join_player",
    player: { id: "d", name: "D" },
  });
  assert(
    joined.seatOrder.join(",") === "c,b,a,d" &&
      joined.frameOrder.join(",") === "c,a,d" &&
      joined.seatNumbers.d === joined.seatNumbers.b &&
      joined.seatNumbers.c === departed.seatNumbers.c &&
      joined.seatNumbers.a === departed.seatNumbers.a,
    "departure reordered a seat or joining player failed to append",
  );
  const legacy = structuredClone(
    createPointsState({
      currency: "PKR",
      pointValueMinor: 2000,
      tPerPlayer: 0,
      players: ["a", "b", "c"].map((id) => ({ id, name: id })),
      seatOrder: ["c", "b", "a"],
    }),
  );
  delete (legacy as Partial<PointsState>).seatNumbers;
  validatePointsState(legacy);
  assert(
    new Set(
      legacy.players.filter((player) => player.active).map((player) =>
        legacy.seatNumbers[player.id]
      ),
    ).size === legacy.players.filter((player) => player.active).length,
    "legacy Points snapshot did not recover unique active fixed seats",
  );
});

Deno.test("a departed historical player does not consume the 12-active-player limit", () => {
  const players = Array.from({ length: 12 }, (_, index) => `p${index}`);
  const atBoundary = run(state(players), { type: "settle_frame" });
  const departed = reducePoints(atBoundary, {
    type: "depart_player",
    playerId: "p11",
  });
  const joined = reducePoints(departed, {
    type: "join_player",
    player: { id: "replacement", name: "Replacement" },
  });
  assert(
    joined.players.length === 13 &&
      joined.players.filter((player) => player.active).length === 12,
    "historical departures must be retained while enforcing 12 active players",
  );
  assert(
    joined.seatNumbers.replacement === departed.seatNumbers.p11 &&
      new Set(
          joined.players.filter((player) => player.active).map((player) =>
            joined.seatNumbers[player.id]
          ),
        ).size === 12,
    "a joining player did not reuse the vacant fixed seat within 1–12",
  );
  const started = reducePoints(joined, { type: "start_next_frame" });
  assert(
    started.frameOrder.includes("replacement") &&
      !started.frameOrder.includes("p11"),
    "next frame order did not replace the departed player",
  );
});

Deno.test("invalid roster, currency, out-of-range foul, unknown event, and forged state are rejected", () => {
  assertThrowsCode(
    () =>
      createPointsState({
        currency: "PKR",
        pointValueMinor: 1,
        tPerPlayer: 0,
        players: [{ id: "a", name: "A" }],
      }),
    "player_limit",
  );
  assertThrowsCode(
    () =>
      createPointsState({
        currency: "PKR",
        pointValueMinor: 1,
        tPerPlayer: 0,
        players: Array.from(
          { length: 13 },
          (_, i) => ({ id: String(i), name: String(i) }),
        ),
      }),
    "player_limit",
  );
  assertThrowsCode(
    () =>
      createPointsState({
        currency: "P",
        pointValueMinor: 1,
        tPerPlayer: 0,
        players: [{ id: "a", name: "A" }, { id: "b", name: "B" }],
      }),
    "invalid_currency",
  );
  assertThrowsCode(
    () =>
      reducePoints(state(["a", "b"]), {
        type: "verified_foul",
        offenderId: "a",
        penalty: 3,
      }),
    "invalid_foul",
  );
  assertThrowsCode(
    () =>
      reducePoints(
        state(["a", "b"]),
        {
          type: "client_set_balance",
          playerId: "a",
          balance: 100,
        } as unknown as PointsAction,
      ),
    "invalid_action",
  );
  assertThrowsCode(
    () =>
      reducePoints(
        state(["a", "b"]),
        {
          type: "verified_score",
          playerId: "a",
          points: 1,
          balance: 500,
        } as unknown as PointsAction,
      ),
    "invalid_action",
  );
  const forged = state(["a", "b"]);
  forged.players[0].balance = 1;
  assertThrowsCode(() => validatePointsState(forged), "zero_sum_violation");
});

function match(
  ids = ["a", "b"],
  plannedFrames = 3,
  seatOrder = ids,
) {
  return createPointsMatchState({
    id: "points-match-1",
    createdBy: "owner",
    createdAtMs: 1_800_000_000_000,
    plannedFrames,
    currency: "PKR",
    pointValueMinor: 2000,
    tPerPlayer: 5,
    players: ids.map((id) => ({ id, name: id.toUpperCase() })),
    seatOrder,
  });
}

function command(s: ReturnType<typeof match>, action: unknown, index: number) {
  return reducePointsMatch(s, action, {
    nowMs: 1_800_000_000_000 + index,
    eventId: `event-${index}`,
  });
}

Deno.test("club-bill allocation only discounts negative liabilities and discloses shortfall", () => {
  const capped = allocatePointsClubBill("AED", 1000, {
    a: -1000,
    b: -10000,
    c: -10000,
    winner: 50000,
    zero: 0,
  });
  assert(
    capped.totalDeficits === 21000 && capped.creditsApplied === 0 &&
      capped.totalDiscount === 20000,
    "positive credits were included or the capped surplus was not shared",
  );
  assert(
    capped.amountDueByPlayer.a === 0 && capped.amountDueByPlayer.b === 500 &&
      capped.amountDueByPlayer.c === 500 &&
      !("winner" in capped.amountDueByPlayer) &&
      !("zero" in capped.amountDueByPlayer),
    "capped equal redistribution or eligible-player filtering was wrong",
  );

  const example = allocatePointsClubBill("AED", 400, {
    a: -100,
    b: -700,
    winner: 5000,
  });
  assert(
    example.amountDueByPlayer.a === 0 && example.amountDueByPlayer.b === 400,
    "approved two-player surplus example did not cap A and redistribute to B",
  );

  const shortfall = allocatePointsClubBill("AED", 900, {
    a: -200,
    b: -500,
    winner: 10000,
    zero: 0,
  });
  assert(
    shortfall.totalShortfall === 200 && shortfall.totalDiscount === 0 &&
      shortfall.amountDueByPlayer.a === 200 &&
      shortfall.amountDueByPlayer.b === 500 &&
      shortfall.playerDetails.a.shortfall === 0 &&
      shortfall.playerDetails.b.shortfall === 0,
    "bill shortfall changed original payable amounts or charged creditors",
  );
});

Deno.test("positive club bill with no negative eligible debtor is an invariant violation", () => {
  assertThrowsCode(
    () => allocatePointsClubBill("AED", 1, { a: 500, b: 0, c: 100 }),
    "club_bill_invariant_violation",
  );
  const zeroBill = allocatePointsClubBill("AED", 0, { a: 500, b: 0 });
  assert(
    Object.keys(zeroBill.amountDueByPlayer).length === 0,
    "zero bill without a debtor should have an empty valid allocation",
  );
});

Deno.test("canonical match derives pot scoring, annotates flukes, and clears markers after non-pots", () => {
  let current = match();
  let result = command(current, { type: "set_fluke_marker", enabled: true }, 1);
  assert(result.ok, "fluke marker command was rejected");
  current = result.state;
  result = command(current, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, 2);
  assert(result.ok, "legal red pot was rejected");
  current = result.state;
  assert(
    current.ledger.currentFrameScores.a === 1,
    "pot points were not derived by the snooker reducer",
  );
  assert(
    (current.events[1].details.command as Record<string, unknown>)
      .isFluke === true,
    "armed marker was not applied as a fluke annotation",
  );
  assert(
    current.flukeArmed === false,
    "fluke marker survived a successful pot",
  );
  result = command(current, { type: "set_fluke_marker", enabled: true }, 3);
  assert(result.ok, "fluke marker could not be re-armed");
  result = command(
    result.state,
    { type: "shot", command: { type: "miss" } },
    4,
  );
  assert(result.ok, "miss was rejected");
  assert(
    result.state.turnOrder[result.state.turnIndex] === "b",
    "miss did not pass to the next active player",
  );
  assert(
    result.state.flukeArmed === false,
    "marker carried across a non-pot shot",
  );
  assert(
    result.state.ledger.currentFrameScores.a === 1,
    "miss caused an unintended deduction",
  );
});

Deno.test("canonical match rejects client balances, foul, replay, and multiple-red inputs", () => {
  const initial = match();
  const forged = command(initial, {
    type: "shot",
    command: { type: "pot", ball: "red" },
    score: 999,
  }, 1);
  assert(
    !forged.ok && forged.state.ledger.currentFrameScores.a === 0,
    "client score projection was accepted",
  );
  const unsupported = [
    { type: "verified_score", playerId: "a", points: 99 },
    { type: "shot", command: { type: "foul", penalty: 4 } },
    {
      type: "shot",
      command: {
        type: "pot_multiple_reds",
        annotations: ["fluke", "intentional"],
      },
    },
    { type: "shot", command: { type: "resolve_replay", choice: "replay" } },
  ];
  unsupported.forEach((action, index) => {
    assert(
      !command(initial, action, index + 10).ok,
      `unsupported action ${JSON.stringify(action)} was accepted`,
    );
  });
});

Deno.test("canonical foul decisions, free balls, touching-ball, and per-red annotations use Snooker outcomes", () => {
  let current = match(["a", "b"]);
  let result = command(current, {
    type: "shot",
    command: {
      type: "foul",
      kind: "failedToHitBallOn",
      automaticPenalty: 4,
      confirmedPenalty: 4,
      freeBallTaken: false,
    },
  }, 1);
  assert(result.ok, "standard foul was rejected");
  current = result.state;
  assert(
    current.ledger.currentFrameScores.a === -4 &&
      current.ledger.currentFrameScores.b === 0,
    "foul value was not debited exactly once from the offender",
  );
  assert(
    current.events[0].details.foulPenalty === 4 &&
      (current.events[0].details.frameScoreChanges as Record<string, number>)
          .a === -4,
    "derived foul deduction was not auditable",
  );
  assert(
    current.turnOrder[current.turnIndex] === "b",
    "foul did not pass turn",
  );

  let free = match(["a", "b"]);
  result = command(free, {
    type: "shot",
    command: {
      type: "foul",
      kind: "failedToHitBallOn",
      automaticPenalty: 4,
    },
  }, 2);
  assert(result.ok, "foul offering free-ball decision failed");
  free = result.state;
  result = command(free, {
    type: "shot",
    command: { type: "free_ball_decision", awarded: true },
  }, 3);
  assert(result.ok, "free-ball award decision failed");
  free = result.state;
  result = command(free, {
    type: "shot",
    command: { type: "free_ball_nomination", ball: "blue" },
  }, 4);
  assert(result.ok, "free-ball nomination failed");
  free = result.state;
  result = command(free, {
    type: "shot",
    command: { type: "pot", ball: "blue" },
  }, 5);
  assert(result.ok, "legal free-ball pot failed");
  assert(
    result.state.ledger.currentFrameScores.b === 1,
    "free-ball pot score was not derived from snooker rules",
  );

  let multiple = match(["a", "b"]);
  result = command(multiple, {
    type: "shot",
    command: {
      type: "multiple_reds",
      annotations: ["intentional", "fluke", "intentional"],
    },
  }, 6);
  assert(result.ok, "multiple annotated reds were rejected");
  multiple = result.state;
  assert(
    multiple.ledger.currentFrameScores.a === 3 &&
      (multiple.events[0].details.command as Record<string, unknown>)
          .annotations instanceof Array,
    "multiple-red scoring or individual annotations were lost",
  );

  const touching = match(["a", "b"]);
  result = command(touching, {
    type: "shot",
    command: { type: "touching_ball", ball: "red" },
  }, 7);
  assert(
    result.ok && result.state.table.frame.touchingBall === "red",
    "touching-ball observation was not retained",
  );
  result = command(result.state, {
    type: "shot",
    command: { type: "accidental_movement", isFoul: false, ball: "red" },
  }, 8);
  assert(
    result.ok && result.state.ledger.currentFrameScores.a === 0,
    "non-foul movement changed settlement",
  );
});

Deno.test("Foul and Miss replay accounting debits the giver on replay miss and credits them on replay foul", () => {
  const beginReplay = (baseId: number) => {
    let current = match(["a", "b"]);
    let result = command(current, {
      type: "shot",
      command: {
        type: "foul_and_miss",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
      },
    }, baseId);
    assert(result.ok, "Foul and Miss was rejected");
    current = result.state;
    result = command(current, {
      type: "shot",
      command: {
        type: "miss_resolution",
        choice: "replaceAndStrikerPlaysAgain",
      },
    }, baseId + 1);
    assert(result.ok, "replay choice was rejected");
    return result.state;
  };

  let missedReplay = beginReplay(20);
  assert(
    missedReplay.replayGiverId === "b" &&
      missedReplay.replayPotterId === "a" &&
      missedReplay.ledger.currentFrameScores.a === -4,
    "replay relationship or original foul debit was incorrect",
  );
  let result = command(missedReplay, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, 22);
  assert(result.ok, "replay pot failed");
  missedReplay = result.state;
  result = command(missedReplay, {
    type: "shot",
    command: { type: "miss" },
  }, 23);
  assert(result.ok, `replay miss failed: ${result.ok ? "" : result.error}`);
  assert(
    result.state.ledger.currentFrameScores.b === -1 &&
      result.state.ledger.currentFrameScores.a === -4 &&
      result.state.events.at(-1)?.details.replayAdjustment !== null,
    "replay miss did not withhold replay pots and deduct them from the giver",
  );
  assert(
    JSON.stringify(replayPointsMatch(result.state)) ===
      JSON.stringify(result.state),
    "replay miss settlement failed deterministic event replay",
  );

  let foulReplay = beginReplay(30);
  result = command(foulReplay, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, 32);
  assert(result.ok, "replay pot before foul failed");
  foulReplay = result.state;
  result = command(foulReplay, {
    type: "shot",
    command: {
      type: "foul",
      kind: "wrongBall",
      ballInvolved: "black",
      automaticPenalty: 7,
      confirmedPenalty: 7,
      freeBallTaken: false,
    },
  }, 33);
  assert(result.ok, "foul during replay was rejected");
  assert(
    result.state.ledger.currentFrameScores.b === 7 &&
      result.state.ledger.currentFrameScores.a === -4,
    `replay foul did not credit giver; A=${result.state.ledger.currentFrameScores.a}, B=${result.state.ledger.currentFrameScores.b}`,
  );
  assert(
    (result.state.events.at(-1)?.details.replayAdjustment as Record<
      string,
      unknown
    >)
      ?.type === "replay_foul_credit",
    "replay-foul adjustment was not recorded separately in the audit details",
  );
});

Deno.test("event snapshots support undo and deterministic replay", () => {
  let current = match();
  let result = command(current, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, 1);
  assert(result.ok, "first pot failed");
  current = result.state;
  result = command(current, {
    type: "shot",
    command: { type: "pot", ball: "yellow" },
  }, 2);
  assert(result.ok, "colour pot failed");
  current = result.state;
  result = reducePointsMatch(current, { type: "undo" }, {
    nowMs: 1_800_000_000_003,
    eventId: "undo-1",
  });
  assert(result.ok, "undo failed");
  current = result.state;
  assert(
    current.events.at(-1)?.undoesEventId === "event-2",
    "undo did not reference the latest shot",
  );
  assert(
    current.ledger.currentFrameScores.a === 1,
    "undo did not restore the prior player score",
  );
  assert(
    current.table.frame.awaitingColour &&
      !current.table.frame.coloursPhase,
    "undo did not restore the logical table state",
  );
  const replayed = replayPointsMatch(current);
  assert(
    JSON.stringify(replayed) === JSON.stringify(current),
    "event replay did not reconstruct the canonical state",
  );
  const tampered = structuredClone(current);
  tampered.events[0].details.pointsDerived = 99;
  const refused = reducePointsMatch(tampered, {
    type: "end_match",
    clubBillMinorUnits: 0,
  }, {
    nowMs: 1_800_000_000_004,
    eventId: "tamper-check",
  });
  assert(!refused.ok, "tampered Points event history was accepted");
});

Deno.test("break-off marks the already-recorded opening shot without creating a second shot", () => {
  let current = match();
  const shot = command(current, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, 1);
  assert(shot.ok, "opening shot was rejected");
  current = shot.state;
  const marker = command(current, {
    type: "mark_break_off",
    openingEventId: current.events[0].id,
  }, 2);
  assert(marker.ok, "break-off marker was rejected");
  current = marker.state;
  assert(
    current.events.length === 2 && current.events[0].type === "shot" &&
      current.events[1].type === "break_off",
    "break-off created a duplicate physical shot",
  );
  const duplicate = command(current, {
    type: "mark_break_off",
    openingEventId: current.events[0].id,
  }, 3);
  assert(!duplicate.ok, "opening break-off was marked twice");
  assert(
    JSON.stringify(replayPointsMatch(current)) === JSON.stringify(current),
    "break-off audit did not replay",
  );
});

Deno.test("completed table settles one multi-player frame; rates, roster and manual end are boundary-only", () => {
  let current = match(["a", "b", "c"], 1);
  const invalidRate = command(current, {
    type: "change_rates",
    pointValueMinor: 3000,
    tPerPlayer: 2,
  }, 1);
  assert(!invalidRate.ok, "rate change was accepted mid-frame");
  let eventIndex = 2;
  const shoot = (ball: string) => {
    const result = command(current, {
      type: "shot",
      command: { type: "pot", ball },
    }, eventIndex++);
    if (!result.ok) {
      throw new Error(`legal ${ball} pot was rejected: ${result.error}`);
    }
    current = result.state;
  };
  for (let red = 0; red < 15; red++) {
    shoot("red");
    shoot("black");
  }
  for (const colour of ["yellow", "green", "brown", "blue", "pink", "black"]) {
    shoot(colour);
  }
  assert(
    current.ledger.frameBoundary && current.ledger.history.length === 1,
    "frame ledger did not settle at table completion",
  );
  assert(
    current.ledger.history[0].pointValueMinor === 2000,
    "frame history lost the applicable point rate",
  );
  assert(
    current.ledger.currentFrameScores.a === 147,
    "full snooker frame score was not attributed to the active player",
  );
  assert(
    current.ledger.players.reduce(
          (sum, player) => sum + (player.active ? player.balance : 0),
          0,
        ) + current.ledger.tBalance === 0,
    "frame settlement did not preserve player-plus-T zero sum",
  );
  assert(
    !current.ledger.matchEnded,
    "planned frame count automatically ended the match",
  );
  const departedDebtor = command(current, {
    type: "depart_player",
    playerId: "c",
  }, eventIndex++);
  assert(
    departedDebtor.ok,
    "negative-balance debtor could not settle on departure",
  );
  const invalidBill = command(departedDebtor.state, {
    type: "end_match",
    clubBillMinorUnits: 1,
  }, eventIndex++);
  assert(
    !invalidBill.ok &&
      invalidBill.error.includes("Club-bill invariant violation"),
    "positive bill without an active debtor did not reject as an invariant violation",
  );
  const manualEnd = command(current, {
    type: "end_match",
    clubBillMinorUnits: 1000,
  }, eventIndex++);
  assert(
    manualEnd.ok && manualEnd.state.ledger.matchEnded &&
      manualEnd.state.clubBillMinorUnits === 1000 &&
      manualEnd.state.clubBillCurrency === "PKR",
    "manual end at the boundary was rejected",
  );
  assert(
    manualEnd.state.clubBillAllocation?.creditsApplied === 0 &&
      manualEnd.state.clubBillAllocation.totalShortfall === 0 &&
      manualEnd.state.clubBillAllocation.amountDueByPlayer.c === 1000,
    "final bill did not allocate only to the negative historical balance while excluding T",
  );
  assert(
    JSON.stringify(replayPointsMatch(manualEnd.state)) ===
      JSON.stringify(manualEnd.state),
    "final bill event/allocation did not replay identically",
  );
  const changed = command(current, {
    type: "change_rates",
    pointValueMinor: 3000,
    tPerPlayer: 2,
  }, eventIndex++);
  assert(
    changed.ok && changed.state.ledger.currency === "PKR",
    "boundary rate change failed or changed currency",
  );
  const joined = command(changed.state, {
    type: "join_player",
    player: { id: "d", name: "D" },
  }, eventIndex++);
  assert(
    joined.ok &&
      joined.state.ledger.players.find((p) => p.id === "d")?.balance === 0,
    "boundary join did not start at zero",
  );
  const departed = command(joined.state, {
    type: "depart_player",
    playerId: "c",
  }, eventIndex++);
  assert(departed.ok, "boundary departure was rejected");
  assert(
    departed.state.ledger.players.find((p) => p.id === "c")?.balance === 0,
    "departing player's active bank was not cleared",
  );
  assert(
    departed.state.ledger.departures.at(-1)?.moneyByCurrencyMinor.PKR ===
      -294000,
    "departure did not retain historical monetary settlement",
  );
  const nextFrame = command(
    departed.state,
    { type: "start_next_frame" },
    eventIndex++,
  );
  assert(
    nextFrame.ok && nextFrame.state.ledger.frame === 2,
    "next multi-player frame did not start",
  );
  assert(
    nextFrame.state.ledger.currentFrameScores.d === 0,
    "joining player did not enter next frame's scorecard",
  );
  const ended = command(nextFrame.state, {
    type: "end_match",
    clubBillMinorUnits: 0,
  }, eventIndex++);
  assert(!ended.ok, "match ended away from a frame boundary");
  const replayed = replayPointsMatch(nextFrame.state);
  assert(
    JSON.stringify(replayed) === JSON.stringify(nextFrame.state),
    "complete roster/rate/frame history failed replay",
  );
});

Deno.test("next Points frame starts with a valid isolated Snooker snapshot", () => {
  let current = match(["a", "b", "c"], 3, ["a", "b", "c"]);
  let eventIndex = 1;
  const miss = () => {
    const result = command(current, {
      type: "shot",
      command: { type: "miss" },
    }, eventIndex++);
    if (!result.ok) throw new Error(`turn pass failed: ${result.error}`);
    current = result.state;
  };
  const shoot = (ball: string) => {
    const result = command(current, {
      type: "shot",
      command: { type: "pot", ball },
    }, eventIndex++);
    if (!result.ok) {
      throw new Error(`legal ${ball} pot failed: ${result.error}`);
    }
    current = result.state;
  };
  miss();
  miss(); // Player c is the first scorer while a remains first in old order.
  for (let red = 0; red < 15; red++) {
    shoot("red");
    shoot("black");
  }
  for (const ball of ["yellow", "green", "brown", "blue", "pink", "black"]) {
    shoot(ball);
  }
  let result = command(current, { type: "start_next_frame" }, eventIndex++);
  if (!result.ok) throw new Error(`frame two did not start: ${result.error}`);
  current = result.state;
  assert(
    current.turnOrder[current.turnIndex] === "c" &&
      current.ledger.frameOrder[0] === "c" &&
      current.ledger.seatOrder.join(",") === "a,b,c",
    "prior frame leader did not open ahead of the previous rotation's next player while display seats stayed fixed",
  );
  result = command(current, {
    type: "shot",
    command: { type: "pot", ball: "red" },
  }, eventIndex++);
  if (!result.ok) throw new Error(`frame two shot failed: ${result.error}`);
  current = result.state;
  const replayed = replayPointsMatch(current);
  assert(
    JSON.stringify(replayed) === JSON.stringify(current),
    "frame-two event history did not reconstruct its fresh table",
  );
});
