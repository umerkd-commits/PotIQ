import {
  createCanonicalInitialSnapshot,
  findIdempotentRetry,
  type MatchRow,
  type Participant,
  type PlayerProfile,
  reduceCanonicalCommand,
  replayCanonicalEventsWithHash,
} from "./index.ts";
import { sha256Hex } from "./core.ts";

type Json = Record<string, unknown>;

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

function stable(value: unknown): string {
  if (Array.isArray(value)) return `[${value.map(stable).join(",")}]`;
  if (value !== null && typeof value === "object") {
    const row = value as Record<string, unknown>;
    return `{${
      Object.keys(row).sort().map((key) =>
        `${JSON.stringify(key)}:${stable(row[key])}`
      ).join(",")
    }}`;
  }
  return JSON.stringify(value);
}

const ids = [
  "10000000-0000-4000-8000-000000000001",
  "10000000-0000-4000-8000-000000000002",
  "10000000-0000-4000-8000-000000000003",
  "10000000-0000-4000-8000-000000000004",
];
const matchId = "20000000-0000-4000-8000-000000000001";

function roster(count = 2): Participant[] {
  return ids.slice(0, count).map((user_id, index) => ({
    user_id,
    role: index === 0 ? "scorer" : "participant",
    approval_status: "approved",
    joined_at: `2026-12-06T10:0${index}:00.000Z`,
  }));
}

function profiles(count = 4): PlayerProfile[] {
  return ids.slice(0, count).map((id, index) => ({
    id,
    display_name: `Player ${index + 1}`,
  }));
}

function match(mode: string, settings: Record<string, unknown>): MatchRow {
  return {
    id: matchId,
    created_by: ids[0],
    manager_id: ids[0],
    game_mode: mode,
    status: "joining",
    settings,
    initial_snapshot: {},
    sequence_no: 1,
  };
}

Deno.test("server-owned opening state supports each configured live mode", () => {
  const scenarios: Array<[string, Record<string, unknown>, number]> = [
    ["snooker_standard", { bestOf: 3 }, 2],
    ["snooker_doubles_v1", { bestOf: 5 }, 4],
    ["snooker_doubles_v2", { bestOf: 5 }, 4],
    ["century", {
      targetMode: "common",
      commonTarget: 100,
      redInPlay: true,
    }, 2],
    ["team_century", {
      target: 100,
      redInPlay: true,
      teamAName: "A",
      teamBName: "B",
      teamByPlayer: { [ids[0]]: "a", [ids[1]]: "b" },
    }, 2],
    ["shootout", { bestOf: 3, durationMinutes: null }, 2],
    ["points", {
      plannedFrames: 5,
      currency: "AED",
      pointValueMinor: 100,
      tPerPlayer: 5,
    }, 3],
  ];
  for (const [mode, settings, count] of scenarios) {
    const initial = createCanonicalInitialSnapshot(
      match(mode, settings),
      roster(count),
      profiles(),
      1_700_000_000_000,
    );
    assert(
      initial !== null && typeof initial === "object",
      `${mode} state missing`,
    );
    assert(
      (initial as Record<string, unknown>).events instanceof Array,
      `${mode} has no event log`,
    );
  }
});

Deno.test("server excludes viewers, uses profile names, and rejects missing configuration", () => {
  const approved = [
    ...roster(2),
    {
      user_id: ids[2],
      role: "viewer" as const,
      approval_status: "approved" as const,
      joined_at: "2026-12-06T10:03:00.000Z",
    },
  ];
  const initial = createCanonicalInitialSnapshot(
    match("snooker_standard", { bestOf: 1 }),
    approved,
    profiles(),
  ) as Record<string, unknown>;
  assert(
    (initial.playerIds as string[]).length === 2,
    "viewer consumed a game slot",
  );
  assert(
    (initial.playerIds as string[]).includes(ids[0]),
    "database player identity was not retained",
  );
  let rejected = false;
  try {
    createCanonicalInitialSnapshot(
      match("snooker_standard", {}),
      roster(),
      profiles(),
    );
  } catch {
    rejected = true;
  }
  assert(rejected, "mode setup silently invented a best-of value");
});

