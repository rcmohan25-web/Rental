# Security notes

**Owner: Srijan.** State after Build 0.8 (Phase 4 and 5 sections at the end). Details of each rule are in the migrations and `docs/api-contract.md` sections 5 and 10.

## Who can read and write what

| Data | Anonymous | Signed-in user | Admin |
| --- | --- | --- | --- |
| Public item cards (`public_items`) | read | read | read |
| `items`, `item_pickup_details` | active, not deleted, owner eligible (cards only) | own rows; writes only own items | read all |
| `profiles` | none | own row; may change `display_name` only | read all |
| `profile_private` | none | own row (phone, area, payout) | read all |
| `bookings` and booking records | none | only as Borrower or Renter of the booking, read only | read all |
| Borrower phone and exact address | none | only through `get_booking_contact`, and only when the booking is payment_verified or later; the Renter never gets an address | same function |
| `booking_payments` | none | submitter reads own | read all |
| `booking_handover_codes` | none | **no access**; the Borrower of a payment_verified booking reads the code through `get_handover_code` | **no access**; can only reset (`admin_reset_handover_code`) |
| `app_settings` | none | `get_public_settings()` (whitelist) | read all, write through `admin_update_setting` |
| `kyc`, `handover` buckets | none | upload into own folder; **cannot read back**; handover uploads only for own bookings from payment_verified to disputed | read |
| `booking_cases` (Build 0.6) | none | **no access**; the decision and amount only through `get_booking_settlement` | read |
| `ledger_entries` | none | own rows; payee sees `reference` and `paid_at` | read all; marks paid through `admin_mark_ledger_paid` |
| Borrower full verified name | none | the Renter of a payment_verified booking, through `get_handover_check` (never the ID photo) | read |
| `payment-proof` bucket | none | uploader reads own; upload only while the booking is awaiting_payment or payment_submitted | read |
| `item-photos` bucket | read | write into own folder; referenced photos cannot be changed or deleted | |

Role, account status, KYC status and every money column are never client-writable: column grants plus RPC-only changes.

## Rules to keep when adding code

- Every new table: RLS on, explicit grants, no default access (the default privileges are revoked).
- Every new function: `SECURITY DEFINER`, `SET search_path = ''`, `REVOKE ... FROM PUBLIC, anon`, explicit `GRANT ... TO authenticated`, caller and status checks first. Internal helpers live in `rental_private` and are not granted to clients.
- A view or read RPC that crosses an RLS boundary must expose no private column. `list_renter_inbox` returns only the Borrower's first name; `admin_list_bookings` is admin-only.
- Lock order for booking changes: item row, then booking row, then profiles. `renter_decide_booking` follows it (the auto-decline of overlapping requests would deadlock otherwise).
- Error transport: RPC errors are `RAISE EXCEPTION '<CODE>'`; the app maps the PostgREST message to the code.
- A failed attempt must not be rolled back with its counter: `record_handover` (Build 0.6) **returns** `{error: CODE_INVALID or CODE_LOCKED, attempts_left}` for a wrong code instead of raising, so the attempt counter and the 5-try lock persist. Evidence is checked **before** the code, so a missing photo never costs an attempt. The fifth wrong code locks and notifies the admins; only `admin_reset_handover_code` unlocks.
- Case decisions (`admin_resolve_case`) need a note, are audited with before and after values, and can never deduct more than the deposit. Anything above the deposit is written as `recoverable_amount` for an offline process; the app charges nothing.

## Not implemented (do not assume)

- No idempotency key on `submit_payment_proof` (a second submit fails with `INVALID_STATE`).
- No separate general-terms acceptance row; no `avatars` bucket; no review moderation.
- No content security policy on the admin web (other security headers are set in `web/_headers`).
- On a database without pg_cron the jobs run only through "Run checks now" (`admin_run_jobs`); without Vault the code
  secret stays in `rental_private` (both reported by Release checks).

## Security test evidence

