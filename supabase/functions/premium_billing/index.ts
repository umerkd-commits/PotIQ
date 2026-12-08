import {
  constantTimeEqual,
  mapActiveSubscriber,
  matchesStoredWebhookEntitlement,
  normalizeRevenueCatEvent,
  parseProductCatalog,
} from "./core.ts";

const headers = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
};
const json = (status: number, value: Record<string, unknown>) =>
  new Response(JSON.stringify(value), { status, headers });

type Environment = (key: string) => string | undefined;

export async function handlePremiumBillingRequest(
  request: Request,
  env: Environment = (key) => Deno.env.get(key),
  fetcher: typeof fetch = fetch,
): Promise<Response> {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return json(405, { error: "POST required." });

  const body = await readJson(request, 16 * 1024);
  if (!body.ok) return json(body.status, { error: body.error });
  if (body.value.action === "sync") {
    return await handleSync(request, env, fetcher);
  }
  // RevenueCat posts its raw event body; the `webhook` wrapper is also
  // accepted for local fixture tests. Both paths require the configured
  // webhook Authorization value.
  return await handleWebhook(
    request,
    body.value.action === "webhook" ? body.value.payload : body.value,
    env,
    fetcher,
  );
}

async function handleWebhook(
  request: Request,
  payload: unknown,
  env: Environment,
  fetcher: typeof fetch,
): Promise<Response> {
  const expectedSecret = env("REVENUECAT_WEBHOOK_AUTH");
  const authorization = request.headers.get("authorization") ?? "";
  const supplied = authorization.replace(/^Bearer\s+/i, "");
  if (!expectedSecret || !constantTimeEqual(supplied, expectedSecret)) {
    return json(401, { error: "Webhook authentication failed." });
  }

  const base = env("SUPABASE_URL");
  const serviceKey = env("SUPABASE_SERVICE_ROLE_KEY");
  const catalog = parseProductCatalog(env);
  if (!base || !serviceKey || !hasProducts(catalog)) {
    return json(503, {
      error: "Premium billing verification is not configured.",
    });
  }
  const allowSandbox = env("POTIQ_ALLOW_SANDBOX_ENTITLEMENTS") === "true";
  let event = normalizeRevenueCatEvent(payload, catalog, { allowSandbox });
  if (!event) {
    const outer = asObject(payload);
    const inner = outer && asObject(outer.event);
    const eventType = typeof inner?.type === "string"
      ? inner.type.toUpperCase()
      : "";
    if (
      [
        "INITIAL_PURCHASE",
        "RENEWAL",
        "UNCANCELLATION",
        "PRODUCT_CHANGE",
        "CANCELLATION",
        "BILLING_ISSUE",
        "EXPIRATION",
        "REFUND",
        "REFUND_REVERSED",
        "REVOKE",
        "SUBSCRIPTION_PAUSED",
        "SUBSCRIPTION_EXTENDED",
      ].includes(eventType)
    ) {
      return json(422, { error: "Recognized billing event did not validate." });
    }
    // Unknown/non-subscription and transfer events are ignored without
    // granting or revoking access.
    return json(202, { accepted: true, applied: false });
  }
  if (
    event.event_type === "CANCELLATION" &&
    event.cancel_reason === "CUSTOMER_SUPPORT"
  ) {
    const supportRefundCheck = await currentRevenueCatTransaction(
      event.user_id,
      env,
      fetcher,
      allowSandbox,
    );
    if (supportRefundCheck === undefined) {
      return json(503, {
        error: "Premium billing verification is not configured.",
      });
    }
    if (supportRefundCheck === null) {
      return json(502, { error: "Current store status could not be checked." });
    }
    if (
      supportRefundCheck?.productId === event.product_id &&
      supportRefundCheck.transactionId === event.store_transaction_id &&
      supportRefundCheck.store === event.store &&
      supportRefundCheck.environment === event.store_environment
    ) {
      event = {
        ...event,
        state: event.state === "trialing" ? "trialing" : "active",
        expires_at: supportRefundCheck.expiresAt,
        will_renew: supportRefundCheck.willRenew,
      };
    }
  }

  try {
    const result = await fetcher(
      `${base.replace(/\/$/, "")}/rest/v1/rpc/apply_revenuecat_premium_event`,
      {
        method: "POST",
        headers: {
          apikey: serviceKey,
          authorization: `Bearer ${serviceKey}`,
          "content-type": "application/json",
        },
        body: JSON.stringify({ p_event: event }),
      },
    );
    if (!result.ok) {
      return json(502, { error: "Verified event could not be recorded." });
    }
    const response = asObject(await safeJson(result));
    return json(200, {
      accepted: true,
      applied: response?.applied === true,
      duplicate: response?.duplicate === true,
    });
  } catch {
    return json(502, { error: "Verified event could not be recorded." });
  }
}

