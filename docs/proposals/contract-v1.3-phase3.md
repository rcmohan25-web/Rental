# Proposal: API contract v1.3 (Build 0.6, Phase 3)

Open a PR labelled `contract-change` that edits `docs/api-contract.md` as below (all three approvals). Additive except item 1 of "Changed behaviour", which changes how a wrong handover code is reported.

## Changed behaviour
1. **`record_handover` wrong code:** returned, not raised. Result `{id, status, error, attempts_left}` with `error` = `CODE_INVALID` or `CODE_LOCKED` (fifth wrong code). Reason: a raised error rolls back the attempt counter and the lock (docs/security.md). `CODE_USED`, `CODE_LOCKED` (already locked), `EVIDENCE_MISSING`, `INVALID_STATE`, `NOT_ALLOWED` are still raised. Evidence is checked before the code. The Dart repository turns the returned error into `HandoverCodeRejected` (an `AppException` with the same code).
2. `record_return`: an issue (`p_no_issues = false`) needs `p_note` (`NOTE_REQUIRED`); at most 5 photos; also allowed on an overdue `disputed` booking without a return (status stays `disputed`).
3. `report_damage`: also on `disputed` with a return; one open report per booking (`INVALID_STATE`).
4. `settle_booking`: a booking closed by `admin_resolve_case` returns `already_settled: true`.

## Implemented (status PLANNED to IMPLEMENTED)
| RPC | Notes |
| --- | --- |
| `record_handover` | as above |
| `admin_resolve_case(p_booking_id, p_decision, p_deduction_amount, p_note)` | `open_dispute` from returned, or handed_over past end date + grace (sets `is_overdue`); `escalate` from disputed after due date + `legal_action_period_days` (`SETTING_UNAVAILABLE` when unset); `no_deduction` / `deduct` (1 to the deposit) from returned or disputed, writes the two ledger rows and completes. Returns `{id, decision, status, deduction_amount?, recoverable_amount?, ledger?, escalated?}`. Errors add `SETTING_UNAVAILABLE`, `PAYMENT_NOT_VERIFIED`, `HANDOVER_MISSING`, `LEDGER_MISMATCH`. |
| `admin_mark_ledger_paid(p_ledger_entry_id, p_reference, p_proof_path)` | Due rows only (`INVALID_STATE`); reference required (`REASON_REQUIRED`); proof must be the admin's own `payment-proof/<admin>/payouts/` file (`PROOF_MISSING`). Returns `{id, status, paid_at}`. |

## New supplemental RPCs
| RPC | Caller | Returns |
| --- | --- | --- |
| `get_handover_check(p_booking_id)` | Renter, payment_verified or handed_over | `{booking_id, item_title, borrower_name (full verified name), borrower_verified, attempts_left, locked, used}`. Never the code or the ID photo. |
| `get_booking_settlement(p_booking_id)` | booking parties, admin | `{booking_id, status, deposit_amount, lender_earning, returned_at, is_overdue, decision, deduction_amount, in_dispute, escalated, entries: [own ledger rows]}`. No admin notes. |
| `list_my_earnings()` | signed in | array of `{booking_id, item_title, start_date, end_date, booking_status, ledger_id, amount, status, reference, paid_at}`; bookings not settled yet appear with `status: on_hold`. |
| `admin_list_cases(p_queue)` | admin | `handover`, `settle`, `disputes`, `closed`; elements as `admin_list_bookings` plus `flags` (receipt_concern, return_issue, damage_report, late_return, overdue, escalated, code_locked), `late_days`, `decision`, `deduction_amount`, `recoverable_amount`. |
| `admin_get_case(p_booking_id)` | admin | a case element plus `pickup`, `return`, `receipt`, `damage[]`, `case`, `code {attempts, locked, used, reset_count}`, `ledger[]`, `legal_action_period_days`, `return_grace_hours`. Storage paths only; the app signs them. |
| `admin_list_ledger(p_status)` | admin | ledger rows with `item_title`, `user_name`, `phone`, `payout_details`. |
| `admin_list_users(p_search)` | admin | `{id, display_name, role, status, kyc_status, created_at, phone, area, open_bookings}`. |

## Tables
`booking_cases` (admin read only), `damage_reports.escalated_at`, `ledger_entries.proof_path`.

## Wire note
`ledger_entries.kind` stays `lender_earning` / `deposit_refund`. The frozen Dart enum value is `renter_earning`; repositories read the kind with `ledgerTypeFromDb` (no model change).

## Section 13 (deferred) stays
The late-fee formula is still not approved: late returns are decided by an admin per booking.

Change log row: `v1.3 | 2026-12-03 | Phase 3: handover code result, case resolution, payout marking, case and earnings reads | pending approvals`.
