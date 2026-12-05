// delete-user: the signed-in user deletes their own account (Build 0.7, Phase 4).
//
// 1. Calls request_account_deletion() AS THE USER (their JWT). The database refuses while a booking is in
//    progress, a case is open or a payout is still due, and otherwise anonymises the profile, soft-deletes
//    the listings and returns the user's own KYC file paths.
// 2. With the service-role key (Edge Function secret, never in the apps): removes those KYC files from the
//    private `kyc` bucket and deletes the auth user. The anonymised profile stays, because bookings,
//    ledger rows and audit rows point at it (the profiles -> auth.users cascade was dropped).
//
// Response: 200 {ok: true, warnings: []} or 4xx {error: "<CODE>"} with the database error code.
// A warning means the profile is already anonymised but a clean-up step failed: an admin finishes it in
// the Supabase dashboard (the function logs the user id).
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, env, json } from "../_shared/http.ts";

const CODE = /^[A-Z][A-Z0-9_]+$/;

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);

  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "NOT_AUTHENTICATED" }, 401);

  const url = env("SUPABASE_URL");
  const userClient = createClient(url, env("SUPABASE_ANON_KEY"), {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: who, error: whoError } = await userClient.auth.getUser();
  if (whoError || !who?.user) return json({ error: "NOT_AUTHENTICATED" }, 401);
  const userId = who.user.id;

  const { data, error } = await userClient.rpc("request_account_deletion");
  if (error) {
    const code = CODE.test(error.message?.trim() ?? "") ? error.message.trim() : "UNKNOWN";
    return json({ error: code }, code === "UNKNOWN" ? 500 : 409);
  }

  const admin = createClient(url, env("SUPABASE_SERVICE_ROLE_KEY"), {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const warnings: string[] = [];
  const paths: string[] = Array.isArray(data?.kyc_paths) ? data.kyc_paths : [];
  if (paths.length > 0) {
    const { error: removeError } = await admin.storage.from("kyc").remove(paths);
    if (removeError) {
      warnings.push("KYC_FILES_NOT_REMOVED");
      console.error(`delete-user ${userId}: KYC files not removed: ${removeError.message}`);
    }
  }
  // Build 1.5: the profile photo lives in the public avatars bucket under the user's own folder.
  const { data: avatars } = await admin.storage.from("avatars").list(userId, { limit: 100 });
  const avatarPaths = (avatars ?? []).map((f) => `${userId}/${f.name}`);
  if (avatarPaths.length > 0) {
    const { error: avatarError } = await admin.storage.from("avatars").remove(avatarPaths);
    if (avatarError) {
      warnings.push("AVATAR_NOT_REMOVED");
      console.error(`delete-user ${userId}: avatar not removed: ${avatarError.message}`);
    }
  }
  const { error: deleteError } = await admin.auth.admin.deleteUser(userId);
  if (deleteError) {
    warnings.push("AUTH_USER_NOT_DELETED");
    console.error(`delete-user ${userId}: auth user not deleted: ${deleteError.message}`);
  }
  return json({ ok: true, warnings });
});