Run `python -B supabase/tests/run_local_regression.py fresh` (needs the local Supabase Docker stack) and record the result in `docs/team/srijan/EVIDENCE.md`. Manual checks to add to the log before Phase 2 ends: open another user's payment proof URL, read the handover code as the Renter and as an admin, read a Renter's exact address before verification, call `admin_verify_payment` as a Borrower, send a request twice with the same retry key. **Build 0.6 (covered by `phase3_regression.test.sql`):** guess the handover code five times, hand over without the ID photo, record a return as the Borrower, read `booking_cases` as a party, settle or resolve as a non-admin, mark a payout twice.

## Phase 4 (Build 0.7)

- **Service-role-only functions.** `service_identity_photos_due` and `service_mark_identity_purged` are granted to `service_role` only **and** check the JWT role inside (`rental_private.require_service_role`). An admin token is refused (`NOT_ALLOWED`). The service-role key lives only in Edge Function secrets.
- **Edge Functions.** `delete-user` calls `request_account_deletion` with the **caller's own token** (so the database decides, with RLS and the caller's id), and only then uses the service role to remove that caller's KYC files and auth user. `purge-identity-photos` needs the `x-cron-secret` header (Edge Function secret `CRON_SECRET`, compared in constant time) and deletes only what `service_identity_photos_due` returns.
- **Account deletion is a soft delete.** The `profiles -> auth.users` cascade is dropped so deleting the auth user can never delete booking, ledger or audit history. The profile is anonymised; ID submissions, phone, area, payout details, pickup addresses, favourites and notifications are removed; listings are soft-deleted. Refused while a booking is in progress, a case is open or Sapati still owes the user money (`PAYOUT_PENDING`).
- **Retention.** Handover ID and face photos of undisputed bookings are deleted `id_photo_retention_days` after settlement (Storage API, because Supabase blocks direct deletes from `storage.objects`). Bookings that had a case, a damage report, a receipt concern or an overdue flag keep their evidence.
- **Reports** are visible only to the reporter (own rows) and admins; the reported person never learns who reported them. A trigger refuses a second open report on the same target from the same person.
- **Reviews** cannot be written directly (no INSERT grant); `submit_review` checks the booking is completed and that the caller is a party. Item reviews expose only the reviewer's first name.
- **Notifications** are read and marked only for the caller (`auth.uid()`), also through the RPCs.
- **Job log** (`rental_private.job_runs`) is in the private schema; admins see it only through `admin_overview`.
- Covered by `supabase/tests/phase4_regression.test.sql` (139 assertions): anon and client privileges of every new function and table, a stranger reading notifications or booking reviews, direct review writes, report visibility, every deletion refusal, the profile surviving the auth user, retention with an admin token and with the service role.

## Phase 5 (Build 0.8)

- **Handover code secret in Supabase Vault.** `rental_private.handover_secret()` reads `vault.decrypted_secrets`
  (`rental_handover_code_secret`) first and falls back to `rental_private.handover_code_secret` only where Vault does
  not exist (plain PostgreSQL). The migration copies the existing secret into Vault, reads it back, compares it and only
  then empties the plain table, so codes already issued keep working. No secret anywhere raises `CODE_SECRET_MISSING`
  (never an empty key). Not executable by any client role.
- **Signed-out surface.** Exactly two functions are executable by `anon`: `item_is_public` and `get_app_status` (which
  returns only the minimum version and the notice). `rental_private.anon_allowed_functions()` is the allow-list the
  release check compares against.
- **Go-live checklist** (`admin_release_status`, admin only): RLS on every `public` table, a fixed `search_path` on
  every security-definer function in `public` and `rental_private`, private buckets private, the anon surface equal to
  the allow-list, plus settings, terms, admins, jobs, Vault and minimum version. Each check is proven to detect a fault
  (a table without RLS, a public ID bucket, a definer function without `search_path`, a function opened to anon, a
  missing setting) in `phase5_release.test.sql`.
- **Accepted terms.** `get_my_terms_acceptances` returns only the caller's own acceptances; asking about a booking the
  caller is not a party of is `NOT_ALLOWED`.
