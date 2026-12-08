export type DeletionAction = "submit" | "status";

export function parseDeletionAction(value: unknown): DeletionAction | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const action = (value as Record<string, unknown>).action;
  return action === "submit" || action === "status" ? action : null;
}

export function hasExplicitDeletionConsent(value: unknown): boolean {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  return (value as Record<string, unknown>).confirmation === "DELETE";
}

export function mapRequestRow(value: unknown): Record<string, unknown> | null {
  if (!value || typeof value !== "object" || Array.isArray(value)) return null;
  const row = value as Record<string, unknown>;
  if (
    typeof row.request_id !== "string" ||
    typeof row.request_status !== "string" ||
    typeof row.submitted_at !== "string"
  ) return null;
  if (
    !new Set([
      "pending",
      "in_progress",
      "policy_hold",
      "completed",
      "rejected",
    ]).has(
      row.request_status,
    )
  ) return null;
  return {
    id: row.request_id,
    status: row.request_status,
    submitted_at: row.submitted_at,
    ...(typeof row.processed_at === "string"
      ? { processed_at: row.processed_at }
      : {}),
  };
}

export function processingGate(env: {
  policyId?: string;
  retentionPolicyApproved?: string;
  deletionSemanticsApproved?: string;
  serviceRoleConfigured?: boolean;
  policyExecutionImplemented?: boolean;
}): { ready: boolean; missing: string[] } {
  const missing: string[] = [];
  if (!env.serviceRoleConfigured) missing.push("SUPABASE_SERVICE_ROLE_KEY");
  if (!env.policyId?.trim()) missing.push("ACCOUNT_DELETION_POLICY_ID");
  if (env.retentionPolicyApproved !== "true") {
    missing.push("owner-approved retention policy");
  }
  if (env.deletionSemanticsApproved !== "true") {
    missing.push("owner-approved deletion/anonymization semantics");
  }
  if (!env.policyExecutionImplemented) {
    missing.push("reviewed retention-policy executor");
  }
  return { ready: missing.length === 0, missing };
}

export function isValidProcessorRequest(value: unknown): value is {
  action: "process";
  request_id: string;
  event_key: string;
} {
  if (!value || typeof value !== "object" || Array.isArray(value)) return false;
  const body = value as Record<string, unknown>;
  return body.action === "process" &&
    typeof body.request_id === "string" &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
      .test(body.request_id) &&
    typeof body.event_key === "string" &&
    /^[A-Za-z0-9._:-]{1,100}$/.test(body.event_key);
}

export function constantTimeEqual(left: string, right: string): boolean {
  const a = new TextEncoder().encode(left);
  const b = new TextEncoder().encode(right);
  let mismatch = a.length ^ b.length;
  const length = Math.max(a.length, b.length);
  for (let i = 0; i < length; i++) mismatch |= (a[i] ?? 0) ^ (b[i] ?? 0);
  return mismatch === 0;
}

export type DeletionPreflight = {
  status: string;
  userId: string | null;
  blockers: unknown[];
};

export type DeletionProcessorDependencies = {
  preflight(requestId: string): Promise<DeletionPreflight>;
  hold(requestId: string, eventKey: string, blockers: unknown[]): Promise<void>;
  deleteAuthUser(userId: string): Promise<void>;
  complete(requestId: string, eventKey: string): Promise<void>;
};

export async function processDeletionRequest(
  requestId: string,
  eventKey: string,
  dependencies: DeletionProcessorDependencies,
): Promise<"completed" | "policy_hold"> {
  const preflight = await dependencies.preflight(requestId);
  if (preflight.status === "completed") return "completed";
  if (!["pending", "in_progress", "policy_hold"].includes(preflight.status)) {
    throw new Error("request is not eligible for processing");
  }
  if (preflight.userId === null) {
    await dependencies.complete(requestId, eventKey);
    return "completed";
  }
  if (preflight.blockers.length > 0) {
    await dependencies.hold(requestId, eventKey, preflight.blockers);
    return "policy_hold";
  }
  await dependencies.deleteAuthUser(preflight.userId);
  await dependencies.complete(requestId, eventKey);
  return "completed";
}
