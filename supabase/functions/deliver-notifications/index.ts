// deliver-notifications: sends the queued push notifications and e-mails.
//
// Called every minute by pg_cron through pg_net (rental_private.run_notification_delivery) when work is waiting,
// with the header x-cron-secret (Edge Function secret CRON_SECRET, same value as the Vault secret
// rental_cron_secret). Deployed with verify_jwt = false (supabase/config.toml), so the cron secret is the only key.
// 1. service_claim_deliveries(50): open rows of notification_deliveries with what each send needs.
// 2. Push: Firebase Cloud Messaging HTTP v1 with a service-account token (secret FCM_SERVICE_ACCOUNT, the JSON key
//    file). Tokens Firebase reports as unregistered are returned as invalid and deleted by the database.
// 3. E-mail: Gmail SMTP over port 465 (SSL; Edge Functions may not use ports 25 or 587) with an app password
//    (secrets GMAIL_USER, GMAIL_APP_PASSWORD). Only booking accepted, payment verified and booking settled.
// 4. service_finish_deliveries(results). Failed rows are retried twice more, two minutes apart.
// Texts mirror apps/mobile/lib/features/notifications/application/notification_text.dart: keep them in step.
import { createClient } from "jsr:@supabase/supabase-js@2";
import { SMTPClient } from "https://deno.land/x/denomailer@1.6.0/mod.ts";
import { corsHeaders, env, json, safeEqual } from "../_shared/http.ts";

type Delivery = {
  id: number;
  channel: "push" | "email";
  notification_id: string;
  event: string;
  booking_id: string | null;
  conversation_id?: string | null;
  role: "borrower" | "renter" | "admin" | "none";
  item_title: string | null;
  display_name: string | null;
  tokens: string[] | null;
  email: string | null;
};
type Result = { id: number; ok: boolean; error?: string; skipped?: boolean; invalid_tokens?: string[] };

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
  const { data, error } = await admin.rpc("service_claim_deliveries", { p_limit: 50 });
  if (error) return json({ error: error.message }, 500);
  const rows: Delivery[] = Array.isArray(data) ? data : [];
  if (rows.length === 0) return json({ ok: true, claimed: 0 });

  const results: Result[] = [];
  let fcm: FcmSender | null = null;
  let fcmProblem = "FCM_SERVICE_ACCOUNT not set";
  try {
    fcm = await FcmSender.fromEnv();
  } catch (e) {
    fcmProblem = `Firebase sign-in failed: ${String(e).slice(0, 300)}`;
  }
  const mail = MailSender.fromEnv();
  try {
    for (const row of rows) {
      try {
        if (row.channel === "push") results.push(await sendPush(fcm, fcmProblem, row));
        else results.push(await sendEmail(mail, row));
      } catch (e) {
        results.push({ id: row.id, ok: false, error: String(e).slice(0, 400) });
      }
    }
  } finally {
    await mail?.close();
  }

  const { error: finishError } = await admin.rpc("service_finish_deliveries", { p_results: results });
  if (finishError) return json({ error: finishError.message, claimed: rows.length }, 500);
  return json({
    ok: true,
    claimed: rows.length,
    sent: results.filter((r) => r.ok).length,
    failed: results.filter((r) => !r.ok && !r.skipped).length,
    skipped: results.filter((r) => r.skipped).length,
  });
});

// ---------------------------------------------------------------- push

async function sendPush(fcm: FcmSender | null, problem: string, row: Delivery): Promise<Result> {
  const tokens = (row.tokens ?? []).filter((t) => typeof t === "string" && t.length > 0);
  if (tokens.length === 0) return { id: row.id, ok: true, skipped: true };
  if (!fcm) return { id: row.id, ok: false, error: problem };
  const text = pushText(row);
  const data: Record<string, string> = {
    notification_id: row.notification_id,
    event: row.event,
    role: row.role,
    booking_id: row.booking_id ?? "",
    conversation_id: row.conversation_id ?? "",
    item_title: row.item_title ?? "",
  };
  const invalid: string[] = [];
  let delivered = 0;
  let lastError = "";
  for (const token of tokens) {
    const outcome = await fcm.send(token, text.title, text.body, data);
    if (outcome === "ok") delivered++;
    else if (outcome === "invalid") invalid.push(token);
    else lastError = outcome;
  }
  if (delivered > 0 || (invalid.length === tokens.length && !lastError)) {
    return { id: row.id, ok: delivered > 0, skipped: delivered === 0, invalid_tokens: invalid };
  }
  return { id: row.id, ok: false, error: lastError || "no device accepted the message", invalid_tokens: invalid };
}

