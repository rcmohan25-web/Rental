# Security notes

Who may see and do what, and how it is tested. Details of each rule are in the migrations and `docs/api-contract.md` sections 5 and 10.

## Who can read and write what

| Data | Anonymous | Signed-in user | Admin |
| --- | --- | --- | --- |
| Public item cards (`public_items`) | read | read | read |
| `items`, `item_pickup_details` | active, not deleted, owner eligible (cards only) | own rows; writes only own items | read all |
| `profiles` | none | own row; may change `display_name` only | read all |
| `profile_private` | none | own row (phone, area, payout) | read all |
| `bookings` and booking records | none | only as Renter or Owner of the booking, read only | read all |
| Renter phone and exact address | none | only through `get_booking_contact`, and only when the booking is payment_verified or later; the Owner never gets an address | same function |
| `booking_payments` | none | submitter reads own | read all |
| `booking_handover_codes` | none | **no access**; the Renter of a payment_verified booking reads the code through `get_handover_code` | **no access**; can only reset (`admin_reset_handover_code`) |
| `app_settings` | none | `get_public_settings()` (whitelist) | read all, write through `admin_update_setting` |
| `kyc`, `handover` buckets | none | upload into own folder; **cannot read back**; handover uploads only for own bookings from payment_verified to disputed | read |
| `booking_cases` | none | **no access**; the decision and amount only through `get_booking_settlement` | read |
| `ledger_entries` | none | own rows; payee sees `reference` and `paid_at` | read all; marks paid through `admin_mark_ledger_paid` |
| Renter full verified name | none | the Owner of a payment_verified booking, through `get_handover_check` (never the ID photo) | read |
| `payment-proof` bucket | none | uploader reads own; upload only while the booking is awaiting_payment or payment_submitted | read |
| `item-photos` bucket | read | write into own folder; referenced photos cannot be changed or deleted | |

Role, account status, KYC status and every money column are never client-writable: column grants plus RPC-only changes.

## Rules to keep when adding code

- Every new table: RLS on, explicit grants, no default access (the default privileges are revoked).
- In a policy write `(SELECT auth.uid())` and `(SELECT public.is_admin())`, never the bare call: the bare one runs again for every row.
  One read policy per table and role; two are both checked for every row.
- Every new function: `SECURITY DEFINER`, `SET search_path = ''`, `REVOKE ... FROM PUBLIC, anon`, explicit `GRANT ... TO authenticated`, caller and status checks first. Internal helpers live in `rental_private` and are not granted to clients.
- A view or read RPC that crosses an RLS boundary must expose no private column. `list_renter_inbox` returns only the Renter's first name; `admin_list_bookings` is admin-only.
- Lock order for booking changes: item row, then booking row, then profiles. `renter_decide_booking` follows it (the auto-decline of overlapping requests would deadlock otherwise).
- Error transport: RPC errors are `RAISE EXCEPTION '<CODE>'`; the app maps the PostgREST message to the code.
- A failed attempt must not be rolled back with its counter: `record_handover` **returns** `{error: CODE_INVALID or CODE_LOCKED, attempts_left}` for a wrong code instead of raising, so the attempt counter and the 5-try lock persist. Evidence is checked **before** the code, so a missing photo never costs an attempt. The fifth wrong code locks and notifies the admins; only `admin_reset_handover_code` unlocks.
- Case decisions (`admin_resolve_case`) need a note, are audited with before and after values, and can never deduct more than the deposit. Anything above the deposit is written as `recoverable_amount` for an offline process; the app charges nothing.

## Not implemented (do not assume)

- An outside security review.
- On a database without pg_cron the jobs run only through "Run checks now" (`admin_run_jobs`); without Vault the code
  secret stays in `rental_private` (both reported by Release checks).

## Running the security tests

`python3 -B tools/sql_standalone/run_standalone.py` runs every suite on plain PostgreSQL, and CI repeats them on the full
Supabase stack with real pgTAP. Try these by hand before a release as well: open another user's payment proof URL, read the
handover code as the Owner and as an admin, read an address before payment is verified, call `admin_verify_payment` as a
Renter.

## Accounts, jobs and engagement

