export type AccountTrialClaim = {
  status: "started" | "already_premium" | "already_claimed" | "not_eligible";
  active: boolean;
  trial_started_at?: string;
  expires_at?: string;
  trial_days?: 14 | 21;
  will_renew?: false;
};

export function parseAccountTrialClaim(
  value: unknown,
): AccountTrialClaim | null {
  if (!isObject(value)) return null;
  const status = value.status;
  const active = value.active;
  if (
    !["started", "already_premium", "already_claimed", "not_eligible"]
      .includes(String(status)) || typeof active !== "boolean"
  ) return null;
  if (
    (status === "started" || status === "already_premium") && active !== true ||
    status === "not_eligible" && active !== false
  ) return null;

  if (status === "started" || status === "already_claimed") {
    if (
      typeof value.trial_started_at !== "string" ||
      !Number.isFinite(Date.parse(value.trial_started_at)) ||
      typeof value.expires_at !== "string" ||
      !Number.isFinite(Date.parse(value.expires_at)) ||
      (value.trial_days !== 14 && value.trial_days !== 21) ||
      value.will_renew !== false
    ) return null;
    const start = Date.parse(value.trial_started_at);
    const expiry = Date.parse(value.expires_at);
    if (
      Math.abs(expiry - start - value.trial_days * 24 * 60 * 60 * 1000) >
        60_000
    ) return null;
  }

  if (status === "started" || status === "already_claimed") {
    const hasReferralId = typeof value.referral_attribution_id === "string" &&
      /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
        .test(value.referral_attribution_id);
    if (
      value.trial_days === 21 && !hasReferralId ||
      value.trial_days === 14 && value.referral_attribution_id != null
    ) return null;
  }

  return {
    status: status as AccountTrialClaim["status"],
    active,
    ...(typeof value.trial_started_at === "string"
      ? { trial_started_at: value.trial_started_at }
      : {}),
    ...(typeof value.expires_at === "string"
      ? { expires_at: value.expires_at }
      : {}),
    ...(value.trial_days === 14 || value.trial_days === 21
      ? { trial_days: value.trial_days }
      : {}),
    ...(value.will_renew === false ? { will_renew: false as const } : {}),
  };
}

export function isObject(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