- **Terms review** (`admin_record_terms_review`) is admin-only, needs a note, accepts only the active published version,
  is audited and cannot change the text (the `guard_terms_document` trigger still forbids it).
- **Release settings** are validated by the `validate_setting` trigger (version `1.2.3` only; notice at most 280
  characters, trimmed) and audited like every setting.
- **Admin web headers** (`apps/admin_web/web/_headers`, Cloudflare Pages): `X-Frame-Options: DENY`,
  `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, a restrictive `Permissions-Policy`, HSTS,
  `noindex`. A content security policy is future work (needs testing with Flutter web).
- **Release builds** are signed with the Sapati upload key (never the debug key: the workflow checks the certificate),
  obfuscated (`--obfuscate`, symbols kept privately) and carry only the publishable key.

### Security test suite (Build 0.8)

`supabase/tests/security_regression.test.sql` (74 assertions) runs the plan's section 14 security list as the real
client roles (`SET LOCAL ROLE anon` / `authenticated` with the test user's JWT claims): anon reads and writes; setting
your own role, status or ID status; writing booking status, settings, ledger, audit log or terms directly; reading
another person's booking, private profile, ID submission, ID photo, handover photo, payment proof, ledger, audit log,
notifications or address; uploading into another user's ID folder; requesting without an ID, while suspended or for
your own item; skipping either terms tick or ticking the wrong version; a proof from another folder; contact before
verification; the admin or the Renter reading the code; guessing the code; handover without the ID photo; every admin
function as a user; the wrong amount; out-of-range rates; the snapshot rule; booking taken dates. Results:
`docs/team/mohan/EVIDENCE.md`.

## Builds 1.3 to 1.6

- **eSewa (test mode):** the merchant secret lives only in Edge Function secrets (the public test secret by default).
  The amount comes from the snapshot on the server. The success callback is only a hint: its HMAC signature and
  transaction must match, then the server asks eSewa's status API; only `COMPLETE` with the exact amount verifies.
  Service functions are granted to `service_role` only; the app cannot read `payment_intents`.
- **Delivery address:** stored only in RPC-only tables/columns; the Renter reads it from `payment_verified` (same gate as
  the phone). Pins are limited to Nepal's bounding box.
- **Chat:** RLS lets only the two parties and admins read `booking_messages` (also over Realtime); no direct writes;
  20 messages a minute; contact details masked before payment; unmasked originals readable only by admins for reports.
- **Avatars:** public bucket, own folder only, 2 MiB, images only; removed on account deletion.
- **Operations:** `service_ops_status` returns no personal data; the bucket backup is encrypted with GPG before it is
  stored as a 7-day GitHub artifact; the service-role key never leaves Supabase (functions use `x-cron-secret`).
- **Sentry:** off without a DSN; `sendDefaultPii = false`, no screenshots, no breadcrumbs.

## Build 1.7
- `rental_agreements` has no client grants (RLS on, no policy); only `get_rental_agreement` (parties and admins, from
  `payment_verified`, the same moment the contact details unlock) and `verify_rental_agreement` read it. Rows are
  frozen by a trigger, so a printed copy can be checked by its fingerprint.
- The agreement contains both phone numbers and the delivery address: it is shown only to the two parties and admins,
  and an admin who opens it is audited (`print_agreement`). Suite `build17_rental_agreement` covers strangers, signed-out
  callers and direct table access.

## 9. Content-Security-Policy (admin web)

Step 1 (Build 1.6): `Content-Security-Policy-Report-Only` in `apps/admin_web/web/_headers` allows only this site,
Supabase (HTTPS and WSS), Google's Flutter CanvasKit and fonts, and Sentry; no inline scripts (`web/loading.js`).
Step 2: after a week of admin use without CSP messages in the browser console, rename the header to
`Content-Security-Policy` and redeploy. If Flutter needs another source, add it to the policy, not `'unsafe-inline'` for
scripts.
