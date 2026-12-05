// eSewa ePay v2 helpers (Build 1.3, TEST MODE). Pure functions with no imports, so `deno test` runs them offline
// (supabase/functions/_shared/esewa_test.ts). Owner: Srijan (built by Mohan).
//
// ePay v2 in short:
// 1. The app posts a form to the eSewa page with amount, tax_amount, total_amount, transaction_uuid, product_code,
//    product_service_charge, product_delivery_charge, success_url, failure_url, signed_field_names and signature.
//    signature = base64( HMAC-SHA256( secret, "total_amount=<a>,transaction_uuid=<t>,product_code=<p>" ) ).
// 2. After payment eSewa redirects to success_url?data=<base64 JSON> whose fields are signed the same way, listed in
//    its own signed_field_names. A valid signature only proves eSewa sent it; it is never trusted alone.
// 3. The server asks eSewa's status API (product_code, total_amount, transaction_uuid). Only status COMPLETE from
//    that call verifies a booking (rental's service_complete_gateway_payment).
// Test mode uses eSewa's PUBLIC test merchant (EPAYTEST and its published secret): no real money moves.

export type EsewaConfig = {
  mode: "test" | "live";
  productCode: string;
  secretKey: string;
  formUrl: string;
  statusUrl: string;
  successUrl: string;
  failureUrl: string;
};

/** eSewa's published test merchant. Never a real secret. */
export const ESEWA_TEST = {
  productCode: "EPAYTEST",
  secretKey: "8gBm/:&EnhH.1/q",
  formUrl: "https://rc-epay.esewa.com.np/api/epay/main/v2/form",
  statusUrl: "https://rc.esewa.com.np/api/epay/transaction/status/",
};

/** Reads the configuration. Live mode needs every value set explicitly (and is not used in this prototype). */
export function esewaConfig(get: (name: string) => string | undefined): EsewaConfig {
  const mode = (get("ESEWA_MODE") ?? "test").toLowerCase() === "live" ? "live" : "test";
  const pick = (name: string, fallback: string) => {
    const v = get(name);
    if (v && v.trim().length > 0) return v.trim();
    if (mode === "live") throw new Error(`Missing environment variable ${name} for live eSewa`);
    return fallback;
  };
  return {
    mode,
    productCode: pick("ESEWA_PRODUCT_CODE", ESEWA_TEST.productCode),
    secretKey: pick("ESEWA_SECRET_KEY", ESEWA_TEST.secretKey),
    formUrl: pick("ESEWA_FORM_URL", ESEWA_TEST.formUrl),
    statusUrl: pick("ESEWA_STATUS_URL", ESEWA_TEST.statusUrl),
    // The app never loads these pages: its web view stops at them and reads the result.
    successUrl: pick("ESEWA_SUCCESS_URL", "https://rental.sapati.com/esewa/success"),
    failureUrl: pick("ESEWA_FAILURE_URL", "https://rental.sapati.com/esewa/failure"),
  };
}

/** base64(HMAC-SHA256(secret, message)). */
export async function hmacBase64(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message)));
  let binary = "";
  for (const b of sig) binary += String.fromCharCode(b);
  return btoa(binary);
}

/** The message eSewa signs: "name=value" for each signed field, joined by commas, in the listed order. */
export function signedMessage(fields: Record<string, unknown>, signedFieldNames: string): string {
  return signedFieldNames
    .split(",")
    .map((n) => n.trim())
    .filter((n) => n.length > 0)
    .map((n) => `${n}=${fields[n] ?? ""}`)
    .join(",");
}

/** Whole NPR as eSewa expects it (no decimals for whole amounts). */
export function amountText(amount: number): string {
  if (!Number.isFinite(amount) || amount <= 0 || Math.trunc(amount) !== amount) {
    throw new Error("INVALID_MONEY");
  }
  return String(amount);
}

/** The form fields for one intent. The whole total is the product amount: no tax or charges are added here. */
export async function formFields(
  cfg: EsewaConfig,
  intent: { transaction_uuid: string; amount: number },
): Promise<Record<string, string>> {
  const total = amountText(intent.amount);
  const fields: Record<string, string> = {
    amount: total,
    tax_amount: "0",
    total_amount: total,
    transaction_uuid: intent.transaction_uuid,
    product_code: cfg.productCode,
    product_service_charge: "0",
    product_delivery_charge: "0",
    success_url: cfg.successUrl,
    failure_url: cfg.failureUrl,
    signed_field_names: "total_amount,transaction_uuid,product_code",
  };
  fields.signature = await hmacBase64(cfg.secretKey, signedMessage(fields, fields.signed_field_names));
  return fields;
}

export type EsewaCallback = {
  transaction_code?: string;
  status?: string;
  total_amount?: string | number;
  transaction_uuid?: string;
  product_code?: string;
  signed_field_names?: string;
  signature?: string;
};

/** Decodes the `data` query value of the success redirect. Null when it is not base64 JSON. */
export function decodeCallback(data: string): EsewaCallback | null {
  try {
    const text = atob(data.replace(/-/g, "+").replace(/_/g, "/").replace(/\s/g, ""));
    const value = JSON.parse(text);
    return value && typeof value === "object" ? value as EsewaCallback : null;
  } catch {
    return null;
  }
}

/** Constant-time comparison of two strings. */
export function sameText(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return diff === 0;
}

/** True when the callback carries a valid signature over its own signed fields, including the three that matter. */
export async function callbackIsSigned(cfg: EsewaConfig, cb: EsewaCallback): Promise<boolean> {
  const names = (cb.signed_field_names ?? "").split(",").map((n) => n.trim());
  if (!cb.signature || !["total_amount", "transaction_uuid", "product_code"].every((n) => names.includes(n))) {
    return false;
  }
  const expected = await hmacBase64(
    cfg.secretKey,
    signedMessage(cb as Record<string, unknown>, cb.signed_field_names!),
  );
  return sameText(expected, cb.signature);
}

export type EsewaStatus = { status: string; refId: string | null; totalAmount: number | null };

/** The status API answer: {product_code, transaction_uuid, total_amount, status, ref_id}. */
export function parseStatus(body: unknown): EsewaStatus {
  const o = (body && typeof body === "object" ? body : {}) as Record<string, unknown>;
  const status = typeof o.status === "string" ? o.status.trim().toUpperCase() : "UNKNOWN";
  const ref = typeof o.ref_id === "string" && o.ref_id.trim().length > 0 ? o.ref_id.trim() : null;
  const raw = typeof o.total_amount === "number"
    ? o.total_amount
    : Number(String(o.total_amount ?? "").replace(/,/g, ""));
  return { status, refId: ref, totalAmount: Number.isFinite(raw) ? raw : null };
}

/** The status URL for one transaction. */
export function statusUrl(cfg: EsewaConfig, transactionUuid: string, amount: number): string {
  const q = new URLSearchParams({
    product_code: cfg.productCode,
    total_amount: amountText(amount),
    transaction_uuid: transactionUuid,
  });
  return `${cfg.statusUrl}?${q.toString()}`;
}