Deno.test("roster-dependent setup is manager supplied and complete at start", () => {
  const individual = createCanonicalInitialSnapshot(
    match("century", { targetMode: "individual", redInPlay: true }),
    roster(2),
    profiles(),
    Date.now(),
    { targets: { [ids[0]]: 100, [ids[1]]: 150 } },
  ) as Record<string, unknown>;
  assert(
    (individual.players as Array<Record<string, unknown>>).every((p) =>
      typeof p.target === "number"
    ),
    "individual targets were not embedded in the opening snapshot",
  );
  let teamIncompleteRejected = false;
  try {
    createCanonicalInitialSnapshot(
      match("team_century", {
        target: 100,
        redInPlay: true,
        teamAName: "A",
        teamBName: "B",
      }),
      roster(2),
      profiles(),
    );
  } catch {
    teamIncompleteRejected = true;
  }
  assert(
    teamIncompleteRejected,
    "Team Century invented player team assignment",
  );
});

Deno.test("canonical event reconstruction verifies Snooker, Century, Team Century and Shootout", async () => {
  const cases: Array<{
    mode: string;
    settings: Record<string, unknown>;
    count: number;
    command: Record<string, unknown>;
    nowMs: number;
  }> = [
    {
      mode: "snooker_standard",
      settings: { bestOf: 1 },
      count: 2,
      command: {
        type: "pot",
        ball: "red",
        alsoPottedBallOn: false,
        isFluke: false,
      },
      nowMs: 1_700_000_000_000,
    },
    {
      mode: "snooker_doubles_v1",
      settings: { bestOf: 1 },
      count: 4,
      command: {
        type: "pot",
        ball: "red",
        alsoPottedBallOn: false,
        isFluke: false,
      },
      nowMs: 1_700_000_000_000,
    },
    {
      mode: "century",
      settings: { targetMode: "common", commonTarget: 100, redInPlay: true },
      count: 2,
      command: { type: "pot", ball: "red" },
      nowMs: 1_700_000_000_000,
    },
    {
      mode: "team_century",
      settings: {
        target: 100,
        redInPlay: true,
        teamAName: "A",
        teamBName: "B",
        teamByPlayer: { [ids[0]]: "a", [ids[1]]: "b" },
      },
      count: 2,
      command: { type: "miss" },
      nowMs: 1_700_000_000_000,
    },
    {
      mode: "shootout",
      settings: { bestOf: 1, durationMinutes: null },
      count: 2,
      command: {
        type: "shot",
        action: {
          type: "pot",
          ball: "red",
          alsoPottedBallOn: false,
          isFluke: false,
        },
      },
      nowMs: 1_700_000_000_000,
    },
    {
      mode: "points",
      settings: {
        plannedFrames: 3,
        currency: "AED",
        pointValueMinor: 100,
        tPerPlayer: 5,
      },
      count: 3,
      command: { type: "shot", command: { type: "miss" } },
      nowMs: 1_700_000_000_000,
    },
  ];
  for (const item of cases) {
    const opening = createCanonicalInitialSnapshot(
      match(item.mode, item.settings),
      roster(item.count),
      profiles(),
      item.nowMs,
    );
    const eventKey = crypto.randomUUID();
    const reduced = reduceCanonicalCommand(
      item.mode,
      opening,
      item.command,
      eventKey,
      item.nowMs + 1,
      true,
    );
    if (item.mode === "snooker_doubles_v1") {
      const doublesFrame =
        (reduced.snapshot as { frame: Record<string, unknown> }).frame;
      const scores = doublesFrame.scores as number[];
      const contributions = doublesFrame.contributions as number[];
      assert(
        scores.length === 2 && scores.reduce((a, b) => a + b, 0) === 1 &&
          contributions.length === 4 && contributions.reduce((a, b) =>
              a + b, 0) === 1 &&
          doublesFrame.currentBreak === 1,
        "Doubles pot must credit one team score, one player contribution, and one break point",
      );
      let undo: ReturnType<typeof reduceCanonicalCommand>;
      try {
        undo = reduceCanonicalCommand(
          item.mode,
          reduced.snapshot,
          { type: "undo" },
          crypto.randomUUID(),
          item.nowMs + 2,
          true,
        );
      } catch (error) {
        const frame =
          (reduced.snapshot as { frame: Record<string, unknown> }).frame;
        throw new Error(
          `${
            error instanceof Error ? error.message : "Undo failed"
          }; score projection=${
            stable({
              scores: frame.scores,
              contributions: frame.contributions,
              currentBreak: frame.currentBreak,
              frameHighestBreak: frame.frameHighestBreak,
            })
          }`,
        );
      }
      assert(
        undo.audit.type === "undo",
        "Doubles V1 failed to undo a canonical pot",
      );
    }
    const startedAt = await sha256Hex(stable(opening));
    const record = {
      ...match(item.mode, item.settings),
      status: "live",
      initial_snapshot: opening,
      sequence_no: 4,
    };
    const events = [
      {
        sequence_no: 1,
        event_type: "match_created",
        payload: { mode: item.mode },
      },
      {
        sequence_no: 2,
        event_type: "manager_handover",
        payload: {
          previous_manager_id: ids[0],
          new_manager_id: ids[1],
        },
      },
      {
        sequence_no: 3,
        event_type: "match_started",
        payload: { snapshot_sha256: startedAt },
      },
      {
        sequence_no: 4,
        event_type: "scoring_action",
        idempotency_key: eventKey,
        created_at: new Date(item.nowMs + 1).toISOString(),
        payload: {
          command: { request: item.command, command: reduced.command },
          audit: reduced.audit,
        },
      },
    ];
    const replayed = await replayCanonicalEventsWithHash(record, events);
    assert(
      stable(replayed) === stable(reduced.snapshot),
      `${item.mode} replay diverged`,
    );
  }
});