- **Service-role-only functions.** `service_identity_photos_due` and `service_mark_identity_purged` are granted to `service_role` only **and** check the JWT role inside (`rental_private.require_service_role`). An admin token is refused (`NOT_ALLOWED`). The service-role key lives only in Edge Function secrets.
- **Edge Functions.** `delete-user` calls `request_account_deletion` with the **caller's own token** (so the database decides, with RLS and the caller's id), and only then uses the service role to remove that caller's KYC files and auth user. `purge-identity-photos` needs the `x-cron-secret` header (Edge Function secret `CRON_SECRET`, compared in constant time) and deletes only what `service_identity_photos_due` returns.
- **Account deletion is a soft delete.** The `profiles -> auth.users` cascade is dropped so deleting the auth user can never delete booking, ledger or audit history. The profile is anonymised; ID submissions, phone, area, payout details, pickup addresses, favourites and notifications are removed; listings are soft-deleted. Refused while a booking is in progress, a case is open or Sapati still owes the user money (`PAYOUT_PENDING`).
- **Retention.** Handover ID and face photos of undisputed bookings are deleted `id_photo_retention_days` after settlement (Storage API, because Supabase blocks direct deletes from `storage.objects`). Bookings that had a case, a damage report, a receipt concern or an overdue flag keep their evidence.
- **Reports** are visible only to the reporter (own rows) and admins; the reported person never learns who reported them. A trigger refuses a second open report on the same target from the same person.
- **Prohibited items** are enforced by a trigger on `items`, so a changed app cannot skip the check. The app's own check only explains the word.
- **The marketplace mode** is read and checked by the server for every new request, so a changed app cannot choose it.
  Being an admin is not enough to switch it: that needs a row in `admin_permissions`, which no API function can write.
- **Complaints** have no client grants at all. The sender reads only their own, without the name of the admin who answered; a booking can be named only by its parties. A suspended account can still complain. After an account is deleted its complaints stay, under the anonymised profile, as a record of how they were handled.
- **Reviews** cannot be written directly (no INSERT grant); `submit_review` checks the booking is completed and that the caller is a party. Item reviews expose only the reviewer's first name.
- **Notifications** are read and marked only for the caller (`auth.uid()`), also through the RPCs.
- **Job log** (`rental_private.job_runs`) is in the private schema; admins see it only through `admin_overview`.
- Covered by `supabase/tests/jobs_and_engagement.test.sql` (153 assertions): anon and client privileges of every new function and table, a stranger reading notifications or booking reviews, direct review writes, report visibility, every deletion refusal, the profile surviving the auth user, retention with an admin token and with the service role.

## Passwords and e-mail addresses

- One-time codes in e-mails, six digits, one hour, one use. No links, so nothing to phish a click with.
- A password reset or change signs every other device out. A change needs the current password, so an unlocked phone is
  not enough to take an account over.
- An e-mail change needs the password and a code from both addresses.
- "Forgot password" gives the same answer for every address. So does sign-up while confirmation is on: Supabase does not
  tell the app that an address is taken.
- The owner of an account gets an e-mail after its password or address changed.
- Covered against a real Auth server by `packages/rental_data/live_test/auth_live_test.dart`.

## Two-step sign-in for admins

An admin sees every ID photo and records payouts, so a stolen password alone must not be enough.

- The second step is a six-digit code from an authenticator app (Supabase Auth, TOTP). The panel offers the set-up after
  sign-in. The QR code is drawn in the browser; the key goes to no other service.
- **The database enforces it**, not the panel. `is_admin()` is behind every admin function, admin read and private photo,
  and is false for a session that owes the second step.
- Setting an app up protects that admin at once. **Settings > Two-step sign-in required for admins** closes the gap for the
  admins who have not done it. Only an admin who passed the second step can turn it on.
- The gap that is left: while an admin has not set an app up, whoever knows the password can set up their own. So let each
  new admin do it on the day the account becomes an admin. **Release checks** counts the admins who have not.
- Supabase limits how often codes can be tried. Removing an app needs the second step too.
- Covered by `supabase/tests/admin_two_step.test.sql` and, against a real Auth server, by
  `packages/rental_data/live_test/two_step_live_test.dart`.

**A lost phone.** Check who is asking, by calling them on a number you already know. Then, in the SQL editor of the project:
```sql
delete from auth.mfa_factors where user_id = (select id from auth.users where email = '<the admin''s e-mail>');
delete from auth.sessions where user_id = (select id from auth.users where email = '<the admin''s e-mail>');
```
The admin changes the password, signs in and sets the app up again. When the lost phone was yours and you are the only admin,
the same works: the SQL editor uses your Supabase login, not the panel. Protect that login with two steps as well.

## Release, terms and secrets

- **Handover code secret in Supabase Vault.** `rental_private.handover_secret()` reads `vault.decrypted_secrets`
  (`rental_handover_code_secret`) first and falls back to `rental_private.handover_code_secret` only where Vault does
  not exist (plain PostgreSQL). The migration copies the existing secret into Vault, reads it back, compares it and only
  then empties the plain table, so codes already issued keep working. No secret anywhere raises `CODE_SECRET_MISSING`
  (never an empty key). Not executable by any client role.
- **Signed-out surface.** Exactly three functions are executable by `anon`: `item_is_public`, `get_app_status` (only
  the minimum version and the notice) and `get_legal_info` (only the company details and the published privacy policy). `rental_private.anon_allowed_functions()` is the allow-list the
  release check compares against.
