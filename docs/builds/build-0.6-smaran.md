# Build 0.6, Smaran (Phase 3: Borrower receipt confirmation and refund status)

**Merge order: SECOND, after Mohan's zip** (it uses `BorrowerHandoverRepository`, `ReceiptRecord`, `SettlementView`, the fake store and `RentalBackend.borrowerHandover()` from Mohan's build). Independent of Srijan's zip.
Branch: `feature/phase3-borrower`. Label the PR `phase-3`.

## What this build delivers
- **Booking detail:** after the handover a **receipt card**: "Item is fine" or "Report a problem" (a note is required, it goes to the admins). After the return a **deposit card**: held by Sapati, refund due, refunded (with the transfer reference and date), "no refund due", and any deduction Sapati decided. Admin notes are never shown.
- **Next step banner:** Confirm receipt (until confirmed), Item with you (with the return date), Return recorded, Refund on the way, Deposit refunded, Item overdue, In dispute.
- `booking_providers.dart`: `borrowerHandoverRepositoryProvider`, `receiptProvider`, `settlementProvider`.
- `next_step.dart`: `NextAction.confirmReceipt`; `nextStepFor` takes the receipt and the settlement (optional, backwards compatible).
- `widgets/handover_cards.dart`: `ReceiptCard`, `RefundCard` (new file, `booking_cards.dart` is unchanged).
- Error text for `NOTE_REQUIRED`.
- **Docs:** `docs/test-plan.md` (Phase 3 inventory, log, manual checklist), borrower_bookings README.
- **Tests:** `apps/mobile/test/borrower_handover_test.dart`.

## Interface review (you are CODEOWNER)
`BorrowerHandoverRepository` and its fake were drafted in Mohan's zip with the data seam. Check them; change requests go to Mohan's PR.

## Checked here, and what was not
All files parse; nothing was compiled or run (no Flutter SDK). Run `dart format .`, `dart fix --apply`, `flutter analyze`, `flutter test` in `apps/mobile` and send the output.

## Done when (Smaran's gate)
Tests pass; with the keys and Srijan's zip merged, a Borrower confirms receipt after a real handover, sees "Refund on the way" after the admin settles and "Deposit refunded" with the reference after the admin records it.

## Fix after the first test run (3 December)
- The "Report a problem" dialog in `handover_cards.dart` owns its TextEditingController and disposes it after the closing animation (disposing it when `showDialog` returned crashed the fading TextField).
