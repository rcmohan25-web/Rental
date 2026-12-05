// backup-manifest: short-lived download links for the files of the private buckets (Build 1.6, Phase 9).
//
// Called by .github/workflows/backup-buckets.yml (weekly) with x-cron-secret (CRON_SECRET) and the anon key.
// Body: {bucket: "kyc" | "handover" | "payment-proof", after?: "<last name>"}. Returns up to 500 files per call as
// {bucket, files: [{name, url}], next_after}; each link works for 15 minutes. The workflow downloads them, packs
// them with the database dump and ENCRYPTS the archive (GPG, passphrase BACKUP_PASSPHRASE) before keeping it as a
// 7-day GitHub artifact. The service-role key never leaves Supabase.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, env, json, safeEqual } from "../_shared/http.ts";

const BUCKETS = new Set(["kyc", "handover", "payment-proof"]);

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const secret = Deno.env.get("CRON_SECRET") ?? "";
  if (secret.length < 16 || !safeEqual(req.headers.get("x-cron-secret") ?? "", secret)) {
    return json({ error: "NOT_ALLOWED" }, 401);
  }
  let body: { bucket?: string; after?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_VALUE" }, 400);
  }
  const bucket = body.bucket ?? "";
  if (!BUCKETS.has(bucket)) return json({ error: "INVALID_VALUE" }, 400);

  const admin = createClient(env("SUPABASE_URL"), env("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await admin.rpc("service_bucket_objects", {
    p_bucket: bucket,
    p_after: body.after ?? null,
    p_limit: 500,
  });
  if (error) return json({ error: error.message }, 500);
  const names: string[] = (Array.isArray(data) ? data : []).map((r: { name: string }) => r.name);
  const files: { name: string; url: string }[] = [];
  for (let i = 0; i < names.length; i += 100) {
    const chunk = names.slice(i, i + 100);
    const { data: signed, error: signError } = await admin.storage.from(bucket).createSignedUrls(chunk, 900);
    if (signError) return json({ error: signError.message }, 500);
    for (const s of signed ?? []) {
      if (s.signedUrl && s.path) files.push({ name: s.path, url: s.signedUrl });
    }
  }
  return json({ bucket, files, next_after: names.length === 500 ? names[names.length - 1] : null });
});
