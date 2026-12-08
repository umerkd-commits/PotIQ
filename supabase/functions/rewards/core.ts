export type RewardsEnvironment = {
  processorToken?: string;
  supabaseUrl?: string;
  serviceRoleKey?: string;
};

export type RewardsFetch = typeof fetch;

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });

function constantTimeEqual(left: string, right: string): boolean {
  const encoder = new TextEncoder();
  const a = encoder.encode(left);
  const b = encoder.encode(right);
  let mismatch = a.length ^ b.length;
  const maxLength = Math.max(a.length, b.length);
  for (let i = 0; i < maxLength; i++) mismatch |= (a[i] ?? 0) ^ (b[i] ?? 0);
  return mismatch === 0;
}

export function createRewardsHandler(
  env: RewardsEnvironment,
  fetcher: RewardsFetch = fetch,
) {
  return async (request: Request): Promise<Response> => {
    if (request.method !== "POST") {
      return json(405, { error: "POST required." });
    }
    if (!env.processorToken || !env.supabaseUrl || !env.serviceRoleKey) {
      return json(503, { error: "Rewards processor is not configured." });
    }
    const auth = request.headers.get("authorization") ?? "";
    const suppliedToken = auth.startsWith("Bearer ") ? auth.slice(7) : "";
    if (
      !suppliedToken || !constantTimeEqual(suppliedToken, env.processorToken)
    ) {
      return json(401, { error: "Unauthorized." });
    }
    const rawBody = await request.text();
    if (rawBody.trim() !== "" && rawBody.trim() !== "{}") {
      return json(400, {
        error: "Request body must be empty; rewards are server-derived.",
      });
    }

    let rpc: Response;
    try {
      const baseUrl = env.supabaseUrl.replace(/\/+$/, "");
      rpc = await fetcher(
        `${baseUrl}/rest/v1/rpc/process_subscription_rewards`,
        {
          method: "POST",
          headers: {
            apikey: env.serviceRoleKey,
            authorization: `Bearer ${env.serviceRoleKey}`,
            "content-type": "application/json",
          },
          body: "{}",
        },
      );
    } catch {
      return json(502, {
        error: "Rewards processor could not reach the database.",
      });
    }
    if (!rpc.ok) return json(502, { error: "Rewards processing failed." });
    let result: unknown;
    try {
      result = await rpc.json();
    } catch {
      return json(502, {
        error: "Rewards processor received an invalid response.",
      });
    }
    return json(200, { result });
  };
}
