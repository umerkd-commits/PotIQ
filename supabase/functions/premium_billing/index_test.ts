import { handlePremiumBillingRequest } from "./index.ts";

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `Expected ${JSON.stringify(expected)}, got ${JSON.stringify(actual)}.`,
    );
  }
}

const userId = "1b7e87c5-ef55-4da1-bc43-2e7f4b5a1d14";
const now = Date.now();
const environment = new Map<string, string>([
  ["SUPABASE_URL", "https://potiq-local.supabase.test"],
  ["SUPABASE_ANON_KEY", "local-anon"],
  ["SUPABASE_SERVICE_ROLE_KEY", "local-service-role"],
  ["REVENUECAT_API_KEY", "server-only-test-key"],
  ["REVENUECAT_WEBHOOK_AUTH", "local-webhook-secret"],
  ["REVENUECAT_PREMIUM_ENTITLEMENT_ID", "premium"],
  ["REVENUECAT_WEEKLY_PRODUCT_IDS", "pot.weekly"],
  ["REVENUECAT_MONTHLY_PRODUCT_IDS", "pot.monthly"],
  ["REVENUECAT_ANNUAL_PRODUCT_IDS", "pot.annual"],
]);
const getEnvironment = (key: string) => environment.get(key);

function purchaseEvent() {
  const purchasedAt = now - 1000;
  return {
    api_version: "1.0",
    event: {
      id: "evt-first-purchase",
      type: "INITIAL_PURCHASE",
      app_user_id: userId,
      event_timestamp_ms: now,
      product_id: "pot.monthly",
      transaction_id: "tx-live-1",
      original_transaction_id: "tx-origin-1",
      store: "APP_STORE",
      environment: "PRODUCTION",
      period_type: "NORMAL",
      purchased_at_ms: purchasedAt,
      expiration_at_ms: now + 30 * 86400000,
      auto_renew_status: true,
    },
  };
}

Deno.test("raw RevenueCat webhook is authenticated and written through RPC", async () => {
  let rpcCalls = 0;
  const response = await handlePremiumBillingRequest(
    new Request("https://edge.test/premium_billing", {
      method: "POST",
      headers: {
        authorization: "Bearer local-webhook-secret",
        "content-type": "application/json",
      },
      body: JSON.stringify(purchaseEvent()),
    }),
    getEnvironment,
    (input, init) => {
      rpcCalls++;
      assertEquals(
        String(input),
        "https://potiq-local.supabase.test/rest/v1/rpc/apply_revenuecat_premium_event",
      );
      assertEquals(init?.method, "POST");
      const sent = JSON.parse(String(init?.body));
      assertEquals(sent.p_event.user_id, userId);
      assertEquals(sent.p_event.state, "active");
      return Promise.resolve(
        Response.json({ applied: true, duplicate: false }),
      );
    },
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    accepted: true,
    applied: true,
    duplicate: false,
  });
  assertEquals(rpcCalls, 1);
});

Deno.test("unauthenticated webhook never calls Supabase", async () => {
  let called = false;
  const response = await handlePremiumBillingRequest(
    new Request("https://edge.test/premium_billing", {
      method: "POST",
      body: JSON.stringify(purchaseEvent()),
    }),
    getEnvironment,
    () => {
      called = true;
      return Promise.resolve(Response.json({ applied: true }));
    },
  );
  assertEquals(response.status, 401);
  assertEquals(called, false);
});

Deno.test("native introductory trial webhook is rejected before database write", async () => {
  let called = false;
  const trial = purchaseEvent();
  trial.event.period_type = "TRIAL";
  const response = await handlePremiumBillingRequest(
    new Request("https://edge.test/premium_billing", {
      method: "POST",
      headers: {
        authorization: "Bearer local-webhook-secret",
        "content-type": "application/json",
      },
      body: JSON.stringify(trial),
    }),
    getEnvironment,
    () => {
      called = true;
      return Promise.resolve(Response.json({ applied: true }));
    },
  );
  assertEquals(response.status, 422);
  assertEquals(called, false);
});

Deno.test("sync confirms matching store and webhook transaction without writes", async () => {
  const expires = new Date(now + 120000).toISOString();
  const methods: string[] = [];
  const response = await handlePremiumBillingRequest(
    new Request("https://edge.test/premium_billing", {
      method: "POST",
      headers: {
        authorization: "Bearer user-session",
        "content-type": "application/json",
      },
      body: JSON.stringify({ action: "sync" }),
    }),
    getEnvironment,
    (input, init) => {
      const url = String(input);
      methods.push(`${init?.method ?? "GET"} ${url}`);
      if (url.endsWith("/auth/v1/user")) {
        return Promise.resolve(Response.json({ id: userId }));
      }
      if (url.startsWith("https://api.revenuecat.com/")) {
        return Promise.resolve(Response.json({
          subscriber: {
            entitlements: {
              premium: {
                product_identifier: "pot.monthly",
                expires_date: expires,
              },
            },
            subscriptions: {
              "pot.monthly": {
                store: "app_store",
                is_sandbox: false,
                refunded_at: null,
                store_transaction_id: "tx-live-1",
              },
            },
          },
        }));
      }
      return Promise.resolve(Response.json([{
        product_id: "pot.monthly",
        store: "apple",
        state: "active",
        expires_at: expires,
        store_environment: "production",
        store_transaction_id: "tx-live-1",
      }]));
    },
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), { verified: true, server_synced: true });
  assertEquals(methods.length, 3);
  assertEquals(methods.some((entry) => entry.startsWith("POST ")), false);
});

Deno.test("sync rejects an entitlement not yet confirmed by a webhook", async () => {
  const expires = new Date(now + 120000).toISOString();
  const response = await handlePremiumBillingRequest(
    new Request("https://edge.test/premium_billing", {
      method: "POST",
      headers: {
        authorization: "Bearer user-session",
        "content-type": "application/json",
      },
      body: JSON.stringify({ action: "sync" }),
    }),
    getEnvironment,
    (input) => {
      const url = String(input);
      if (url.endsWith("/auth/v1/user")) {
        return Promise.resolve(Response.json({ id: userId }));
      }
      if (url.startsWith("https://api.revenuecat.com/")) {
        return Promise.resolve(Response.json({
          subscriber: {
            entitlements: {
              premium: {
                product_identifier: "pot.monthly",
                expires_date: expires,
              },
            },
            subscriptions: {
              "pot.monthly": {
                store: "app_store",
                is_sandbox: false,
                store_transaction_id: "tx-live-1",
              },
            },
          },
        }));
      }
      return Promise.resolve(Response.json([]));
    },
  );
  assertEquals(response.status, 200);
  assertEquals(await response.json(), {
    verified: false,
    server_synced: false,
  });
});
