# Backend status, Phase 2 (Build 0.5)

Updated 30 November 2026. `IMPLEMENTATION_STATUS.md` stays as the Phase 0 to 1 record; this file adds Phase 2.

## New migrations (all additive)
1. `20261127010000_phase2_payment_and_handover_code.sql`: `booking_payments.channel`; `submit_payment_proof` with `p_channel` (the 6-argument version is dropped); handover code table, secret, derivation and hash helpers; `get_handover_code`, `admin_reset_handover_code`, `admin_verify_payment`.
2. `20261127010100_phase2_booking_flow.sql`: `idempotency_keys`; `create_booking_request` wrapper (retry key, open-ended block for disputed or overdue items) over the moved Phase 1 function; `renter_decide_booking` (item lock first, overlapping pending requests auto-declined); `admin_approve_order` (decline path cancels with a reason); `cancel_booking`; `get_blocked_dates`; realtime for `bookings`.
3. `20261127010200_phase2_reads.sql`: `get_booking_contact`, `get_active_terms`, `list_renter_inbox`, `admin_list_bookings`.

## Behaviour changes to older code (patched in tests by `supabase/tests/apply_build_0_5_patches.py`)
- `submit_payment_proof` takes the channel: `(booking, terms_accepted, terms_id, proof_path, reference, channel, app_version)`.
- `admin_approve_order(..., FALSE, reason)` is now implemented (cancels the order) instead of failing with ORDER_REJECTION_NOT_APPROVED.
- A concurrent loser of two accepts now sees INVALID_STATE (its request was auto-declined) rather than DATES_TAKEN.

## Tests
- `supabase/tests/phase2_regression.test.sql`: 74 assertions. **Run on PostgreSQL 16 with pgTAP against a reduced stub of the earlier schema: 74 of 74 pass.** The real chain (all 19 + 2 earlier migrations), the older suites after the patch script and `check_concurrent_overlap.py` were **not** run here. Expected on `run_local_regression.py fresh` after the patch: 101 + 85 + 40 + 74, 0 failures. Send the output.

## Still open
`record_handover` and code verification (Phase 3, see the note in `docs/security.md`); Vault for the code secret; request expiry and overdue jobs (Phase 4); idempotency key for `submit_payment_proof` (a second submit returns INVALID_STATE); general-terms acceptance (contract delta 4); admin screen for `admin_reset_handover_code`.