Deno.test("canonical Snooker undo stores the undo command and replays the correction", async () => {
  const settings = { bestOf: 1 };
  const initial = createCanonicalInitialSnapshot(
    match("snooker_standard", settings),
    roster(2),
    profiles(),
    1_700_000_000_000,
  );
  const pot = reduceCanonicalCommand(
    "snooker_standard",
    initial,
    {
      type: "pot",
      ball: "red",
      alsoPottedBallOn: false,
      isFluke: false,
    },
    "50000000-0000-4000-8000-000000000021",
    1_700_000_000_001,
    true,
  );
  const undo = reduceCanonicalCommand(
    "snooker_standard",
    pot.snapshot,
    { type: "undo" },
    "50000000-0000-4000-8000-000000000022",
    1_700_000_000_002,
    true,
  );
  assert(
    undo.command.type === "undo",
    "trusted event payload must preserve the requested undo operation",
  );
  const startHash = await sha256Hex(stable(initial));
  const auditRows = [pot, undo].map((reduced, index) => ({
    sequence_no: index + 3,
    event_type: "scoring_action",
    idempotency_key: index === 0
      ? "50000000-0000-4000-8000-000000000021"
      : "50000000-0000-4000-8000-000000000022",
    created_at: new Date(1_700_000_000_001 + index).toISOString(),
    payload: {
      command: {
        request: index === 0
          ? {
            type: "pot",
            ball: "red",
            alsoPottedBallOn: false,
            isFluke: false,
          }
          : { type: "undo" },
        command: reduced.command,
      },
      audit: reduced.audit,
    },
  }));
  const rows: Json[] = [
    {
      sequence_no: 1,
      event_type: "match_created",
      payload: { mode: "snooker_standard" },
    },
    {
      sequence_no: 2,
      event_type: "match_started",
      payload: { snapshot_sha256: startHash },
    },
    ...auditRows,
  ];
  const record = {
    ...match("snooker_standard", settings),
    status: "live",
    initial_snapshot: initial,
    sequence_no: rows.length,
  };
  const replayed = await replayCanonicalEventsWithHash(record, rows);
  assert(
    stable(replayed) === stable(undo.snapshot),
    "Snooker undo did not rebuild from its persisted event command",
  );
});

