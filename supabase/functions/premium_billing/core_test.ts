import {
  constantTimeEqual,
  mapActiveSubscriber,
  matchesStoredWebhookEntitlement,
  normalizeRevenueCatEvent,
  parseProductCatalog,
} from "./core.ts";

function assert(value: unknown): asserts value {
  if (!value) throw new Error("Assertion failed: expected a truthy value.");
}

function assertEquals(actual: unknown, expected: unknown): void {
  if (JSON.stringify(actual) !== JSON.stringify(expected)) {
    throw new Error(
      `Assertion failed: expected ${JSON.stringify(expected)}, got ${
        JSON.stringify(actual)
      }.`,
    );
  }
}

const now = Date.UTC(2026, 11, 6, 12);
const userId = "1b7e87c5-ef55-4da1-bc43-2e7f4b5a1d14";
const catalog = parseProductCatalog((key) => ({
  REVENUECAT_WEEKLY_PRODUCT_IDS: "pot.weekly.ios,pot.weekly.play",
  REVENUECAT_MONTHLY_PRODUCT_IDS: "pot.monthly.ios,pot.monthly.play",
  REVENUECAT_ANNUAL_PRODUCT_IDS: "pot.annual.ios,pot.annual.play",
}[key]));

function event(overrides: Record<string, unknown> = {}) {
  return {
    event: {
      id: "evt-1",
      type: "INITIAL_PURCHASE",
      app_user_id: userId,
      event_timestamp_ms: now,
      product_id: "pot.monthly.ios",
      transaction_id: "tx-1",
      original_transaction_id: "original-1",
      store: "APP_STORE",
      environment: "PRODUCTION",
      period_type: "NORMAL",
      purchased_at_ms: now - 1000,
      expiration_at_ms: now + 30 * 86400000,
      auto_renew_status: true,
      ...overrides,
    },
  };
}

Deno.test("only allowlisted native products produce a verified event", () => {
  const valid = normalizeRevenueCatEvent(event(), catalog, {
    allowSandbox: false,
    nowMs: now,
  });
  assert(valid);
  assertEquals(valid.plan_key, "monthly");
  assertEquals(valid.store, "apple");
  assertEquals(valid.state, "active");
  assertEquals(
    normalizeRevenueCatEvent(
      event({ product_id: "unknown.product" }),
      catalog,
      {
        allowSandbox: false,
        nowMs: now,
      },
    ),
    null,
  );
  assertEquals(
    normalizeRevenueCatEvent(event({ app_user_id: "another-user" }), catalog, {
      allowSandbox: false,
      nowMs: now,
    }),
    null,
  );
});

Deno.test("native introductory trials never create Premium entitlements", () => {
  for (
    const storeProduct of [
      { store: "APP_STORE", product_id: "pot.monthly.ios" },
      { store: "PLAY_STORE", product_id: "pot.monthly.play" },
    ]
  ) {
    for (const periodType of ["TRIAL", "INTRO"]) {
      assertEquals(
        normalizeRevenueCatEvent(
          event({
            ...storeProduct,
            period_type: periodType,
            purchased_at_ms: now - 1000,
            expiration_at_ms: now + 14 * 86400000,
          }),
          catalog,
          { allowSandbox: true, nowMs: now },
        ),
        null,
      );
    }
  }
});

Deno.test("sandbox entitlement is opt-in and tagged as sandbox", () => {
  const fixture = event({
    environment: "SANDBOX",
    period_type: "NORMAL",
    expiration_at_ms: now + 5 * 60 * 1000,
  });
  assertEquals(
    normalizeRevenueCatEvent(fixture, catalog, {
      allowSandbox: false,
      nowMs: now,
    }),
    null,
  );
  const allowed = normalizeRevenueCatEvent(fixture, catalog, {
    allowSandbox: true,
    nowMs: now,
  });
  assert(allowed);
  assertEquals(allowed.store_environment, "sandbox");
});

