import { createCommercialAnalyticsHandler } from "./core.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`,
    );
  }
}

const now = Date.UTC(2026, 11, 7, 12);
const env = {
  analyticsToken: "unit-analytics-token",
  supabaseUrl: "http://supabase.local/",
  serviceRoleKey: "unit-service-role-key",
};
const authHeaders = {
  authorization: `Bearer ${env.serviceRoleKey}`,
  "x-potiq-commercial-analytics-token": env.analyticsToken,
  "content-type": "application/json",
};
const validWindow = {
  from: "2026-12-01T00:00:00Z",
  to: "2026-12-07T12:00:00Z",
};

Deno.test("analytics handler fails closed without configuration", async () => {
  const handler = createCommercialAnalyticsHandler({}, fetch, () => now);
  const response = await handler(
    new Request("http://localhost", { method: "POST" }),
  );
  assertEquals(response.status, 503);
  assertEquals(response.headers.get("cache-control"), "no-store");
});

Deno.test("analytics handler accepts only POST", async () => {
  const handler = createCommercialAnalyticsHandler(env, fetch, () => now);
  const response = await handler(
    new Request("http://localhost", { method: "GET" }),
  );
  assertEquals(response.status, 405);
});

Deno.test("analytics requires both server role and independent operator token", async () => {
  let called = false;
  const handler = createCommercialAnalyticsHandler(env, () => {
    called = true;
    return Promise.resolve(Response.json({}));
  }, () => now);

  const missing = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: { authorization: `Bearer ${env.serviceRoleKey}` },
      body: JSON.stringify(validWindow),
    }),
  );
  assertEquals(missing.status, 401);
  const incorrect = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: {
        authorization: `Bearer ${env.serviceRoleKey}`,
        "x-potiq-commercial-analytics-token": "incorrect",
      },
      body: JSON.stringify(validWindow),
    }),
  );
  assertEquals(incorrect.status, 401);
  assertEquals(called, false);
});

Deno.test("analytics accepts only a bounded timestamp window, no user filters", async () => {
  let called = false;
  const handler = createCommercialAnalyticsHandler(env, () => {
    called = true;
    return Promise.resolve(Response.json({}));
  }, () => now);
  const requests = [
    "not-json",
    JSON.stringify({ ...validWindow, user_id: "user-controlled" }),
    JSON.stringify({
      from: "2026-12-08T00:00:00Z",
      to: "2026-12-09T00:00:00Z",
    }),
    JSON.stringify({ from: validWindow.to, to: validWindow.from }),
    JSON.stringify({ from: "2025-11-30T12:00:00Z", to: validWindow.to }),
  ];
  for (const body of requests) {
    const response = await handler(
      new Request("http://localhost", {
        method: "POST",
        headers: authHeaders,
        body,
      }),
    );
    assertEquals(response.status, 400);
  }
  assertEquals(called, false);
});

Deno.test("analytics query sends only normalized period bounds to trusted RPC", async () => {
  let rpcUrl = "";
  let rpcBody: Record<string, unknown> | null = null;
  let rpcAuthorization = "";
  const handler = createCommercialAnalyticsHandler(env, async (input, init) => {
    rpcUrl = String(input);
    rpcBody = JSON.parse(String(init?.body));
    rpcAuthorization = new Headers(init?.headers).get("authorization") ?? "";
    return Response.json({
      revenue: { status: "unavailable" },
      registrations: 5,
    });
  }, () => now);

  const response = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify(validWindow),
    }),
  );
  assertEquals(response.status, 200);
  assertEquals(
    rpcUrl,
    "http://supabase.local/rest/v1/rpc/commercial_analytics_snapshot",
  );
  assertEquals(rpcAuthorization, `Bearer ${env.serviceRoleKey}`);
  assertEquals(rpcBody, {
    p_from: "2026-12-01T00:00:00.000Z",
    p_to: "2026-12-07T12:00:00.000Z",
  });
  assertEquals(await response.json(), {
    report: { revenue: { status: "unavailable" }, registrations: 5 },
  });
  assertEquals(response.headers.get("cache-control"), "no-store");
});

Deno.test("analytics hides database failures and malformed aggregate responses", async () => {
  const request = () =>
    new Request("http://localhost", {
      method: "POST",
      headers: authHeaders,
      body: JSON.stringify(validWindow),
    });
  const failed = createCommercialAnalyticsHandler(
    env,
    () =>
      Promise.resolve(
        new Response("sensitive database details", { status: 500 }),
      ),
    () => now,
  );
  const failedResponse = await failed(request());
  assertEquals(failedResponse.status, 502);
  assertEquals(await failedResponse.json(), {
    error: "Analytics data could not be loaded.",
  });

  const invalid = createCommercialAnalyticsHandler(
    env,
    () => Promise.resolve(new Response("[]", { status: 200 })),
    () => now,
  );
  const invalidResponse = await invalid(request());
  assertEquals(invalidResponse.status, 502);
  assertEquals(await invalidResponse.json(), {
    error: "Analytics service returned invalid data.",
  });
});
