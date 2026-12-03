// purge-identity-photos: the retention job for handover ID and face photos (Build 0.7, Phase 4).
//
// Called once a day by .github/workflows/retention.yml with the header x-cron-secret (Edge Function secret
// CRON_SECRET) and the project's anon key as the bearer token (so the default JWT check passes).
// 1. service_identity_photos_due(100): pickup records of undisputed bookings completed more than
//    id_photo_retention_days ago whose two identity photos are still stored.
// 2. Removes the files from the private `handover` bucket through the Storage API (direct deletes from
//    storage.objects are not allowed on Supabase).
// 3. service_mark_identity_purged(ids) for the rows whose files were removed; the database logs the run
//    in rental_private.job_runs (shown on the admin overview).
// Item photos, return photos and every disputed booking are kept. Sapati's legal team confirms the period.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, env, json, safeEqual } from "../_shared/http.ts";

type Due = { handover_id: string; booking_id: string; paths: string[] };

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
  const { data, error } = await admin.rpc("service_identity_photos_due", { p_limit: 100 });
  if (error) return json({ error: error.message }, 500);
  const due: Due[] = Array.isArray(data) ? data : [];

  const purged: string[] = [];
  const failed: string[] = [];
  for (const row of due) {
    const paths = (row.paths ?? []).filter((p) => typeof p === "string" && p.length > 0);
    const { error: removeError } = await admin.storage.from("handover").remove(paths);
    if (removeError) {
      failed.push(row.handover_id);
      console.error(`purge ${row.handover_id}: ${removeError.message}`);
    } else {
      purged.push(row.handover_id);
    }
  }

  let marked = 0;
  if (purged.length > 0) {
    const { data: count, error: markError } = await admin.rpc("service_mark_identity_purged", {
      p_handover_ids: purged,
    });
    if (markError) return json({ error: markError.message, removed: purged.length }, 500);
    marked = typeof count === "number" ? count : 0;
  }
  return json({ ok: true, due: due.length, removed: purged.length, marked, failed: failed.length });
});