Deno.test("Points server replay preserves settlement plus atomic boundary joins and departures", async () => {
  const settings = {
    plannedFrames: 2,
    currency: "AED",
    pointValueMinor: 100,
    tPerPlayer: 5,
  };
  const opening = createCanonicalInitialSnapshot(
    match("points", settings),
    roster(3),
    profiles(),
    1_700_000_000_000,
  );
  let state = opening;
  let nowMs = 1_700_000_000_001;
  const records: Array<{
    id: string;
    request: Record<string, unknown>;
    command: Record<string, unknown>;
    audit: Record<string, unknown>;
  }> = [];
  const commit = (
    request: Record<string, unknown>,
    allowRosterChange = false,
  ): void => {
    const id = crypto.randomUUID();
    const reduced = reduceCanonicalCommand(
      "points",
      state,
      request,
      id,
      nowMs++,
      true,
      allowRosterChange,
    );
    records.push({
      id,
      request,
      command: reduced.command,
      audit: reduced.audit,
    });
    state = reduced.snapshot;
  };
  for (let red = 0; red < 15; red++) {
    commit({ type: "shot", command: { type: "pot", ball: "red" } });
    commit({ type: "shot", command: { type: "pot", ball: "black" } });
  }
  for (const ball of ["yellow", "green", "brown", "blue", "pink", "black"]) {
    commit({ type: "shot", command: { type: "pot", ball } });
  }
  assert(
    (state as unknown as { ledger: { frameBoundary: boolean } }).ledger
      .frameBoundary,
    "Points reducer did not reach a frame boundary",
  );
  commit({
    type: "join_player",
    player: { id: ids[3], name: "Player 4" },
  }, true);
  commit({ type: "depart_player", playerId: ids[2] }, true);
  const startedAt = await sha256Hex(stable(opening));
  const events = [
    {
      sequence_no: 1,
      event_type: "match_created",
      payload: { mode: "points" },
    },
    {
      sequence_no: 2,
      event_type: "match_started",
      payload: { snapshot_sha256: startedAt },
    },
    ...records.map((record, index) => ({
      sequence_no: index + 3,
      event_type: "scoring_action",
      idempotency_key: record.id,
      created_at: new Date(
        record.audit.atMs as number,
      ).toISOString(),
      payload: {
        command: { request: record.request, command: record.command },
        audit: record.audit,
      },
    })),
  ];
  const finalMatch = {
    ...match("points", settings),
    status: "live",
    initial_snapshot: opening,
    sequence_no: events.length,
  };
  const replayed = await replayCanonicalEventsWithHash(finalMatch, events);
  assert(
    stable(replayed) === stable(state),
    "Points replay diverged after roster settlement",
  );
  const ledger = (replayed as unknown as {
    ledger: {
      players: Array<{ id: string; active: boolean; balance: number }>;
    };
  }).ledger;
  assert(
    ledger.players.find((player) => player.id === ids[3])?.balance === 0,
    "joined player did not start at zero",
  );
  assert(
    !ledger.players.find((player) => player.id === ids[2])?.active,
    "departed player remains active",
  );
});

