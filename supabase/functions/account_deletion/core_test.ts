import {
  constantTimeEqual,
  hasExplicitDeletionConsent,
  isValidProcessorRequest,
  mapRequestRow,
  parseDeletionAction,
  processDeletionRequest,
} from "./core.ts";

function assert(condition: boolean, message: string): void {
  if (!condition) throw new Error(message);
}

Deno.test("only submit and status actions are accepted", () => {
  assert(
    parseDeletionAction({ action: "submit" }) === "submit",
    "submit was rejected",
  );
  assert(
    parseDeletionAction({ action: "status" }) === "status",
    "status was rejected",
  );
  assert(
    parseDeletionAction({ action: "delete_now" }) === null,
    "unsafe action was accepted",
  );
  assert(parseDeletionAction([]) === null, "array body was accepted");
});

Deno.test("deletion submission requires exact explicit consent", () => {
  assert(
    hasExplicitDeletionConsent({ confirmation: "DELETE" }),
    "exact consent was rejected",
  );
  assert(
    !hasExplicitDeletionConsent({ confirmation: "delete" }),
    "case-insensitive consent was accepted",
  );
  assert(!hasExplicitDeletionConsent({}), "missing consent was accepted");
});

Deno.test("request mapping accepts known states and rejects malformed or unknown state", () => {
  assert(
    mapRequestRow({
      request_id: "request-1",
      request_status: "policy_hold",
      submitted_at: "2026-12-06T00:00:00.000Z",
    })?.status === "policy_hold",
    "policy-hold status was not preserved for the account owner",
  );
  const row = mapRequestRow({
    request_id: "request-1",
    request_status: "pending",
    submitted_at: "2026-12-06T00:00:00Z",
  });
  assert(row?.id === "request-1", "valid request was not mapped");
  assert(row?.status === "pending", "status was not mapped");
  assert(
    mapRequestRow({
      request_id: "x",
      request_status: "deleted",
      submitted_at: "now",
    }) === null,
    "unknown status was accepted",
  );
  assert(
    mapRequestRow({ request_id: "x", request_status: "pending" }) === null,
    "missing timestamp was accepted",
  );
});

Deno.test("processor request requires a UUID and idempotency event key", () => {
  assert(
    isValidProcessorRequest({
      action: "process",
      request_id: "123e4567-e89b-42d3-a456-426614174000",
      event_key: "request-123:policy-v1",
    }),
    "valid processor request was rejected",
  );
  assert(
    !isValidProcessorRequest({
      action: "process",
      request_id: "1",
      event_key: "x",
    }),
    "malformed request was accepted",
  );
  assert(
    !isValidProcessorRequest({
      action: "delete_now",
      request_id: "123e4567-e89b-42d3-a456-426614174000",
      event_key: "x",
    }),
    "unrecognized destructive action was accepted",
  );
});

Deno.test("no-history account is deleted through Auth Admin then audited exactly once", async () => {
  const calls: string[] = [];
  const outcome = await processDeletionRequest("request-1", "op-1", {
    preflight() {
      calls.push("preflight");
      return Promise.resolve({
        status: "pending",
        userId: "user-1",
        blockers: [],
      });
    },
    hold() {
      calls.push("hold");
      return Promise.resolve();
    },
    deleteAuthUser(userId) {
      calls.push(`delete:${userId}`);
      return Promise.resolve();
    },
    complete(requestId, eventKey) {
      calls.push(`complete:${requestId}:${eventKey}`);
      return Promise.resolve();
    },
  });
  assert(outcome === "completed", "no-history account was not processed");
  assert(
    calls.join(",") === "preflight,delete:user-1,complete:request-1:op-1",
    "processor order was not safe or exactly once",
  );
});

Deno.test("account with match history is held and no deletion is attempted", async () => {
  const calls: string[] = [];
  const outcome = await processDeletionRequest("request-2", "op-2", {
    preflight() {
      return Promise.resolve({
        status: "pending",
        userId: "user-2",
        blockers: [{ code: "standard_match_participation", count: 1 }],
      });
    },
    hold(requestId, eventKey, blockers) {
      calls.push(`hold:${requestId}:${eventKey}:${blockers.length}`);
      return Promise.resolve();
    },
    deleteAuthUser() {
      calls.push("delete");
      return Promise.resolve();
    },
    complete() {
      calls.push("complete");
      return Promise.resolve();
    },
  });
  assert(outcome === "policy_hold", "history account was not held");
  assert(
    calls.join(",") === "hold:request-2:op-2:1",
    "held account triggered irreversible work",
  );
});

Deno.test("rejected requests cannot reach Auth Admin", async () => {
  let deleted = false;
  let rejected = false;
  try {
    await processDeletionRequest("request-rejected", "op-rejected", {
      preflight: () =>
        Promise.resolve({
          status: "rejected",
          userId: "user-rejected",
          blockers: [],
        }),
      hold: () => Promise.resolve(),
      deleteAuthUser: () => {
        deleted = true;
        return Promise.resolve();
      },
      complete: () => Promise.resolve(),
    });
  } catch {
    rejected = true;
  }
  assert(rejected, "rejected request was not rejected by processor");
  assert(!deleted, "rejected request reached Auth Admin");
});

Deno.test("retry finalizes an already-removed account without repeating deletion", async () => {
  let deleted = false;
  let finalized = false;
  const outcome = await processDeletionRequest("request-retry", "op-retry", {
    preflight: () =>
      Promise.resolve({
        status: "pending",
        userId: null,
        blockers: [],
      }),
    hold: () => Promise.resolve(),
    deleteAuthUser: () => {
      deleted = true;
      return Promise.resolve();
    },
    complete: () => {
      finalized = true;
      return Promise.resolve();
    },
  });
  assert(outcome === "completed", "retry did not complete the request");
  assert(!deleted, "retry repeated account deletion");
  assert(finalized, "retry did not finalize the audit row");
});

Deno.test("Auth Admin failure never finalizes request as completed", async () => {
  let finalized = false;
  let failed = false;
  try {
    await processDeletionRequest("request-failed", "op-failed", {
      preflight: () =>
        Promise.resolve({
          status: "pending",
          userId: "user-failed",
          blockers: [],
        }),
      hold: () => Promise.resolve(),
      deleteAuthUser: () =>
        Promise.reject(new Error("synthetic Auth Admin failure")),
      complete: () => {
        finalized = true;
        return Promise.resolve();
      },
    });
  } catch {
    failed = true;
  }
  assert(failed, "Auth Admin failure was swallowed");
  assert(!finalized, "failed deletion was marked completed");
});

Deno.test("processor secret comparison handles matches and mismatches", () => {
  assert(
    constantTimeEqual("processor-token", "processor-token"),
    "matching secret was rejected",
  );
  assert(
    !constantTimeEqual("processor-token", "processor-tokeN"),
    "different secret was accepted",
  );
  assert(
    !constantTimeEqual("short", "longer"),
    "different length secret was accepted",
  );
});
