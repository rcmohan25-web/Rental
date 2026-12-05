// esewa: eSewa ePay v2 in TEST MODE (Build 1.3, Phase 8). Called by the app with the user's own JWT.
//
// POST {action: "start", booking_id, terms_id, terms_accepted, app_version, idempotency_key?}
//   1. Calls start_gateway_payment AS THE USER (terms tick, amount from the booking snapshot, retry key).
//   2. Signs the ePay form fields with the merchant secret (Edge Function secret; the public test secret by default).
//   -> {intent_id, booking_id, amount, transaction_uuid, expires_at, test_mode, form_url, fields, success_url, failure_url}
//
// POST {action: "verify", intent_id, data?}
//   1. Checks that the intent belongs to the caller (service_gateway_intent).
//   2. If the app passes the success redirect's `data`, its signature must be valid and name the same transaction,
//      else 400 GATEWAY_MISMATCH (a forged callback). The callback alone never verifies anything.
//   3. Asks eSewa's status API (server to server) and records the answer with service_complete_gateway_payment,
//      which moves the booking to payment_verified only for COMPLETE and the exact amount.
//   -> {intent_id, booking_id, result, booking_status, error?}
//
// Secrets: ESEWA_MODE (test), ESEWA_PRODUCT_CODE, ESEWA_SECRET_KEY, ESEWA_SUCCESS_URL, ESEWA_FAILURE_URL (all
// optional in test mode). SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY are set by Supabase.
// No real money moves in test mode. Payouts and refunds stay manual.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { corsHeaders, env, json } from "../_shared/http.ts";
import { callbackIsSigned, decodeCallback, esewaConfig, formFields, parseStatus, statusUrl } from "../_shared/esewa.ts";

const CODE = /^[A-Z][A-Z0-9_]+$/;

function rpcError(message: string | undefined): Response {
  const text = (message ?? "").trim();
  const code = CODE.test(text) ? text : "UNKNOWN";
  return json({ error: code }, code === "UNKNOWN" ? 500 : 409);
}

Deno.serve(async (req: Request): Promise<Response> => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "METHOD_NOT_ALLOWED" }, 405);
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return json({ error: "NOT_AUTHENTICATED" }, 401);

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "INVALID_VALUE" }, 400);
  }
  const cfg = esewaConfig((name) => Deno.env.get(name));
  const url = env("SUPABASE_URL");
  const userClient = createClient(url, env("SUPABASE_ANON_KEY"), {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: who, error: whoError } = await userClient.auth.getUser();
  if (whoError || !who?.user) return json({ error: "NOT_AUTHENTICATED" }, 401);

  if (body.action === "start") {
    const { data, error } = await userClient.rpc("start_gateway_payment", {
      p_booking_id: body.booking_id,
      p_terms_accepted: body.terms_accepted === true,
      p_terms_id: body.terms_id,
      p_app_version: body.app_version,
      p_idempotency_key: body.idempotency_key ?? null,
    });
    if (error) return rpcError(error.message);
    const intent = data as { transaction_uuid: string; amount: number };
    const fields = await formFields(cfg, intent);
    return json({
      ...data,
      test_mode: cfg.mode === "test",
      form_url: cfg.formUrl,
      fields,
      success_url: cfg.successUrl,
      failure_url: cfg.failureUrl,
    });
  }

  if (body.action === "verify") {
    if (typeof body.intent_id !== "string") return json({ error: "INVALID_VALUE" }, 400);
    const admin = createClient(url, env("SUPABASE_SERVICE_ROLE_KEY"), {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data: intent, error: intentError } = await admin.rpc("service_gateway_intent", {
      p_intent_id: body.intent_id,
    });
    if (intentError) return rpcError(intentError.message);
    if (intent.borrower_id !== who.user.id) return json({ error: "NOT_ALLOWED" }, 403);

    if (typeof body.data === "string" && body.data.length > 0) {
      const cb = decodeCallback(body.data);
      if (
        !cb || !(await callbackIsSigned(cfg, cb)) || cb.transaction_uuid !== intent.transaction_uuid ||
        cb.product_code !== cfg.productCode
      ) {
        console.warn(`esewa: refused callback for intent ${intent.intent_id}`);
        return json({ error: "GATEWAY_MISMATCH" }, 400);
      }
    }

    let status = { status: "UNKNOWN", refId: null as string | null, totalAmount: null as number | null };
    try {
      const res = await fetch(statusUrl(cfg, intent.transaction_uuid, Number(intent.amount)), {
        headers: { Accept: "application/json" },
        signal: AbortSignal.timeout(15000),
      });
      status = parseStatus(await res.json());
    } catch (e) {
      console.error(`esewa: status check failed for ${intent.intent_id}: ${e}`);
      return json({
        intent_id: intent.intent_id,
        booking_id: intent.booking_id,
        result: "pending",
        booking_status: intent.booking_status,
        error: "GATEWAY_UNREACHABLE",
      });
    }
    if (status.status === "UNKNOWN") {
      return json({
        intent_id: intent.intent_id,
        booking_id: intent.booking_id,
        result: "pending",
        booking_status: intent.booking_status,
      });
    }
    const { data: result, error: completeError } = await admin.rpc("service_complete_gateway_payment", {
      p_intent_id: intent.intent_id,
      p_transaction_uuid: intent.transaction_uuid,
      p_gateway_status: status.status,
      p_total_amount: status.totalAmount,
      p_gateway_ref: status.refId,
    });
    if (completeError) return rpcError(completeError.message);
    return json(result);
  }

  return json({ error: "INVALID_VALUE" }, 400);
});
