import { createRewardsHandler } from "./core.ts";

if (import.meta.main) {
  const handler = createRewardsHandler({
    processorToken: Deno.env.get("POTIQ_REWARDS_PROCESSOR_TOKEN"),
    supabaseUrl: Deno.env.get("SUPABASE_URL"),
    serviceRoleKey: Deno.env.get("SUPABASE_SERVICE_ROLE_KEY"),
  });
  Deno.serve(handler);
}
