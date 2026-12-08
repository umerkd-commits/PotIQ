import { createCommercialAnalyticsHandler } from "./core.ts";

if (import.meta.main) {
  const handler = createCommercialAnalyticsHandler({
    analyticsToken: Deno.env.get("POTIQ_COMMERCIAL_ANALYTICS_TOKEN"),
    supabaseUrl: Deno.env.get("SUPABASE_URL"),
    serviceRoleKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
  });
  Deno.serve(handler);
}