Deno.test("Points appends pot, foul, replay, and annotated multi-red events with idempotent replay", async () => {
  const opening = createCanonicalInitialSnapshot(
    match("points", {
      plannedFrames: 3,
      currency: "AED",
      pointValueMinor: 100,
      tPerPlayer: 5,
    }),
    roster(3),
    profiles(),
    1_700_000_000_000,
  );
  const run = async (
    commands: Array<Record<string, unknown>>,
    branchName: string,
  ): Promise<{ state: Record<string, unknown>; rows: Json[] }> => {
    let state = opening;
    let now = 1_700_000_000_001;
    const records: Array<{
      id: string;
      request: Record<string, unknown>;
      command: Record<string, unknown>;
      audit: Record<string, unknown>;
    }> = [];
    for (const request of commands) {
      const id = crypto.randomUUID();
      const applied = reduceCanonicalCommand(
        "points",
        state,
        request,
        id,
        now++,
        true,
      );
      assert(!applied.complete, `${branchName} unexpectedly completed`);
      state = applied.snapshot as typeof opening;
      records.push({
        id,
        request,
        command: applied.command,
        audit: applied.audit,
      });
    }
    const snapshotHash = await sha256Hex(stable(opening));
    const rows: Json[] = [
      {
        sequence_no: 1,
        event_type: "match_created",
        payload: { mode: "points" },
      },
      {
        sequence_no: 2,
        event_type: "match_started",
        payload: { snapshot_sha256: snapshotHash },
      },
      ...records.map((record, index) => ({
        sequence_no: index + 3,
        event_type: "scoring_action",
        id: `30000000-0000-4000-8000-${String(index + 1).padStart(12, "0")}`,
        idempotency_key: record.id,
        created_at: new Date(record.audit.atMs as number).toISOString(),
        actor_id: ids[0],
        payload: {
          command: { request: record.request, command: record.command },
          audit: record.audit,
        },
      })),
    ];
    const finalMatch = {
      ...match("points", {
        plannedFrames: 3,
        currency: "AED",
        pointValueMinor: 100,
        tPerPlayer: 5,
      }),
      status: "live",
      initial_snapshot: opening,
      sequence_no: rows.length,
    };
    const replayed = await replayCanonicalEventsWithHash(finalMatch, rows);
    assert(stable(replayed) === stable(state), `${branchName} did not replay`);
    return { state, rows };
  };

  const potAndFoul = await run([
    { type: "shot", command: { type: "pot", ball: "red" } },
    {
      type: "shot",
      command: {
        type: "foul",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
        confirmedPenalty: 4,
        freeBallTaken: false,
      },
    },
  ], "pot/foul");
  const multiRed = await run([{
    type: "shot",
    command: {
      type: "multiple_reds",
      annotations: ["intentional", "fluke", "intentional"],
    },
  }], "multi-red");
  const replay = await run([
    {
      type: "shot",
      command: {
        type: "foul_and_miss",
        kind: "failedToHitBallOn",
        automaticPenalty: 4,
      },
    },
    {
      type: "shot",
      command: {
        type: "miss_resolution",
        choice: "replaceAndStrikerPlaysAgain",
      },
    },
    { type: "shot", command: { type: "pot", ball: "red" } },
    { type: "shot", command: { type: "miss" } },
  ], "replay");
  const multiRedState = multiRed.state as unknown as {
    ledger: { currentFrameScores: Record<string, number>; seatOrder: string[] };
    turnOrder: string[];
    turnIndex: number;
  };
  const openingPlayer = multiRedState.turnOrder[multiRedState.turnIndex];
  assert(
    multiRedState.ledger.currentFrameScores[openingPlayer] === 3,
    "mixed multiple-red shot did not preserve its three-point outcome",
  );
  assert(
    multiRedState.ledger.seatOrder.join(",") ===
      (opening.ledger as unknown as { seatOrder: string[] }).seatOrder
        .join(","),
    "shared Points event replay changed the server-assigned opening seats",
  );
  const repeatedRequest = findIdempotentRetry(
    potAndFoul.rows,
    ids[0],
    String(potAndFoul.rows[2].idempotency_key),
    { type: "shot", command: { type: "pot", ball: "red" } },
  );
  assert(
    repeatedRequest.kind === "duplicate",
    "same Points request was not recognized as an idempotent retry",
  );
  const reusedKey = findIdempotentRetry(
    potAndFoul.rows,
    ids[0],
    String(potAndFoul.rows[2].idempotency_key),
    { type: "shot", command: { type: "pot", ball: "black" } },
  );
  assert(
    reusedKey.kind === "conflict",
    "reused key with another Points command was not rejected",
  );

  for (
    const [action, label] of [
      [
        { type: "join_player", player: { id: ids[3], name: "Late" } },
        "join_player",
      ],
      [{ type: "depart_player", playerId: ids[2] }, "depart_player"],
    ] as const
  ) {
    let rejected = false;
    try {
      reduceCanonicalCommand(
        "points",
        opening,
        action,
        crypto.randomUUID(),
        1_700_000_000_010,
        true,
      );
    } catch {
      rejected = true;
    }
    assert(rejected, `Points ${label} bypassed the atomic roster path`);
  }
  assert(
    replay.rows.length === 6,
    "replay history did not retain all separate events",
  );
});
