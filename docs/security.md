# Security notes

**Owner: Srijan.** State after Build 0.6. Details of each rule are in the migrations and `docs/api-contract.md` sections 5 and 10.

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

## Not implemented yet (do not assume)

- The code secret is stored in `rental_private`, not in Supabase Vault. Move it to Vault before real users.
- Account deletion and retention jobs: Phase 4. The request expiry and overdue jobs exist as functions (`rental_private.expire_requests`, `rental_private.flag_overdue_bookings`) but are **not scheduled** yet (pg_cron, Phase 4). Until then an admin opens an overdue case by hand (Disputes).

## Security test evidence

Run `python -B supabase/tests/run_local_regression.py fresh` (needs the local Supabase Docker stack) and keep the log from `supabase/tests/results/` in `docs/evidence/`. Manual checks to add to the log before Phase 2 ends: open another user's payment proof URL, read the handover code as the Renter and as an admin, read a Renter's exact address before verification, call `admin_verify_payment` as a Borrower, send a request twice with the same retry key. **Build 0.6 (covered by `phase3_regression.test.sql`):** guess the handover code five times, hand over without the ID photo, record a return as the Borrower, read `booking_cases` as a party, settle or resolve as a non-admin, mark a payout twice.
