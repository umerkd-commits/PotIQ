import {
  constantTimeEqual,
  hasExplicitDeletionConsent,
  isValidProcessorRequest,
  mapRequestRow,
  parseDeletionAction,
  processDeletionRequest,
} from "./core.ts";

const corsHeaders = {
  "access-control-allow-origin": "*",
  "access-control-allow-headers":
    "authorization, apikey, content-type, x-client-info",
  "access-control-allow-methods": "POST, OPTIONS",
  "content-type": "application/json; charset=utf-8",
};

function response(status: number, value: Record<string, unknown>): Response {
  return new Response(JSON.stringify(value), { status, headers: corsHeaders });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return response(405, { error: "POST required." });
  }

  const baseUrl = Deno.env.get("SUPABASE_URL");
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const authorization = request.headers.get("authorization");
  if (!baseUrl || !anonKey) {
    return response(503, {
      error: "Deletion request service is not configured.",
    });
  }
  let body: unknown;
  try {
    const raw = await request.text();
    if (raw.length > 2048) {
      return response(413, { error: "Request is too large." });
    }
    body = JSON.parse(raw);
  } catch {
    return response(400, { error: "A valid JSON request is required." });
  }
  if (isValidProcessorRequest(body)) {
    const processorSecret = Deno.env.get("ACCOUNT_DELETION_PROCESSOR_TOKEN");
    const providedSecret = request.headers.get("x-potiq-processor-token") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (
      !processorSecret || !constantTimeEqual(providedSecret, processorSecret)
    ) {
      return response(401, {
        error: "Trusted processor authorization required.",
      });
    }
    if (!serviceRoleKey) {
      return response(503, { error: "Trusted processor is not configured." });
    }
    const root = baseUrl.replace(/\/$/, "");
    const adminHeaders = {
      apikey: serviceRoleKey,
      authorization: `Bearer ${serviceRoleKey}`,
      "content-type": "application/json",
    };
    const outcome = await processDeletionRequest(
      body.request_id,
      body.event_key,
      {
        async preflight(requestId) {
          const result = await fetch(
            `${root}/rest/v1/rpc/preflight_account_deletion`,
            {
              method: "POST",
              headers: adminHeaders,
              body: JSON.stringify({ p_request_id: requestId }),
            },
          );
          if (!result.ok) throw new Error("preflight failed");
          const row = await result.json() as Record<string, unknown>;
          return {
            status: typeof row.status === "string" ? row.status : "unknown",
            userId: typeof row.user_id === "string" ? row.user_id : null,
            blockers: Array.isArray(row.blockers) ? row.blockers : [],
          };
        },
        async hold(requestId, eventKey, blockers) {
          const result = await fetch(
            `${root}/rest/v1/rpc/record_account_deletion_policy_hold`,
            {
              method: "POST",
              headers: adminHeaders,
              body: JSON.stringify({
                p_request_id: requestId,
                p_event_key: eventKey,
                p_policy_id: null,
                p_details: {
                  hold_reason:
                    "Match history or shared live-match records require an owner-approved retention decision.",
                  blockers,
                  operation: "no_account_data_deleted",
                },
              }),
            },
          );
          if (!result.ok) throw new Error("policy hold failed");
        },
        async deleteAuthUser(userId) {
          // Only the trusted Edge Function receives this service-role key.
          const result = await fetch(`${root}/auth/v1/admin/users/${userId}`, {
            method: "DELETE",
            headers: adminHeaders,
          });
          if (!result.ok && result.status !== 404) {
            throw new Error("Auth Admin deletion failed");
          }
        },
        async complete(requestId, eventKey) {
          const result = await fetch(
            `${root}/rest/v1/rpc/complete_account_deletion`,
            {
              method: "POST",
              headers: adminHeaders,
              body: JSON.stringify({
                p_request_id: requestId,
                p_event_key: eventKey,
              }),
            },
          );
          if (!result.ok) throw new Error("completion audit failed");
        },
      },
    );
    return outcome === "policy_hold"
      ? response(409, {
        request_id: body.request_id,
        outcome,
        message:
          "Account has match or shared live-match records. No data was deleted.",
      })
      : response(200, { request_id: body.request_id, status: "completed" });
  }

  const action = parseDeletionAction(body);
  if (!action) {
    return response(400, { error: "Unsupported deletion request action." });
  }
  if (!authorization?.startsWith("Bearer ") || authorization.length < 40) {
    return response(401, { error: "Authenticated session required." });
  }
  if (
    action === "submit" &&
    !hasExplicitDeletionConsent(body)
  ) {
    return response(400, {
      error: "Explicit DELETE confirmation is required.",
    });
  }

  const root = baseUrl.replace(/\/$/, "");
  const rpcName = action === "submit"
    ? "request_account_deletion"
    : "my_account_deletion_requests";
  try {
    const result = await fetch(`${root}/rest/v1/rpc/${rpcName}`, {
      method: "POST",
      headers: {
        apikey: anonKey,
        authorization,
        "content-type": "application/json",
      },
      body: action === "submit"
        ? JSON.stringify({ p_confirmation: "DELETE" })
        : "{}",
    });
    if (!result.ok) {
      // Keep database details out of the public response.
      const status = result.status === 401 || result.status === 403
        ? result.status
        : 502;
      return response(status, {
        error: "The request could not be processed. Try again later.",
      });
    }
    const data: unknown = await result.json();
    if (action === "submit") {
      const row = Array.isArray(data) ? data[0] : null;
      const mapped = mapRequestRow(row);
      return mapped ? response(200, { request: mapped }) : response(502, {
        error: "The request service returned an invalid response.",
      });
    }
    const rows = Array.isArray(data) ? data.map(mapRequestRow) : null;
    if (!rows || rows.some((row) => row === null)) {
      return response(502, {
        error: "The request service returned an invalid response.",
      });
    }
    return response(200, { requests: rows });
  } catch {
    return response(502, {
      error:
        "The request could not be processed. Check the connection and retry.",
    });
  }
});
