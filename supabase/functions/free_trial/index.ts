import { isObject, parseAccountTrialClaim } from "./core.ts";

const headers = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
};

const json = (status: number, value: Record<string, unknown>) =>
  new Response(JSON.stringify(value), { status, headers });

export type FreeTrialDependencies = {
  supabaseUrl?: string;
  anonKey?: string;
  fetcher?: typeof fetch;
};

export async function handleFreeTrialRequest(
  request: Request,
  dependencies: FreeTrialDependencies = {},
): Promise<Response> {
  if (request.method === "OPTIONS") return new Response("ok", { headers });
  if (request.method !== "POST") return json(405, { error: "POST required." });

  const authorization = request.headers.get("authorization") ?? "";
  if (!/^Bearer\s+[^\s]+$/i.test(authorization)) {
    return json(401, { error: "Authenticated session required." });
  }

  let body: unknown;
  try {
    const raw = await request.text();
    if (raw.length > 1024) return json(413, { error: "Request is too large." });
    body = JSON.parse(raw);
  } catch {
    return json(400, { error: "A valid empty JSON object is required." });
  }
  // The client chooses only to claim. Duration, referral status, timestamps,
  // and store behavior are resolved by trusted server-side services.
  if (!isObject(body) || Object.keys(body).length !== 0) {
    return json(400, {
      error: "Trial options cannot be supplied by the client.",
    });
  }

  const baseUrl = (dependencies.supabaseUrl ?? Deno.env.get("SUPABASE_URL"))
    ?.replace(/\/$/, "");
  const anonKey = dependencies.anonKey ?? Deno.env.get("SUPABASE_ANON_KEY");
  if (!baseUrl || !anonKey) {
    return json(503, { error: "Account trial service is not configured." });
  }
  const fetcher = dependencies.fetcher ?? fetch;

  try {
    const authResponse = await fetcher(`${baseUrl}/auth/v1/user`, {
      method: "GET",
      headers: { apikey: anonKey, authorization },
    });
    if (!authResponse.ok) {
      return json(401, { error: "Authenticated session required." });
    }
    const user: unknown = await authResponse.json();
    if (!isObject(user) || typeof user.id !== "string") {
      return json(401, { error: "Authenticated session required." });
    }

    const rpcResponse = await fetcher(
      `${baseUrl}/rest/v1/rpc/claim_account_premium_trial`,
      {
        method: "POST",
        headers: {
          apikey: anonKey,
          authorization,
          "content-type": "application/json",
        },
        body: "{}",
      },
    );
    if (!rpcResponse.ok) {
      const status = rpcResponse.status === 401 || rpcResponse.status === 403
        ? rpcResponse.status
        : 502;
      return json(status, {
        error:
          "The account trial could not be processed. No access was granted.",
      });
    }
    const result = parseAccountTrialClaim(await rpcResponse.json());
    if (!result) {
      return json(502, {
        error: "The account trial service returned an invalid result.",
      });
    }
    return json(200, result as unknown as Record<string, unknown>);
  } catch {
    return json(502, {
      error: "The account trial could not be verified. No access was granted.",
    });
  }
}

if (import.meta.main) {
  Deno.serve((request) => handleFreeTrialRequest(request));
}
