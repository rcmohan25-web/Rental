# Build 0.6, Srijan (Phase 3: handover, return, cases and ledger backend; Renter screens)

**Merge order: LAST, after Mohan's zip** (it replaces Mohan's interim `backend.dart` and implements the interfaces of his data seam). Independent of Smaran's zip. The SQL can go as its own PR first (`feature/phase3-sql`); it needs no Dart.
Branch: `feature/phase3-backend`. Label the PR `phase-3`; add `contract-change` for `docs/proposals/contract-v1.3-phase3.md`.

## What this build delivers
**Database (additive):**
- `20261203010000_phase3_handover_and_cases.sql`: `record_handover` (evidence first, then the code; a wrong code is counted and **returned**, five lock it and notify the admins), `record_return` and `report_damage` updates, `booking_cases`, `damage_reports.escalated_at`, `admin_resolve_case` (open_dispute, escalate, no_deduction, deduct), `settle_booking` (resolved case counts as settled), `rental_private.flag_overdue_bookings()` (not scheduled yet).
- `20261203010100_phase3_ledger_and_reads.sql`: `admin_mark_ledger_paid`, payout-proof storage policy, `get_handover_check`, `get_booking_settlement`, `list_my_earnings`, `admin_list_cases`, `admin_get_case`, `admin_list_ledger`, `admin_list_users`.
- `supabase/tests/phase3_regression.test.sql` (129 assertions) and `run_local_regression.py` with the Phase 3 suite added (replace the file; it already contains the Build 0.5 patch).

**Dart data layer:** Supabase repositories for admin cases (signed evidence URLs), admin ledger, admin users, Borrower handover, Renter handover (uploads to `handover/<renter>/<booking>/`, `HandoverCodeRejected` from the returned error); barrel; **final `backend.dart`** (every Phase 3 factory live when keys are set).

**Mobile (your folders):**
- `renter_handover_return`: Handovers and returns list; **Hand over** (verified full name, ID warning, item photos, Borrower face and original ID by camera, checklist, code with tries left, locked state); **Record return** (photos, no issues or an issue with a note, then an offer to report damage); **Report damage** (description, amount, photos); `EvidencePicker` uploads each photo once.
- `renter_earnings`: totals on hold, due, paid; one line per booking with the payout reference.
- `renter_inbox`: next-step texts and buttons for verified, handed over and returned bookings. `renter_listings`: Handovers and Earnings icons in the app bar.

**Docs:** `supabase/PHASE3_STATUS.md`, `docs/data-model.md`, `docs/security.md`, `docs/state-machine.md`, `docs/proposals/contract-v1.3-phase3.md`, `docs/evidence/build-0.6-sql-run.md`, feature READMEs.
**Tests:** `phase3_regression.test.sql`, `apps/mobile/test/renter_handover_test.dart`.

## Changes to existing behaviour (read before merging)
1. `record_return` now needs a note when `p_no_issues` is false (`NOTE_REQUIRED`), allows at most 5 photos and works on an overdue `disputed` booking without a return (status stays `disputed`). The older suites still pass.
2. `report_damage` also on `disputed` with a return; a second open report is refused.
3. `settle_booking` reports a booking closed by `admin_resolve_case` as already settled.

## Checked here, and what was not
- **Run:** all 28 migrations from scratch on PostgreSQL 16.15 + pgTAP 1.3, with a local stand-in for the Supabase `auth`, `storage` and `extensions` schemas: phase0 101, corrections 79 (+6 money cases from the runner), phase1 40, phase2 74, **phase3 129**, 0 failures; outputs checked with the runner's `check_tap()`.
- **Not run:** the Supabase Docker stack (`run_local_regression.py fresh`), `check_concurrent_overlap.py`, Storage HTTP uploads, signed URLs, PostgREST error delivery, and all Dart (no Flutter SDK). Run the runner (expect 101 + 85 + 40 + 74 + 129) and `flutter analyze` / `flutter test`, then paste the runner output into `docs/evidence/build-0.6-sql-run.md`.

## Done when (Srijan's gate)
Runner green; with `env/dev.json` a Renter hands over with the Borrower's code (a wrong code shows the tries left), records a return with an issue and a damage claim; the admin decides it; the Renter sees the earning due, then paid.

## Fix after the first test run (3 December)
- The Decline dialog of the inbox owns its TextEditingController and disposes it after the closing animation (disposing it when `showDialog` returned crashed the fading TextField; same bug as Mohan's reason dialog).
