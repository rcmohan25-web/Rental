# Proposal: API contract v1.2 (Build 0.5 additions and changes)

Open a PR labelled `contract-change` that edits `docs/api-contract.md` as below. It needs all three approvals. Two items change an existing signature, so the version is v1.2 and not a patch.

## Changed signatures
1. `submit_payment_proof(p_booking_id, p_terms_accepted, p_terms_id, p_proof_path, p_reference, p_channel, p_app_version)`: `p_channel` in (`esewa`, `khalti`, `bank`), required. Errors add `INVALID_VALUE` for an unknown channel. Replaces the 6-argument form.
2. `create_booking_request(p_item_id, p_start_date, p_end_date, p_idempotency_key uuid default null)`: the same key from the same user returns the original booking. Errors add `NOT_AUTHENTICATED`. Dates blocked open-ended (disputed, or handed_over and overdue) give `DATES_TAKEN`.
3. `admin_approve_order(p_booking_id, p_approve, p_reason)`: `p_approve = false` now cancels the order (`REASON_REQUIRED` without a reason). `ORDER_REJECTION_NOT_APPROVED` is removed.
4. `renter_decide_booking` (accept): pending requests for overlapping dates are declined in the same transaction with `decline_reason = 'dates_taken'`. A concurrent loser sees `INVALID_STATE`.

## New RPCs (all IMPLEMENTED)
| RPC | Caller | Arguments | Returns / errors |
| --- | --- | --- | --- |
| `admin_verify_payment` | Admin | `p_booking_id, p_approve, p_amount_received int, p_reason` | `{id, status, payment_status}`. Approve needs the exact fee + deposit (`AMOUNT_MISMATCH`), both IDs verified (`KYC_NOT_VERIFIED`) and both terms ticks; creates the handover code. Reject needs a reason and returns the booking to `awaiting_payment`. |
| `get_handover_code` | Borrower | `p_booking_id` | `{code}` only in `payment_verified`. Errors: `NOT_ALLOWED`, `INVALID_STATE`, `CODE_USED`, `CODE_LOCKED`. |
| `admin_reset_handover_code` | Admin | `p_booking_id, p_reason` | `{booking_id, reset_count}`; clears attempts and the lock, issues a new code. |
| `cancel_booking` | Borrower | `p_booking_id, p_reason` | `{id, status}`; from `requested`, `renter_accepted`, `awaiting_payment`. |
| `get_blocked_dates` | signed in | `p_item_id` | `{ranges: [{start_date, end_date}], blocked_from: date or null}`. |
| `get_booking_contact` | Booking party, admin | `p_booking_id` | `{first_name, area, unlocked, phone, exact_address}`. Phone and address null until `payment_verified` or later; the Renter never gets an address. |
| `get_active_terms` | signed in | `p_audience` | `{id, audience, version, content, published_at}`. |
| `list_renter_inbox` | Renter | none | array of `{booking, item_title, borrower_first_name}`. |
| `admin_list_bookings` | Admin | `p_statuses text[]` | array of `{booking, item_title, lender_name, borrower_name, lender_kyc, borrower_kyc, payment}`. |

## Tables and policies
- `booking_payments.channel`, `booking_handover_codes` (no client access), `idempotency_keys` (no client access). `bookings` is in the realtime publication.

## Not part of this proposal
`record_handover` (Phase 3); general-terms acceptance (delta 4 of the earlier draft); idempotency for `submit_payment_proof`.

Change log row: `v1.2 | 2026-11-30 | Phase 2: payment channel, idempotent request, order decline, handover code, contact gate, read RPCs | pending approvals`.
