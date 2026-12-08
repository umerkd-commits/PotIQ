import { createRewardsHandler } from "./core.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}`,
    );
  }
}

const env = {
  processorToken: "test-only-token",
  supabaseUrl: "http://supabase.local/",
  serviceRoleKey: "test-only-service-key",
};

Deno.test("processor fails closed when configuration is missing", async () => {
  const handler = createRewardsHandler({});
  const response = await handler(
    new Request("http://localhost", { method: "POST" }),
  );
  assertEquals(response.status, 503);
});

Deno.test("processor rejects missing or incorrect token without RPC", async () => {
  let called = false;
  const handler = createRewardsHandler(env, () => {
    called = true;
    return Promise.resolve(new Response("{}"));
  });
  const response = await handler(
    new Request("http://localhost", { method: "POST" }),
  );
  assertEquals(response.status, 401);
  const wrongToken = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: { authorization: "Bearer incorrect-token" },
    }),
  );
  assertEquals(wrongToken.status, 401);
  assertEquals(called, false);
});

Deno.test("processor rejects client-controlled reward inputs", async () => {
  let called = false;
  const handler = createRewardsHandler(env, () => {
    called = true;
    return Promise.resolve(new Response("{}"));
  });
  const response = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: {
        authorization: "Bearer test-only-token",
        "content-type": "application/json",
      },
      body: JSON.stringify({
        user_id: "attacker",
        amount_minor: 999999,
        currency: "AED",
      }),
    }),
  );
  assertEquals(response.status, 400);
  assertEquals(called, false);
});

Deno.test("processor calls trusted RPC with service role and returns result", async () => {
  let rpcUrl = "";
  let rpcAuth = "";
  const handler = createRewardsHandler(env, (input, init) => {
    rpcUrl = String(input);
    rpcAuth = new Headers(init?.headers).get("authorization") ?? "";
    return Promise.resolve(
      Response.json({ processed: true, credits_issued: 2 }),
    );
  });
  const response = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: {
        authorization: "Bearer test-only-token",
        "content-type": "application/json",
      },
      body: "{}",
    }),
  );
  assertEquals(response.status, 200);
  assertEquals(
    rpcUrl,
    "http://supabase.local/rest/v1/rpc/process_subscription_rewards",
  );
  assertEquals(rpcAuth, "Bearer test-only-service-key");
  assertEquals(await response.json(), {
    result: { processed: true, credits_issued: 2 },
  });
});

Deno.test("processor does not reveal internal error details", async () => {
  const handler = createRewardsHandler(
    env,
    () => Promise.resolve(new Response("database details", { status: 500 })),
  );
  const response = await handler(
    new Request("http://localhost", {
      method: "POST",
      headers: { authorization: "Bearer test-only-token" },
    }),
  );
  assertEquals(response.status, 502);
  assertEquals(await response.json(), { error: "Rewards processing failed." });
});
