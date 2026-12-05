// ops-check: the daily operations check (Build 1.6, Phase 9).
//
// Called once a day by .github/workflows/ops-check.yml with the header x-cron-secret (Edge Function secret
// CRON_SECRET, the same one purge-identity-photos uses) and the anon key as the bearer token.
// Returns service_ops_status(): the eleven Release checks plus operational alerts (failed or stalled jobs, push and
// e-mail failures, eSewa refunds, payments waiting for an admin, open reports) and an overall level ok/warn/fail.
// No personal data: check names, counts and job names only. The workflow fails (and opens an issue) on "fail".
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, env, json, safeEqual } from "../_shared/http.ts";

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const secret = Deno.env.get("CRON_SECRET") ?? "";
  if (secret.length < 16 || !safeEqual(req.headers.get("x-cron-secret") ?? "", secret)) {
    return json({ error: "NOT_ALLOWED" }, 401);
  }
  const admin = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("service_ops_status");
  if (error) return json({ level: "fail", error: error.message }, 500);
  return json(data);
});
