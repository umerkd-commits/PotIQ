import { parseAccountTrialClaim } from "./core.ts";

Deno.test("valid fixed ordinary and referred trial claims are parsed", () => {
  const start = "2026-12-07T10:00:00.000Z";
  const ordinary = parseAccountTrialClaim({
    status: "started",
    active: true,
    trial_started_at: start,
    expires_at: "2026-12-21T10:00:00.000Z",
    trial_days: 14,
    will_renew: false,
    referral_attribution_id: null,
  });
  const referred = parseAccountTrialClaim({
    status: "started",
    active: true,
    trial_started_at: start,
    expires_at: "2026-12-28T10:00:00.000Z",
    trial_days: 21,
    will_renew: false,
    referral_attribution_id: "71000000-0000-4000-8000-000000000002",
  });
  if (ordinary?.trial_days !== 14 || referred?.trial_days !== 21) {
    throw new Error("valid server-owned trial result was rejected");
  }
});

Deno.test("malformed, stacking, or client-inflated trial data fails closed", () => {
  for (
    const value of [
      null,
      { status: "started", active: true, trial_days: 21 },
      {
        status: "started",
        active: true,
        trial_started_at: "2026-12-07T10:00:00.000Z",
        expires_at: "2026-12-28T10:00:00.000Z",
        trial_days: 21,
        will_renew: false,
        referral_attribution_id: null,
      },
      {
        status: "started",
        active: true,
        trial_started_at: "2026-12-07T10:00:00.000Z",
        expires_at: "2026-12-21T10:00:00.000Z",
        trial_days: 14,
        will_renew: true,
      },
    ]
  ) {
    if (parseAccountTrialClaim(value) !== null) {
      throw new Error("invalid trial response was accepted");
    }
  }
});
