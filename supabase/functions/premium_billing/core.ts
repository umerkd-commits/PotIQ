export type BillingState =
  | "active"
  | "trialing"
  | "grace_period"
  | "billing_retry"
  | "expired"
  | "refunded"
  | "revoked";

export type ProductCatalog = {
  weekly: Set<string>;
  monthly: Set<string>;
  annual: Set<string>;
};

export type VerifiedBillingEvent = {
  event_id: string;
  user_id: string;
  event_type: string;
  cancel_reason: string | null;
  event_timestamp_ms: number;
  store: "apple" | "google";
  plan_key: "weekly" | "monthly" | "annual";
  product_id: string;
  store_transaction_id: string;
  original_transaction_id: string;
  state: BillingState;
  expires_at: string;
  will_renew: boolean;
  trial_started_at: string | null;
  store_environment: "production" | "sandbox";
};

type JsonObject = Record<string, unknown>;

export function parseProductCatalog(
  env: (key: string) => string | undefined,
): ProductCatalog {
  const parse = (key: string) =>
    new Set(
      (env(key) ?? "").split(",").map((item) => item.trim()).filter(Boolean),
    );
  return {
    weekly: parse("REVENUECAT_WEEKLY_PRODUCT_IDS"),
    monthly: parse("REVENUECAT_MONTHLY_PRODUCT_IDS"),
    annual: parse("REVENUECAT_ANNUAL_PRODUCT_IDS"),
  };
}

export function isUuid(value: unknown): value is string {
  return typeof value === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
      .test(value);
}

export function constantTimeEqual(left: string, right: string): boolean {
  const encoder = new TextEncoder();
  const a = encoder.encode(left);
  const b = encoder.encode(right);
  let difference = a.length ^ b.length;
  const count = Math.max(a.length, b.length);
  for (let i = 0; i < count; i++) {
    difference |= (a[i % Math.max(a.length, 1)] ?? 0) ^
      (b[i % Math.max(b.length, 1)] ?? 0);
  }
  return difference === 0;
}

export function normalizeRevenueCatEvent(
  value: unknown,
  catalog: ProductCatalog,
  options: { allowSandbox: boolean; nowMs?: number },
): VerifiedBillingEvent | null {
  if (!isObject(value) || !isObject(value.event)) return null;
  const event = value.event;
  const eventId = nonEmptyString(event.id, 200);
  const userId = event.app_user_id;
  const type = nonEmptyString(event.type, 80)?.toUpperCase();
  const timestamp = positiveInteger(event.event_timestamp_ms);
  const productId = nonEmptyString(event.product_id, 200);
  const transactionId = nonEmptyString(event.transaction_id, 255);
  const originalTransactionId = nonEmptyString(
    event.original_transaction_id,
    255,
  );
  if (
    !eventId || !isUuid(userId) || !type || !timestamp || !productId ||
    !transactionId || !originalTransactionId
  ) return null;

  const store = mapStore(event.store);
  if (!store) return null;
  const plan = findProductPlan(productId, catalog);
  if (!plan) return null;

  const nowMs = options.nowMs ?? Date.now();
  if (timestamp > nowMs + 5 * 60 * 1000) return null;
  const environment = mapEnvironment(event.environment);
  if (
    !environment ||
    (environment === "sandbox" && !options.allowSandbox)
  ) return null;

  const expiresMs = positiveInteger(event.expiration_at_ms) ?? nowMs;
  const graceMs = positiveInteger(event.grace_period_expiration_at_ms);
  const periodType = typeof event.period_type === "string"
    ? event.period_type.toUpperCase()
    : "";
  // PotIQ complimentary trials are owned by the account-trial ledger. A
  // StoreKit/Play introductory period must never grant or extend access.
  if (periodType === "TRIAL" || periodType === "INTRO") return null;
  let state: BillingState;
  let expiresAt = expiresMs;
  let willRenew = event.cancel_reason == null;
  switch (type) {
    case "INITIAL_PURCHASE":
    case "RENEWAL":
    case "UNCANCELLATION":
    case "PRODUCT_CHANGE":
      state = "active";
      willRenew = event.auto_renew_status !== false;
      break;
    case "CANCELLATION":
      // Cancellation stops renewal but does not itself revoke paid access.
      state = event.cancel_reason === "CUSTOMER_SUPPORT"
        ? "refunded"
        : event.cancel_reason === "DEVELOPER_INITIATED"
        ? "revoked"
        : event.cancel_reason === "BILLING_ERROR"
        ? "billing_retry"
        : expiresMs > nowMs
        ? "active"
        : "expired";
      willRenew = false;
      break;
    case "BILLING_ISSUE":
      state = graceMs != null && graceMs > nowMs
        ? "grace_period"
        : "billing_retry";
      expiresAt = state === "grace_period" ? graceMs! : expiresMs;
      willRenew = false;
      break;
    case "EXPIRATION":
      state = "expired";
      willRenew = false;
      break;
    case "REFUND":
      state = "refunded";
      willRenew = false;
      break;
    case "REVOKE":
      state = "revoked";
      willRenew = false;
      break;
    case "SUBSCRIPTION_PAUSED":
      state = expiresMs > nowMs ? "active" : "expired";
      willRenew = false;
      break;
    case "SUBSCRIPTION_EXTENDED":
      state = expiresMs > nowMs ? "active" : "expired";
      break;
    case "REFUND_REVERSED":
      state = expiresMs > nowMs ? "active" : "expired";
      break;
    default:
      // TRANSFER, TEST, and non-subscription event types do not write access.
      return null;
  }

  return {
    event_id: eventId,
    user_id: userId,
    event_type: type,
    cancel_reason: typeof event.cancel_reason === "string"
      ? event.cancel_reason
      : null,
    event_timestamp_ms: timestamp,
    store,
    plan_key: plan,
    product_id: productId,
    store_transaction_id: transactionId,
    original_transaction_id: originalTransactionId,
    state,
    expires_at: new Date(expiresAt).toISOString(),
    will_renew: willRenew,
    trial_started_at: null,
    store_environment: environment,
  };
}