class FcmSender {
  private accessToken = "";
  private expiresAt = 0;

  private constructor(private readonly key: ServiceAccount) {}

  static async fromEnv(): Promise<FcmSender | null> {
    const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (!raw) return null;
    const key = JSON.parse(raw) as ServiceAccount;
    if (!key.client_email || !key.private_key || !key.project_id) throw new Error("FCM_SERVICE_ACCOUNT is incomplete");
    const sender = new FcmSender(key);
    await sender.token();
    return sender;
  }

  /** "ok", "invalid" (token unknown to Firebase) or an error text. */
  async send(token: string, title: string, body: string, data: Record<string, string>): Promise<string> {
    const response = await fetch(
      `https://fcm.googleapis.com/v1/projects/${this.key.project_id}/messages:send`,
      {
        method: "POST",
        headers: { Authorization: `Bearer ${await this.token()}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token,
            notification: { title, body },
            data,
            android: { priority: "HIGH", notification: { tag: data.notification_id } },
          },
        }),
      },
    );
    if (response.ok) return "ok";
    const text = await response.text();
    if (response.status === 404 || text.includes("UNREGISTERED") ||
      (response.status === 400 && text.includes("registration token"))) return "invalid";
    return `FCM ${response.status}: ${text.slice(0, 200)}`;
  }

  private async token(): Promise<string> {
    const now = Math.floor(Date.now() / 1000);
    if (this.accessToken && now < this.expiresAt - 60) return this.accessToken;
    const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
    const claims = b64url(JSON.stringify({
      iss: this.key.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: this.key.token_uri ?? "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }));
    const signingKey = await crypto.subtle.importKey(
      "pkcs8",
      pemToDer(this.key.private_key),
      { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
      false,
      ["sign"],
    );
    const signature = new Uint8Array(
      await crypto.subtle.sign("RSASSA-PKCS1-v1_5", signingKey, new TextEncoder().encode(`${header}.${claims}`)),
    );
    const response = await fetch(this.key.token_uri ?? "https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: `${header}.${claims}.${b64url(signature)}`,
      }),
    });
    if (!response.ok) throw new Error(`Google token ${response.status}: ${(await response.text()).slice(0, 200)}`);
    const body = await response.json() as { access_token: string; expires_in: number };
    this.accessToken = body.access_token;
    this.expiresAt = now + (body.expires_in ?? 3600);
    return this.accessToken;
  }
}

type ServiceAccount = { client_email: string; private_key: string; project_id: string; token_uri?: string };

function b64url(input: string | Uint8Array): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const base64 = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const binary = atob(base64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

/** Short title and body for the phone's notification shade. */
export function pushText(row: Pick<Delivery, "event" | "role" | "item_title">): { title: string; body: string } {
  const item = row.item_title ?? "your booking";
  // The database still says "renter" for the Owner (docs/adr/ADR-007).
  const owner = row.role === "renter";
  switch (row.event) {
    case "welcome":
      return { title: "Welcome to Rental", body: "Submit your ID once, then you can borrow and lend." };
    case "booking_requested":
      return owner
        ? { title: "New request", body: `Someone wants to rent ${item}. Accept or decline it.` }
        : { title: "Request sent", body: `The Owner of ${item} must accept before anything is confirmed.` };
    case "booking_declined":
      return { title: "Request declined", body: `The request for ${item} was declined. Nothing was charged.` };
    case "booking_expired":
      return { title: "Request expired", body: `Nobody answered the request for ${item} in time. Nothing was charged.` };
    case "booking_cancelled":
      return { title: "Booking cancelled", body: `The booking for ${item} was cancelled.` };
    case "booking_renter_accepted":
      return owner
        ? { title: "You accepted", body: `Sapati checks both IDs, then the Renter can pay for ${item}.` }
        : { title: "Request accepted", body: `The Owner accepted ${item}. Sapati checks the order next.` };
    case "booking_awaiting_payment":
      return owner
        ? { title: "Waiting for payment", body: `The Renter can now pay for ${item}.` }
        : { title: "Pay now", body: `Your booking for ${item} is approved. Pay with eSewa (test mode) or by QR.` };
    case "booking_payment_submitted":
      return { title: "Payment sent for checking", body: `Sapati is checking the payment for ${item}.` };
    case "booking_payment_verified":
      return owner
        ? { title: "Payment verified", body: `Hand over ${item}. Ask the Renter for the 6-digit code.` }
        : { title: "Payment verified", body: `Show your handover code when you receive ${item}.` };
    case "booking_handed_over":
      return {
        title: "Item handed over",
        body: owner ? `${item} is with the Renter now.` : `Confirm you received ${item} in good condition.`,
      };
    case "booking_returned":
      return { title: "Item returned", body: `The return of ${item} is recorded. Sapati settles the booking next.` };
    case "booking_completed":
      return {
        title: "Booking completed",
        body: owner
          ? `Your earning for ${item} is due. You can rate the Renter.`
          : `Your deposit refund for ${item} is due. You can rate the Owner.`,
      };
    case "booking_disputed":
      return { title: "Sapati is reviewing this booking", body: `An issue with ${item} is open. Check the booking.` };
    case "payout_paid":
      return { title: "Earning paid", body: `Sapati recorded the payout for ${item}.` };
    case "refund_paid":
      return { title: "Deposit refunded", body: `Sapati recorded your deposit refund for ${item}.` };
    case "reminder_return_tomorrow":
      return { title: "Return due tomorrow", body: owner ? `${item} should come back tomorrow.` : `Please return ${item} tomorrow.` };
    case "reminder_return_today":
      return { title: "Return due today", body: owner ? `${item} should come back today.` : `Please return ${item} today.` };
    case "reminder_pickup_today":
      return {
        title: "Handover day",
        body: owner ? `Hand over ${item} with the Renter's code and ID check.` : `Receive ${item} and show your handover code.`,
      };
    case "reminder_pay_now":
      return { title: "Payment still open", body: `Pay for ${item} soon, or the dates may go to someone else.` };
    case "reminder_request_expiring":
      return { title: "Request expires soon", body: `Answer the request for ${item} before it expires.` };
    case "review_received":
      return { title: "New rating", body: `You were rated for ${item}.` };
    case "report_reviewed":
      return { title: "Report reviewed", body: "Sapati reviewed the report you sent. Thank you." };
    case "chat_message":
      return { title: "New message", body: `You have a new message about ${item}.` };
    case "conversation_message":
      return { title: "New message", body: `You have a new message about ${row.item_title ?? "a listing"}.` };
    case "review_hidden":
      return { title: "Review removed", body: "Sapati removed a review you wrote because it broke the terms." };
    case "gateway_refund_due":
      return { title: "eSewa payment to refund", body: `An eSewa payment for ${item} could not be used.` };
    case "message_reported":
      return { title: "Chat message reported", body: `A chat message about ${item} was reported.` };
    case "complaint_received":
      return { title: "Complaint received", body: "Sapati received your complaint. The app shows its number and the date of the answer." };
    case "complaint_in_review":
      return { title: "Complaint in review", body: "An admin is looking at your complaint." };
    case "complaint_answered":
      return { title: "Complaint answered", body: "Sapati answered your complaint. Open the app to read the answer." };
    case "complaint_submitted":
      return { title: "New complaint", body: "A user sent a complaint. Answer it in the admin panel." };
    default:
      return { title: "Update", body: `There is an update on ${item}.` };
  }
}

// ---------------------------------------------------------------- e-mail

class MailSender {
  private constructor(private readonly client: SMTPClient, readonly from: string) {}

  static fromEnv(): MailSender | null {
    const user = Deno.env.get("GMAIL_USER");
    const password = Deno.env.get("GMAIL_APP_PASSWORD");
    if (!user || !password) return null;
    const client = new SMTPClient({
      connection: { hostname: "smtp.gmail.com", port: 465, tls: true, auth: { username: user, password } },
    });
    const name = Deno.env.get("MAIL_FROM_NAME") ?? "Rental by Sapati";
    return new MailSender(client, `${name} <${user}>`);
  }

  async send(to: string, subject: string, text: string, html: string): Promise<void> {
    await this.client.send({ from: this.from, to, subject, content: text, html });
  }

  async close(): Promise<void> {
    try {
      await this.client.close();
    } catch (_) {
      // Already closed.
    }
  }
}

async function sendEmail(mail: MailSender | null, row: Delivery): Promise<Result> {
  if (!row.email) return { id: row.id, ok: true, skipped: true };
  if (!mail) return { id: row.id, ok: false, error: "GMAIL_USER or GMAIL_APP_PASSWORD not set" };
  const text = emailText(row);
  if (!text) return { id: row.id, ok: true, skipped: true };
  await mail.send(row.email, text.subject, text.lines.join("\n\n"), emailHtml(row.display_name, text));
  return { id: row.id, ok: true };
}

type EmailText = { subject: string; heading: string; lines: string[] };

export function emailText(row: Pick<Delivery, "event" | "role" | "item_title">): EmailText | null {
  const item = row.item_title ?? "your booking";
  // The database still says "renter" for the Owner (docs/adr/ADR-007).
  const owner = row.role === "renter";
  const footer = "Open the Rental app for the details. Payments, payouts and refunds are handled by Sapati.";
  switch (row.event) {
    case "booking_renter_accepted":
      return owner
        ? { subject: `You accepted the request for ${item}`, heading: "Request accepted",
          lines: [`You accepted the request for ${item}.`, "Sapati checks both IDs, then the Renter can pay.", footer] }
        : { subject: `Your request for ${item} was accepted`, heading: "Request accepted",
          lines: [`Good news: the Owner accepted your request for ${item}.`, "Sapati checks the order next, then you can pay.", footer] };
    case "booking_payment_verified":
      return owner
        ? { subject: `Payment verified for ${item}`, heading: "Payment verified",
          lines: [`The Renter's payment for ${item} is verified.`, "Deliver the item on the agreed day and ask for the 6-digit handover code.", footer] }
        : { subject: `Payment verified for ${item}`, heading: "Payment verified",
          lines: [`Your payment for ${item} is verified.`, "Your handover code is in the app. Share it only when you have the item.", footer] };
    case "booking_completed":
      return owner
        ? { subject: `Booking completed: ${item}`, heading: "Booking completed",
          lines: [`The booking for ${item} is settled.`, "Your earning is due; Sapati records the payout in the app.", footer] }
        : { subject: `Booking completed: ${item}`, heading: "Booking completed",
          lines: [`The booking for ${item} is settled.`, "Your deposit refund is due; Sapati records it in the app.", footer] };
    case "complaint_received":
      return { subject: "Sapati received your complaint", heading: "Complaint received",
        lines: ["We received your complaint.", "Its number and the date of our answer are in the Rental app: Profile > Help and contact > My complaints."] };
    case "complaint_answered":
      return { subject: "Sapati answered your complaint", heading: "Complaint answered",
        lines: ["We answered your complaint.", "Read the answer in the Rental app: Profile > Help and contact > My complaints."] };
    default:
      return null;
  }
}

function escapeHtml(s: string): string {
  return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");
}

function emailHtml(name: string | null, text: EmailText): string {
  const hello = name ? `Hello ${escapeHtml(name)},` : "Hello,";
  const paragraphs = text.lines.map((l) => `<p style="margin:0 0 14px;font-size:15px;line-height:1.5;color:#0F1B3D">${escapeHtml(l)}</p>`).join("");
  return `<!doctype html><html><body style="margin:0;background:#F7F8FC;font-family:Arial,Helvetica,sans-serif">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px">
<table role="presentation" width="520" cellpadding="0" cellspacing="0" style="max-width:520px;background:#FFFFFF;border-radius:16px;overflow:hidden">
<tr><td style="background:#0F1B3D;padding:20px 24px;color:#FFFFFF;font-size:18px;font-weight:bold">Rental by Sapati</td></tr>
<tr><td style="padding:24px">
<h1 style="margin:0 0 14px;font-size:22px;color:#0F1B3D">${escapeHtml(text.heading)}</h1>
<p style="margin:0 0 14px;font-size:15px;color:#0F1B3D">${hello}</p>${paragraphs}
</td></tr>
<tr><td style="padding:16px 24px;background:#F7F8FC;font-size:12px;color:#5B6478">You get this e-mail because you use Rental. Turn e-mails off in the app: Profile &gt; Notifications.</td></tr>
</table></td></tr></table></body></html>`;
}
