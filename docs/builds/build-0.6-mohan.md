# Build 0.6, Mohan (Phase 3: admin disputes, settlement, users; the Phase 3 data seam)

**Merge order: FIRST.** Smaran's and Srijan's Build 0.6 zips depend on files in this one.
Branch: `feature/phase3-admin`. Label the PR `phase-3`. It touches `packages/rental_data` (CODEOWNERS Smaran and Srijan must review).

## What this build delivers
- **Admin web (Mohan's folders):**
  - `disputes`: two queues ("Needs a decision", "Handover and codes") and the case page `/disputes/:id`: money snapshot, handover code state (never the code) with **Reset code**, pickup photos with the Borrower face and original ID and the checklist, Borrower receipt, return photos, damage claims, case record, ledger, and the **Decision** panel (Settle, Open dispute, Close without or with a deduction, Escalate after the legal action period). Every decision needs a note.
  - `settlement`: Ready to settle (one click), Payouts and refunds due (totals, **Record payout** with the transfer reference), Paid, Closed bookings (decision, deduction, claim to recover offline).
  - `users`: search by name or phone, ID and account status, open bookings, Suspend and Reactivate with a reason.
  - `shell`: three new repository providers, Phase 3 error texts with per-screen overrides, `askCaseDecision` dialog, `EvidencePhoto` / `EvidenceStrip`.
- **Phase 3 data seam (`packages/rental_data`), drafted for all three actors so nobody waits:**
  - Interfaces and DTOs: `AdminCaseRepository` (`CaseQueue`, `CaseFlag`, `CaseDecision`, `AdminCase`, `AdminCaseDetail`), `AdminLedgerRepository`, `AdminUserRepository`; `BorrowerHandoverRepository` (Smaran reviews), `RenterHandoverRepository` with `HandoverChecklist`, `HandoverCodeRejected`, `EvidenceKind`, `EarningLine`, `EarningTotals` (Srijan reviews).
  - `ledger_kind.dart`: `ledgerTypeFromDb` (database `lender_earning` = model `renter_earning`), labels, `nprOrNull`.
  - Fakes for all five on the shared `FakeBookingStore`, which now applies the same rules as the Phase 3 SQL and seeds one demo case per queue (`ensureCaseDemo`).
  - `phase3/` barrels (one per owner) exported from `rental_data.dart`; `backend.dart` with the five Phase 3 factories returning **fakes** (Srijan's zip wires Supabase).
- **rental_core:** `HonestyTexts.legalOffline`, `HonestyTexts.claimsRecorded`.
- **Docs:** settlement rules in `docs/business-rules.md`, `docs/BUILD_LOG.md`, root, admin, mobile and rental_data READMEs, feature READMEs.
- **Tests:** `packages/rental_data/test/phase3_fakes_test.dart`, `apps/admin_web/test/cases_ledger_users_test.dart`.

## Not in this build (on purpose)
Overview counts, payout proof upload (the RPC accepts it), soft delete of accounts (Phase 4).

## Checked here, and what was not
All changed Dart files parse (tree-sitter), but **nothing was compiled, analyzed, formatted or run** (no Flutter SDK). Run `dart format .`, `dart fix --apply` (adds any missing trailing commas), `flutter analyze` and the tests before you push. The two new test files are the likeliest to need small fixes: send me the output.

## Done when (Mohan's gate)
Analyzer and tests pass, CI is green; in Chrome (fake mode) you can open the damage case, see the ID and face photos, open a dispute and close it with a deduction; settle the smooth return; record a payout with a reference; suspend and reactivate a user. With Srijan's zip and the keys, the same screens work live.

## Fix after the first test run (3 December)
- `askReason` (shell) now owns its TextEditingController and disposes it after the dialog's closing animation. Before, it was disposed as soon as `showDialog` returned, while the fading TextField still used it ("A TextEditingController was used after being disposed"). The same fix is in the ID-queue reject dialog (now uses `askReason`) and the terms publish dialog.
- `cases_ledger_users_test.dart`: the settle and payout checks are two tests; the test surface is 2400 px wide so the whole users table (and its Suspend button) is on screen.