- **Go-live checklist** (`admin_release_status`, admin only): RLS on every `public` table, a fixed `search_path` on
  every security-definer function in `public` and `rental_private`, private buckets private, the anon surface equal to
  the allow-list, plus settings, terms, admins, jobs, Vault and minimum version. Each check is proven to detect a fault
  (a table without RLS, a public ID bucket, a definer function without `search_path`, a function opened to anon, a
  missing setting) in `release_readiness.test.sql`.
- **Accepted terms.** `get_my_terms_acceptances` returns only the caller's own acceptances; asking about a booking the
  caller is not a party of is `NOT_ALLOWED`.
- **Terms review** (`admin_record_terms_review`) is admin-only, needs a note, accepts only the active published version,
  is audited and cannot change the text (the `guard_terms_document` trigger still forbids it).
- **Release settings** are validated by the `validate_setting` trigger (version `1.2.3` only; notice at most 280
  characters, trimmed) and audited like every setting.
- **Admin web headers** (`apps/admin_web/web/_headers`, Cloudflare Pages): `X-Frame-Options: DENY`,
  `X-Content-Type-Options: nosniff`, `Referrer-Policy: no-referrer`, a restrictive `Permissions-Policy`, HSTS,
  `noindex`. The content security policy is described in the last section.
- **Release builds** are signed with the Sapati upload key (never the debug key: the workflow checks the certificate),
  obfuscated (`--obfuscate`, symbols kept privately) and carry only the publishable key.

### Security test suite

`supabase/tests/security.test.sql` (74 assertions) runs a list of attacks as the real
client roles (`SET LOCAL ROLE anon` / `authenticated` with the test user's JWT claims): anon reads and writes; setting
your own role, status or ID status; writing booking status, settings, ledger, audit log or terms directly; reading
another person's booking, private profile, ID submission, ID photo, handover photo, payment proof, ledger, audit log,
notifications or address; uploading into another user's ID folder; requesting without an ID, while suspended or for
your own item; skipping either terms tick or ticking the wrong version; a proof from another folder; contact before
verification; the admin or the Owner reading the code; guessing the code; handover without the ID photo; every admin
function as a user; the wrong amount; out-of-range rates; the snapshot rule; booking taken dates.

## Payments, delivery, chat and operations

- **eSewa (test mode):** the merchant secret lives only in Edge Function secrets (the public test secret by default).
  The amount comes from the snapshot on the server. The success callback is only a hint: its HMAC signature and
  transaction must match, then the server asks eSewa's status API; only `COMPLETE` with the exact amount verifies.
  Service functions are granted to `service_role` only; the app cannot read `payment_intents`.
- **Delivery address:** stored only in RPC-only tables/columns; the Owner reads it from `payment_verified` (same gate as
  the phone). Pins are limited to Nepal's bounding box.
- **Chat:** RLS lets only the two parties and admins read `booking_messages` (also over Realtime); no direct writes;
  20 messages a minute; contact details masked before payment; unmasked originals readable only by admins for reports.
- **Peer-to-Peer conversations:** the same table and RLS idea; only the two people and admins read, and only functions
  write. ID, phone rule, terms, blocks and limits are checked in the database, one call per person at a time, so parallel
  calls cannot pass a limit. `USER_BLOCKED` is the same for both sides. An admin can read every conversation, as with
  booking chats, and can never write.
- **Avatars:** public bucket, own folder only, 2 MiB, images only; removed on account deletion.
- **Operations:** `service_ops_status` returns no personal data; both backups are encrypted with GPG before they
  are stored as GitHub artifacts; the service-role key never leaves Supabase (functions use `x-cron-secret`).
- **Sentry:** off without a DSN; `sendDefaultPii = false`, no screenshots, no breadcrumbs.

## Rental agreement
- `rental_agreements` has no client grants (RLS on, no policy); only `get_rental_agreement` (parties and admins, from
  `payment_verified`, the same moment the contact details unlock) and `verify_rental_agreement` read it. Rows are
  frozen by a trigger, so a printed copy can be checked by its fingerprint.
- The agreement contains both phone numbers and the delivery address: it is shown only to the two parties and admins,
  and an admin who opens it is audited (`print_agreement`). Suite `rental_agreement` covers strangers, signed-out
  callers and direct table access.

## Content-Security-Policy (admin web)

`apps/admin_web/web/_headers` sends an **enforced** policy: the browser loads and contacts only this site, Supabase (HTTPS and
WSS), Google's Flutter CanvasKit and fonts, and Sentry. There is no `'unsafe-inline'` for scripts. One inline script is
allowed by its hash: the `printing` package adds it to print an agreement.

Check the policy after an upgrade of Flutter, `printing` or `sentry_flutter`, and after adding a service: deploy, open the panel
with the browser console open, sign in, open a private photo and print an agreement. A blocked address is named in the
console. Add that address to the policy. If the hash of the printing script changed, the console shows the new one; until it
is added, printing opens the PDF in a new tab instead. If the panel does not start at all, rename the header to
`Content-Security-Policy-Report-Only` and deploy again: it then reports and blocks nothing.
