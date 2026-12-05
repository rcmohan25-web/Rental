// deno test supabase/functions/_shared/esewa_test.ts  (no network, no imports)
import {
  amountText,
  callbackIsSigned,
  decodeCallback,
  esewaConfig,
  formFields,
  hmacBase64,
  parseStatus,
  signedMessage,
  statusUrl,
} from "./esewa.ts";

function assert(cond: unknown, msg: string): void {
  if (!cond) throw new Error(msg);
}

const cfg = esewaConfig(() => undefined);

Deno.test("test mode is the default and uses the public test merchant", () => {
  assert(cfg.mode === "test", "mode");
  assert(cfg.productCode === "EPAYTEST", "product code");
  assert(cfg.formUrl.startsWith("https://rc-epay.esewa.com.np/"), "test form url");
});

Deno.test("live mode refuses to start without its own values", () => {
  let threw = false;
  try {
    esewaConfig((n) => (n === "ESEWA_MODE" ? "live" : undefined));
  } catch {
    threw = true;
  }
  assert(threw, "live without secrets must throw");
});

Deno.test("HMAC matches an independent implementation (Python hmac)", async () => {
  const sig = await hmacBase64(
    "8gBm/:&EnhH.1/q",
    "total_amount=100,transaction_uuid=11-201-13,product_code=EPAYTEST",
  );
  assert(sig === "5DZywcrTKD0gia/rsSMcrRHmJl+4Tbol6S+lWgdJ94E=", `signature ${sig}`);
});

Deno.test("form fields sign total, transaction and product", async () => {
  const f = await formFields(cfg, { transaction_uuid: "RNT-261205-abc", amount: 6300 });
  assert(f.total_amount === "6300" && f.amount === "6300" && f.tax_amount === "0", "amounts");
  const again = await hmacBase64(cfg.secretKey, signedMessage(f, f.signed_field_names));
  assert(again === f.signature, "signature over the listed fields");
});

Deno.test("amounts must be whole NPR", () => {
  for (const bad of [0, -5, 12.5, Number.NaN]) {
    let threw = false;
    try {
      amountText(bad);
    } catch {
      threw = true;
    }
    assert(threw, `amount ${bad} must be refused`);
  }
});

Deno.test("a genuine callback verifies; a forged one does not", async () => {
  const body = {
    transaction_code: "0007ZJB",
    status: "COMPLETE",
    total_amount: "6300",
    transaction_uuid: "RNT-261205-abc",
    product_code: "EPAYTEST",
    signed_field_names: "transaction_code,status,total_amount,transaction_uuid,product_code,signed_field_names",
  } as Record<string, string>;
  body.signature = await hmacBase64(cfg.secretKey, signedMessage(body, body.signed_field_names));
  const data = btoa(JSON.stringify(body));
  const cb = decodeCallback(data);
  assert(cb !== null, "decoded");
  assert(await callbackIsSigned(cfg, cb!), "genuine callback");
  const forged = { ...cb!, total_amount: "1" };
  assert(!(await callbackIsSigned(cfg, forged)), "changed amount must fail");
  const unsignedAmount = { ...cb!, signed_field_names: "transaction_code,status" };
  assert(!(await callbackIsSigned(cfg, unsignedAmount)), "the three key fields must be signed");
  assert(decodeCallback("not base64 json!") === null, "garbage is refused");
});

Deno.test("status parsing and URL", () => {
  const s = parseStatus({ status: "complete", ref_id: "0007ZJB", total_amount: "6,300.0" });
  assert(s.status === "COMPLETE" && s.refId === "0007ZJB" && s.totalAmount === 6300, "parsed");
  const p = parseStatus(null);
  assert(p.status === "UNKNOWN" && p.refId === null, "empty");
  const url = statusUrl(cfg, "RNT-1", 6300);
  assert(url.includes("product_code=EPAYTEST") && url.includes("total_amount=6300"), url);
});
