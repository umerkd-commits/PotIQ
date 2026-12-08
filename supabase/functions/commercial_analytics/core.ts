export type CommercialAnalyticsEnvironment = {
  analyticsToken?: string;
  supabaseUrl?: string;
  serviceRoleKey?: string;
};

export type CommercialAnalyticsFetch = typeof fetch;

const MAX_BODY_BYTES = 2048;
const MAX_WINDOW_MS = 366 * 24 * 60 * 60 * 1000;
const jsonHeaders = {
  "content-type": "application/json; charset=utf-8",
  "cache-control": "no-store",
  "x-content-type-options": "nosniff",
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), { status, headers: jsonHeaders });
}

function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}

function constantTimeEqual(left: string, right: string): boolean {
  const encoder = new TextEncoder();
  const a = encoder.encode(left);
  const b = encoder.encode(right);
  let mismatch = a.length ^ b.length;
  const length = Math.max(a.length, b.length);
  for (let i = 0; i < length; i++) {
    mismatch |= (a[i] ?? 0) ^ (b[i] ?? 0);
  }
  return mismatch === 0;
}

function isTimestamp(value: unknown): value is string {
  return typeof value === "string" &&
    /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d{1,3})?(?:Z|[+-]\d{2}:\d{2})$/
      .test(value) &&
    Number.isFinite(Date.parse(value));
}

export function createCommercialAnalyticsHandler(
  env: CommercialAnalyticsEnvironment,
  fetcher: CommercialAnalyticsFetch = fetch,
  now: () => number = Date.now,
) {
  return async (request: Request): Promise<Response> => {
    if (request.method !== "POST") {
      return json(405, { error: "POST required." });
    }
    if (!env.analyticsToken || !env.supabaseUrl || !env.serviceRoleKey) {
      return json(503, { error: "Commercial analytics is not configured." });
    }

    // Supabase Edge Functions validate Authorization at the gateway. Requiring
    // the server role here as well keeps direct/alternate invocations private;
    // the separate operator token is intended only for scheduled processors.
    const authorization = request.headers.get("authorization") ?? "";
    const bearer = authorization.startsWith("Bearer ")
      ? authorization.slice(7)
      : "";
    const operatorToken = request.headers.get(
      "x-potiq-commercial-analytics-token",
    ) ?? "";
    if (
      !constantTimeEqual(bearer, env.serviceRoleKey) ||
      !constantTimeEqual(operatorToken, env.analyticsToken)
    ) {
      return json(401, { error: "Unauthorized." });
    }

    const contentLength = Number(request.headers.get("content-length") ?? 0);
    if (contentLength > MAX_BODY_BYTES) {
      return json(413, { error: "Request is too large." });
    }
    let value: unknown;
    try {
      const text = await request.text();
      if (new TextEncoder().encode(text).length > MAX_BODY_BYTES) {
        return json(413, { error: "Request is too large." });
      }
      value = JSON.parse(text);
    } catch {
      return json(400, { error: "A JSON time window is required." });
    }
    if (
      !isObject(value) ||
      Object.keys(value).length !== 2 ||
      !isTimestamp(value.from) ||
      !isTimestamp(value.to)
    ) {
      return json(400, {
        error: "Request must contain only ISO timestamps named from and to.",
      });
    }

    const fromMs = Date.parse(value.from);
    const toMs = Date.parse(value.to);
    if (
      fromMs >= toMs ||
      toMs - fromMs > MAX_WINDOW_MS ||
      toMs > now() + 5 * 60 * 1000
    ) {
      return json(400, { error: "Analytics time window is invalid." });
    }

    const baseUrl = env.supabaseUrl.replace(/\/+$/, "");
    let rpc: Response;
    try {
      rpc = await fetcher(
        `${baseUrl}/rest/v1/rpc/commercial_analytics_snapshot`,
        {
          method: "POST",
          headers: {
            apikey: env.serviceRoleKey,
            authorization: `Bearer ${env.serviceRoleKey}`,
            "content-type": "application/json",
          },
          body: JSON.stringify({
            p_from: new Date(fromMs).toISOString(),
            p_to: new Date(toMs).toISOString(),
          }),
        },
      );
    } catch {
      return json(502, { error: "Analytics data could not be loaded." });
    }
    if (!rpc.ok) {
      return json(502, { error: "Analytics data could not be loaded." });
    }

    let report: unknown;
    try {
      report = await rpc.json();
    } catch {
      return json(502, { error: "Analytics service returned invalid data." });
    }
    if (!isObject(report)) {
      return json(502, { error: "Analytics service returned invalid data." });
    }
    return json(200, { report });
  };
}