Deno.test("cancellation retains access through expiry; refund revokes", () => {
  const cancelled = normalizeRevenueCatEvent(
    event({
      type: "CANCELLATION",
      expiration_at_ms: now + 100000,
      auto_renew_status: false,
    }),
    catalog,
    { allowSandbox: false, nowMs: now },
  );
  assert(cancelled);
  assertEquals(cancelled.state, "active");
  assertEquals(cancelled.will_renew, false);

  const refunded = normalizeRevenueCatEvent(
    event({ type: "REFUND" }),
    catalog,
    {
      allowSandbox: false,
      nowMs: now,
    },
  );
  assert(refunded);
  assertEquals(refunded.state, "refunded");

  const billingError = normalizeRevenueCatEvent(
    event({
      type: "CANCELLATION",
      cancel_reason: "BILLING_ERROR",
    }),
    catalog,
    { allowSandbox: false, nowMs: now },
  );
  assert(billingError);
  assertEquals(billingError.state, "billing_retry");
});

Deno.test("unknown event types and missing transaction ids are ignored", () => {
  assertEquals(
    normalizeRevenueCatEvent(event({ type: "TRANSFER" }), catalog, {
      allowSandbox: false,
      nowMs: now,
    }),
    null,
  );
  assertEquals(
    normalizeRevenueCatEvent(event({ transaction_id: null }), catalog, {
      allowSandbox: false,
      nowMs: now,
    }),
    null,
  );
});

Deno.test("sync requires RevenueCat and webhook records to match", () => {
  const future = new Date(now + 60000).toISOString();
  const customer = {
    subscriber: {
      entitlements: {
        premium: {
          product_identifier: "pot.monthly.ios",
          expires_date: future,
        },
      },
      subscriptions: {
        "pot.monthly.ios": {
          store: "app_store",
          is_sandbox: false,
          refunded_at: null,
          store_transaction_id: "store-tx-12",
        },
      },
    },
  };
  const remote = mapActiveSubscriber(customer, "premium", catalog, false, now);
  assert(remote);
  const databaseRows = [{
    product_id: remote.productId,
    store: remote.store,
    state: "active",
    expires_at: remote.expiresAt,
    store_environment: remote.environment,
    store_transaction_id: remote.transactionId,
  }];
  assert(matchesStoredWebhookEntitlement(databaseRows, remote, now));
  assertEquals(matchesStoredWebhookEntitlement([], remote, now), false);
  assertEquals(
    mapActiveSubscriber(customer, "missing", catalog, false, now),
    null,
  );
});

Deno.test("RevenueCat current subscriber trial cannot verify paid access", () => {
  const customer = {
    subscriber: {
      entitlements: {
        premium: {
          product_identifier: "pot.monthly.ios",
          expires_date: new Date(now + 86400000).toISOString(),
        },
      },
      subscriptions: {
        "pot.monthly.ios": {
          store: "app_store",
          is_sandbox: false,
          period_type: "trial",
          refunded_at: null,
          store_transaction_id: "store-trial-tx",
        },
      },
    },
  };
  assertEquals(
    mapActiveSubscriber(customer, "premium", catalog, false, now),
    null,
  );
});

Deno.test("Play base plan and offer product suffix map to configured plan", () => {
  const playCatalog = parseProductCatalog((key) => ({
    REVENUECAT_WEEKLY_PRODUCT_IDS: "pot.subscription:p1w",
    REVENUECAT_MONTHLY_PRODUCT_IDS: "pot.subscription:p1m",
    REVENUECAT_ANNUAL_PRODUCT_IDS: "pot.subscription:p1y",
  }[key]));
  const customer = {
    subscriber: {
      entitlements: {
        premium: {
          product_identifier: "pot.subscription",
          expires_date: new Date(now + 86400000).toISOString(),
        },
      },
      subscriptions: {
        "pot.subscription": {
          product_plan_identifier: "p1m",
          store: "play_store",
          store_transaction_id: "GPA.123",
          is_sandbox: false,
        },
      },
    },
  };
  const remote = mapActiveSubscriber(
    customer,
    "premium",
    playCatalog,
    false,
    now,
  );
  assert(remote);
  assertEquals(remote.productId, "pot.subscription:p1m");
  assertEquals(remote.store, "google");
  assertEquals(remote.transactionId, "GPA.123");
});

Deno.test("webhook auth secret comparison rejects mismatched values", () => {
  assert(constantTimeEqual("potiq-webhook-secret", "potiq-webhook-secret"));
  assertEquals(constantTimeEqual("potiq-webhook-secret", "wrong"), false);
});
