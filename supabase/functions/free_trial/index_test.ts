import { handleFreeTrialRequest } from "./index.ts";

const deps = {
  supabaseUrl: "https://local.test",
  anonKey: "local-anon-test-key",
};

Deno.test("explicit authenticated claim verifies identity then calls zero-arg RPC", async () => {
  const calls: Request[] = [];
  const response = await handleFreeTrialRequest(
    new Request("http://local/free_trial", {
      method: "POST",
      headers: {
        authorization: "Bearer test-access-token",
        "content-type": "application/json",
      },
      body: "{}",
    }),
    {
      ...deps,
      fetcher: ((input: RequestInfo | URL, init?: RequestInit) => {
        const call = new Request(input, init);
        calls.push(call);
        return Promise.resolve(
          calls.length === 1
            ? Response.json({ id: "authenticated-user-id" })
            : Response.json({
              status: "started",
              active: true,
              trial_started_at: "2026-12-07T10:00:00.000Z",
              expires_at: "2026-12-21T10:00:00.000Z",
              trial_days: 14,
              will_renew: false,
              referral_attribution_id: null,
            }),
        );
      }) as typeof fetch,
    },
  );
  if (response.status !== 200 || calls.length !== 2) {
    throw new Error("expected authenticated claim and RPC call");
  }
  if (calls[0].url !== "https://local.test/auth/v1/user") {
    throw new Error("auth identity was not checked first");
  }
  if (!calls[1].url.endsWith("/rpc/claim_account_premium_trial")) {
    throw new Error("wrong claim RPC was called");
  }
  if (await calls[1].text() !== "{}") {
    throw new Error("claim RPC must not accept client-supplied trial fields");
  }
});

Deno.test("unauthenticated claim does not contact the backend", async () => {
  let calls = 0;
  const response = await handleFreeTrialRequest(
    new Request("http://local/free_trial", { method: "POST", body: "{}" }),
    {
      ...deps,
      fetcher: (() => {
        calls++;
        return Promise.resolve(Response.json({}));
      }) as typeof fetch,
    },
  );
  if (response.status !== 401 || calls !== 0) {
    throw new Error("unauthenticated request reached the backend");
  }
});

Deno.test("client duration, referral, and expiry are rejected", async () => {
  let calls = 0;
  const response = await handleFreeTrialRequest(
    new Request("http://local/free_trial", {
      method: "POST",
      headers: { authorization: "Bearer test-token" },
      body: JSON.stringify({ trial_days: 21, referral_code: "untrusted" }),
    }),
    {
      ...deps,
      fetcher: (() => {
        calls++;
        return Promise.resolve(Response.json({}));
      }) as typeof fetch,
    },
  );
  if (response.status !== 400 || calls !== 0) {
    throw new Error("client-controlled trial attributes were accepted");
  }
});

Deno.test("auth failure prevents the claim RPC", async () => {
  let calls = 0;
  const response = await handleFreeTrialRequest(
    new Request("http://local/free_trial", {
      method: "POST",
      headers: { authorization: "Bearer invalid-token" },
      body: "{}",
    }),
    {
      ...deps,
      fetcher: (() => {
        calls++;
        return Promise.resolve(new Response("unauthorized", { status: 401 }));
      }) as typeof fetch,
    },
  );
  if (response.status !== 401 || calls !== 1) {
    throw new Error("invalid identity was allowed to claim a trial");
  }
});

Deno.test("invalid server response fails closed", async () => {
  const response = await handleFreeTrialRequest(
    new Request("http://local/free_trial", {
      method: "POST",
      headers: { authorization: "Bearer test-token" },
      body: "{}",
    }),
    {
      ...deps,
      fetcher: ((input: RequestInfo | URL) =>
        Promise.resolve(
          String(input).endsWith("/auth/v1/user")
            ? Response.json({ id: "user" })
            : Response.json({
              status: "started",
              active: true,
              trial_days: 99,
            }),
        )) as typeof fetch,
    },
  );
  if (response.status !== 502) {
    throw new Error("invalid server trial result was accepted");
  }
});

Deno.test("OPTIONS and unsupported methods are handled without a claim", async () => {
  const options = await handleFreeTrialRequest(
    new Request("http://local/free_trial", { method: "OPTIONS" }),
  );
  const get = await handleFreeTrialRequest(
    new Request("http://local/free_trial", { method: "GET" }),
  );
  if (options.status !== 200 || get.status !== 405) {
    throw new Error("method handling did not fail safely");
  }
});
