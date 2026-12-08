import { handleRankingsRequest } from "./index.ts";

function assert(condition: boolean, message: string): asserts condition {
  if (!condition) throw new Error(message);
}

const config = {
  baseUrl: "http://127.0.0.1:54321",
  anonKey: "local-test-anon",
  serviceKey: "local-test-service",
};

async function withFetchStub<T>(
  stub: (url: URL, init?: RequestInit) => Response | Promise<Response>,
  run: () => Promise<T>,
): Promise<T> {
  const original = globalThis.fetch;
  globalThis.fetch = async (input, init) =>
    await stub(
      new URL(input instanceof Request ? input.url : input.toString()),
      init,
    );
  try {
    return await run();
  } finally {
    globalThis.fetch = original;
  }
}

Deno.test("rankings reject unauthenticated callers before loading results", async () => {
  const response = await handleRankingsRequest(
    new Request("http://localhost/rankings", {
      method: "POST",
      body: JSON.stringify({
        action: "leaderboard",
        category: "standard_snooker",
      }),
    }),
    config,
  );
  assert(response.status === 401, "Missing bearer token was accepted");
});

Deno.test("rankings require backend-verified Premium before service-role reads", async () => {
  const paths: string[] = [];
  const response = await withFetchStub((url) => {
    paths.push(url.pathname);
    if (url.pathname === "/auth/v1/user") {
      return Response.json({ id: "user-1" });
    }
    return new Response("denied", { status: 403 });
  }, () =>
    handleRankingsRequest(
      new Request("http://localhost/rankings", {
        method: "POST",
        headers: { authorization: "Bearer user-session" },
        body: JSON.stringify({
          action: "leaderboard",
          category: "standard_snooker",
        }),
      }),
      config,
    ));
  assert(response.status === 403, "Non-Premium caller was accepted");
  assert(
    !paths.some((path) => path.includes("live_matches")),
    "Results were loaded before Premium authorization",
  );
});

Deno.test("missing approved rating constants returns eligible counts without fabricated ratings", async () => {
  const response = await withFetchStub((url, init) => {
    if (url.pathname === "/auth/v1/user") {
      return Response.json({ id: "user-1" });
    }
    if (url.pathname === "/rest/v1/rpc/assert_rankings_access") {
      return new Response(null, { status: 204 });
    }
    if (url.pathname === "/rest/v1/live_matches") return Response.json([]);
    if (url.pathname.endsWith("/visible_live_ranking_matches")) {
      return Response.json([]);
    }
    if (url.pathname.endsWith("/visible_ranking_profiles")) {
      return Response.json([]);
    }
    if (url.pathname === "/rest/v1/potiq_elo_policy") return Response.json([]);
    throw new Error(
      `Unexpected rankings dependency: ${url.pathname} ${
        init?.method ?? "GET"
      }`,
    );
  }, () =>
    handleRankingsRequest(
      new Request("http://localhost/rankings", {
        method: "POST",
        headers: { authorization: "Bearer user-session" },
        body: JSON.stringify({ action: "leaderboard", category: "overall" }),
      }),
      config,
    ));
  assert(response.status === 200, "Eligibility response failed");
  const payload = await response.json();
  assert(
    payload.configured === false,
    "Unapproved Elo policy was treated as configured",
  );
  assert(
    payload.threshold === 5 && payload.established_threshold === 10 &&
      payload.eligible_matches === 0,
    "Approved public/established thresholds or count were not returned",
  );
  assert(
    Array.isArray(payload.leaderboard) && payload.leaderboard.length === 0,
    "Synthetic rankings were returned",
  );
});

Deno.test("configured ratings stay unavailable until publication verification is enabled", async () => {
  const response = await withFetchStub((url) => {
    if (url.pathname === "/auth/v1/user") {
      return Response.json({ id: "user-1" });
    }
    if (url.pathname === "/rest/v1/rpc/assert_rankings_access") {
      return new Response(null, { status: 204 });
    }
    if (url.pathname === "/rest/v1/live_matches") return Response.json([]);
    if (url.pathname.endsWith("/visible_live_ranking_matches")) {
      return Response.json([]);
    }
    if (url.pathname.endsWith("/visible_ranking_profiles")) {
      return Response.json([]);
    }
    if (url.pathname === "/rest/v1/potiq_elo_policy") {
      return Response.json([{
        initial_rating: 1200,
        provisional_k_factor: 32,
        k_factor: 24,
        established_match_threshold: 10,
        minimum_public_matches: 5,
        ratings_enabled: false,
      }]);
    }
    throw new Error(`Unexpected rankings dependency: ${url.pathname}`);
  }, () =>
    handleRankingsRequest(
      new Request("http://localhost/rankings", {
        method: "POST",
        headers: { authorization: "Bearer user-session" },
        body: JSON.stringify({
          action: "leaderboard",
          category: "standard_snooker",
        }),
      }),
      config,
    ));
  const payload = await response.json();
  assert(payload.configured === false, "Ratings escaped the verification gate");
  assert(
    payload.verification_pending === true,
    "Verification gate was not exposed",
  );
  assert(
    payload.threshold === 5 && payload.established_threshold === 10,
    "Separate public and established thresholds were not exposed",
  );
  assert(
    payload.leaderboard.length === 0,
    "Ratings were exposed before verification",
  );
  assert(
    payload.history.length === 0,
    "History was exposed before verification",
  );
});
