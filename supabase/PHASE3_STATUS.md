# Backend status, Phase 3 (Build 0.6)

Updated 3 December 2026. `IMPLEMENTATION_STATUS.md` (Phases 0 to 1) and `PHASE2_STATUS.md` stay as records; this file adds Phase 3.

## New migrations (additive, no earlier file edited)
1. `20261203010000_phase3_handover_and_cases.sql`
   - `record_handover(booking, code, item_photo_paths, checklist, face_path, id_photo_path)`: Renter only, `payment_verified` only. Evidence is checked first (1 to 5 item photos, non-empty checklist, face and ID photo as two different files of the Renter's own `handover/<renter>/<booking>/` folder), then the code. A wrong or malformed code increments `attempts` and **returns** `{id, status, error: CODE_INVALID or CODE_LOCKED, attempts_left}` (not raised, so the counter survives); the fifth locks it and notifies the admins. Success: code used, pickup record written, `handed_over`.
   - `record_return` also accepts an overdue `disputed` booking without a return (it stays `disputed`); an issue needs a note (`NOTE_REQUIRED`); at most 5 photos.
   - `report_damage` also on `disputed` with a return; one open report at a time; at most 5 photos.
   - `damage_reports.escalated_at`; table `booking_cases` (admin read only).
   - `admin_resolve_case(booking, decision, deduction_amount, note)`: `open_dispute` (returned, or handed_over past grace, which also sets `is_overdue`), `escalate` (disputed, after the due date + `legal_action_period_days`), `no_deduction` and `deduct` (returned or disputed; a booking without a return only after escalation; deduction 1 to the deposit moves from the refund to the Renter earning; writes the two ledger rows, resolves damage reports, completes the booking; what is above the deposit goes to `recoverable_amount`). Every decision needs a note and is audited.
   - `settle_booking`: a booking completed by `admin_resolve_case` is reported as `already_settled`.
   - `rental_private.flag_overdue_bookings()`: handed_over past the end date + grace becomes `disputed` with `is_overdue`. **Not scheduled** (pg_cron is Phase 4).
2. `20261203010100_phase3_ledger_and_reads.sql`
   - `ledger_entries.proof_path`; storage policy `payout_proof_insert_admin` (`payment-proof/<admin>/payouts/`).
   - `admin_mark_ledger_paid(entry, reference, proof_path)`: due rows only, reference required (`REASON_REQUIRED`), notifies the payee (`refund_paid` / `payout_paid`), audited.
   - Reads: `get_handover_check` (Renter: verified full name, attempts left, lock), `get_booking_settlement` (parties: own ledger rows, decision and amount, never admin notes), `list_my_earnings` (Renter: ledger rows plus on-hold earnings), `admin_list_cases(queue)` (handover, settle, disputes, closed; flags and late days), `admin_get_case` (all evidence paths, receipt, damage, case record, code state without hash, ledger, current settings), `admin_list_ledger(status)` (payee name, phone, payout details), `admin_list_users(search)`.

## Decisions taken in this build (review them)
- **Late returns:** `settle_booking` still refuses them (`LATE_RULE_NOT_APPROVED`, contract section 13). The admin decides each one in Disputes with `no_deduction` or `deduct` (an amount they choose, up to the deposit). No late fee is calculated by the app until the policy is approved.
- **Deduction goes to the Renter** (plan 4.5: late fee and damage compensation are added to the Renter earning). Sapati's commission stays the snapshot amount.
- **Non-return:** after escalation the admin can close the case with a deduction (for example the whole deposit to the Renter); `recoverable_amount` is the declared value minus the deduction. Recorded only, never charged.
- A 0 NPR ledger row is written as `paid` with reference `NOTHING_DUE` so nobody has to "pay" it.

## Tests
`supabase/tests/phase3_regression.test.sql`: **129 assertions**. Run here on PostgreSQL 16.15 + pgTAP 1.3 against a local stand-in for the Supabase `auth`, `storage` and `extensions` schemas, with **all 28 migrations applied from scratch**: every suite passes (phase0 101, corrections 79 + the 6 money cases the runner injects, phase1 40, phase2 74, phase3 129; 0 failures). See `docs/evidence/build-0.6-sql-run.md`.
`run_local_regression.py` now includes the Phase 3 suite (expect 101 + 85 + 40 + 74 + 129).

**Not run here:** the real Supabase Docker stack, `check_concurrent_overlap.py`, Storage HTTP uploads, signed URLs, realtime, PostgREST error delivery. Run `python -B supabase/tests/run_local_regression.py fresh` and send the output.

## Still open (Phase 4)
pg_cron schedules (request expiry, overdue, reminders, retention), Vault for the code secret, `request_account_deletion`, general-terms acceptance row, reviews write contract, payout proof upload in the admin UI (the RPC accepts it already).
