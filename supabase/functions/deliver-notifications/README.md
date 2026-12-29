# deliver-notifications (Edge Function, Deno / TypeScript)

Sends the queued **push notifications** (Firebase Cloud Messaging) and **e-mails** (Gmail SMTP).

How it runs:
1. Every new row in `notifications` queues deliveries in `notification_deliveries` (trigger): a push when the user has
   a registered phone and push is on, an e-mail for `booking_renter_accepted`, `booking_payment_verified` and
   `booking_completed`, `complaint_received` and `complaint_answered` when e-mail is on. Muted events queue nothing. The in-app bell is unchanged.
2. pg_cron runs `rental_private.run_notification_delivery()` every minute. When work is waiting it calls this function
   through pg_net with the header `x-cron-secret`. The URL and the secret come from Vault (`rental_functions_url`,
   `rental_cron_secret`).
3. The function claims up to 50 rows (`service_claim_deliveries`), sends them and reports back
   (`service_finish_deliveries`). Failed rows are tried twice more, two minutes apart. Tokens Firebase no longer knows
   are deleted.

Secrets (Edge Function secrets, never in git):

| Secret | Value |
| --- | --- |
| `CRON_SECRET` | already set for purge-identity-photos; the same value goes into Vault as `rental_cron_secret` |
| `FCM_SERVICE_ACCOUNT` | the whole JSON key file from Firebase (Project settings > Service accounts > Generate new private key) |
| `GMAIL_USER` | the Gmail address that sends, for example `rental.sapati@gmail.com` |
| `GMAIL_APP_PASSWORD` | a 16-character Google app password for that account (needs 2-Step Verification) |
| `MAIL_FROM_NAME` | optional, default `Rental by Sapati` |

E-mail uses port 465 (SSL): Supabase Edge Functions may not open ports 25 or 587.

Deploy and set up: `docs/operations/push-and-email.md`.

The push and e-mail texts mirror `apps/mobile/lib/features/notifications/application/notification_text.dart`;
change both together.