async function handleSync(
  request: Request,
  env: Environment,
  fetcher: typeof fetch,
): Promise<Response> {
  const base = env("SUPABASE_URL");
  const anonKey = env("SUPABASE_ANON_KEY");
  const serviceKey = env("SUPABASE_SERVICE_ROLE_KEY");
  const revenueCatKey = env("REVENUECAT_API_KEY");
  const entitlementId = env("REVENUECAT_PREMIUM_ENTITLEMENT_ID");
  const catalog = parseProductCatalog(env);
  const authorization = request.headers.get("authorization") ?? "";
  if (
    !base || !anonKey || !serviceKey || !revenueCatKey || !entitlementId ||
    !hasProducts(catalog)
  ) {
    return json(503, { verified: false, server_synced: false });
  }
  if (!authorization.startsWith("Bearer ")) {
    return json(401, { verified: false, server_synced: false });
  }

  let userResponse: Response;
  try {
    userResponse = await fetcher(`${base.replace(/\/$/, "")}/auth/v1/user`, {
      headers: { apikey: anonKey, authorization },
    });
  } catch {
    return json(401, { verified: false, server_synced: false });
  }
  const user = asObject(await safeJson(userResponse));
  const userId = typeof user?.id === "string" ? user.id : null;
  if (!userResponse.ok || !userId) {
    return json(401, { verified: false, server_synced: false });
  }

  // RevenueCat's server API is used as an independent current-store check.
  // This route never writes entitlement data: only authenticated webhook
  // events can enter the database entitlement ledger.
  let storeResponse: Response;
  try {
    storeResponse = await fetcher(
      `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`,
      { headers: { authorization: `Bearer ${revenueCatKey}` } },
    );
  } catch {
    return json(502, { verified: false, server_synced: false });
  }
  if (!storeResponse.ok) {
    return json(502, { verified: false, server_synced: false });
  }
  const allowSandbox = env("POTIQ_ALLOW_SANDBOX_ENTITLEMENTS") === "true";
  const remote = mapActiveSubscriber(
    await safeJson(storeResponse),
    entitlementId,
    catalog,
    allowSandbox,
  );
  if (!remote) return json(200, { verified: false, server_synced: false });

  const query = new URLSearchParams({
    select:
      "product_id,store,state,expires_at,store_environment,store_transaction_id",
    user_id: `eq.${userId}`,
    product_id: `eq.${remote.productId}`,
    store: `eq.${remote.store}`,
    state: "in.(active,grace_period)",
    expires_at: `gt.${new Date().toISOString()}`,
  });
  let rowsResponse: Response;
  try {
    rowsResponse = await fetcher(
      `${
        base.replace(/\/$/, "")
      }/rest/v1/premium_subscription_entitlements?${query}`,
      {
        headers: { apikey: serviceKey, authorization: `Bearer ${serviceKey}` },
      },
    );
  } catch {
    return json(502, { verified: false, server_synced: false });
  }
  if (!rowsResponse.ok) {
    return json(502, { verified: false, server_synced: false });
  }
  const matches = matchesStoredWebhookEntitlement(
    await safeJson(rowsResponse),
    remote,
  );
  return json(200, { verified: matches, server_synced: matches });
}

async function currentRevenueCatTransaction(
  userId: string,
  env: Environment,
  fetcher: typeof fetch,
  allowSandbox: boolean,
): Promise<ReturnType<typeof mapActiveSubscriber> | null | undefined> {
  const revenueCatKey = env("REVENUECAT_API_KEY");
  const entitlementId = env("REVENUECAT_PREMIUM_ENTITLEMENT_ID");
  const catalog = parseProductCatalog(env);
  if (!revenueCatKey || !entitlementId || !hasProducts(catalog)) {
    return undefined;
  }
  try {
    const response = await fetcher(
      `https://api.revenuecat.com/v1/subscribers/${encodeURIComponent(userId)}`,
      { headers: { authorization: `Bearer ${revenueCatKey}` } },
    );
    if (!response.ok) return null;
    return mapActiveSubscriber(
      await safeJson(response),
      entitlementId,
      catalog,
      allowSandbox,
    );
  } catch {
    return null;
  }
}

async function readJson(
  request: Request,
  maximumBytes: number,
): Promise<
  | { ok: true; value: Record<string, unknown> }
  | { ok: false; status: number; error: string }
> {
  try {
    const text = await request.text();
    if (new TextEncoder().encode(text).length > maximumBytes) {
      return { ok: false, status: 413, error: "Request is too large." };
    }
    const value: unknown = JSON.parse(text);
    if (value === null || typeof value !== "object" || Array.isArray(value)) {
      return { ok: false, status: 400, error: "A JSON object is required." };
    }
    return { ok: true, value: value as Record<string, unknown> };
  } catch {
    return { ok: false, status: 400, error: "A valid JSON body is required." };
  }
}

async function safeJson(
  response: Response,
): Promise<unknown> {
  try {
    return await response.json();
  } catch {
    return null;
  }
}

function hasProducts(catalog: ReturnType<typeof parseProductCatalog>): boolean {
  return catalog.weekly.size > 0 && catalog.monthly.size > 0 &&
    catalog.annual.size > 0;
}

function asObject(value: unknown): Record<string, unknown> | null {
  return value !== null && typeof value === "object" && !Array.isArray(value)
    ? value as Record<string, unknown>
    : null;
}

if (import.meta.main) {
  Deno.serve((request) => handlePremiumBillingRequest(request));
}