export function mapActiveSubscriber(
  value: unknown,
  entitlementId: string,
  catalog: ProductCatalog,
  allowSandbox = false,
  nowMs = Date.now(),
): {
  productId: string;
  expiresAt: string;
  store: "apple" | "google";
  environment: "production" | "sandbox";
  transactionId: string;
  willRenew: boolean;
} | null {
  if (!isObject(value) || !isObject(value.subscriber)) return null;
  const subscriber = value.subscriber;
  if (
    !isObject(subscriber.entitlements) || !isObject(subscriber.subscriptions)
  ) {
    return null;
  }
  const entitlement = subscriber.entitlements[entitlementId];
  if (!isObject(entitlement)) return null;
  const productIdentifier = nonEmptyString(entitlement.product_identifier, 200);
  if (!productIdentifier) return null;
  const expiryCandidates = [
    entitlement.expires_date,
    entitlement.grace_period_expires_date,
  ]
    .filter((item): item is string => typeof item === "string")
    .map(Date.parse)
    .filter((item) => Number.isFinite(item) && item > nowMs);
  const expiresMs = expiryCandidates.length > 0
    ? Math.max(...expiryCandidates)
    : NaN;
  if (!Number.isFinite(expiresMs) || expiresMs <= nowMs) return null;
  const productKey = productIdentifier.split(":", 1)[0];
  const subscription = subscriber.subscriptions[productIdentifier] ??
    subscriber.subscriptions[productKey];
  if (!isObject(subscription)) return null;
  if (
    typeof subscription.period_type === "string" &&
    ["TRIAL", "INTRO"].includes(subscription.period_type.toUpperCase())
  ) {
    return null;
  }
  if (subscription.refunded_at != null) return null;
  const planIdentifier = nonEmptyString(
    subscription.product_plan_identifier,
    100,
  );
  const productId = resolveCatalogProductId(
    productIdentifier,
    planIdentifier,
    catalog,
  );
  if (!productId) return null;
  const transactionId = subscription.store_transaction_id == null
    ? null
    : String(subscription.store_transaction_id);
  if (!transactionId || transactionId.length > 255) return null;
  const store = mapStore(subscription.store);
  const environment = subscription.is_sandbox === true
    ? "sandbox"
    : "production";
  if (!store || (environment === "sandbox" && !allowSandbox)) return null;
  return {
    productId,
    expiresAt: new Date(expiresMs).toISOString(),
    store,
    environment,
    transactionId,
    willRenew: subscription.unsubscribe_detected_at == null,
  };
}

export function matchesStoredWebhookEntitlement(
  rows: unknown,
  remote: {
    productId: string;
    expiresAt: string;
    store: "apple" | "google";
    environment: "production" | "sandbox";
    transactionId: string;
  },
  nowMs = Date.now(),
): boolean {
  if (!Array.isArray(rows)) return false;
  const remoteExpiry = Date.parse(remote.expiresAt);
  return rows.some((entry) => {
    if (!isObject(entry)) return false;
    const expiry = typeof entry.expires_at === "string"
      ? Date.parse(entry.expires_at)
      : NaN;
    return entry.product_id === remote.productId &&
      entry.store === remote.store &&
      String(entry.store_transaction_id) === remote.transactionId &&
      ["active", "grace_period"].includes(String(entry.state)) &&
      entry.store_environment === remote.environment &&
      Number.isFinite(expiry) && expiry > nowMs &&
      Math.abs(expiry - remoteExpiry) < 5 * 60 * 1000;
  });
}

function findProductPlan(
  productId: string,
  catalog: ProductCatalog,
): "weekly" | "monthly" | "annual" | null {
  if (catalog.weekly.has(productId)) return "weekly";
  if (catalog.monthly.has(productId)) return "monthly";
  if (catalog.annual.has(productId)) return "annual";
  return null;
}

function resolveCatalogProductId(
  storeProductId: string,
  productPlanIdentifier: string | null,
  catalog: ProductCatalog,
): string | null {
  const candidates = new Set<string>([storeProductId]);
  const baseId = storeProductId.split(":", 1)[0];
  if (productPlanIdentifier) {
    candidates.add(`${baseId}:${productPlanIdentifier}`);
  }
  candidates.add(baseId);
  for (const candidate of candidates) {
    if (findProductPlan(candidate, catalog)) return candidate;
  }
  return null;
}

function mapStore(value: unknown): "apple" | "google" | null {
  if (
    value === "APP_STORE" || value === "MAC_APP_STORE" ||
    value === "app_store" || value === "mac_app_store"
  ) return "apple";
  if (value === "PLAY_STORE" || value === "play_store") return "google";
  return null;
}

function mapEnvironment(value: unknown): "production" | "sandbox" | null {
  if (value === "SANDBOX") return "sandbox";
  if (value === "PRODUCTION") return "production";
  return null;
}

function isObject(value: unknown): value is JsonObject {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function nonEmptyString(value: unknown, maximumLength: number): string | null {
  if (typeof value !== "string") return null;
  const trimmed = value.trim();
  return trimmed.length > 0 && trimmed.length <= maximumLength ? trimmed : null;
}

function positiveInteger(value: unknown): number | null {
  const parsed = typeof value === "number" ? value : Number(value);
  return Number.isSafeInteger(parsed) && parsed > 0 ? parsed : null;
}
