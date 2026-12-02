# Build 0.5, Smaran (Phase 2: live bookings, payment screen, booking detail)

**Merge order: SECOND, after Mohan's zip** (it uses `FakeBookingStore`, `BookingStatusDisplay`, `AppEnv.appVersion` and the `phase2/` barrel from Mohan's build). Independent of Srijan's zip: without it and without keys everything runs on fakes; with it and the keys the same screens use Supabase.
Branch: `feature/phase2-borrower`. Label the PR `phase-2`. It replaces `FakeBookingRepository` (your file) and adds a repository interface, so CODEOWNERS Srijan must review.

## What this build delivers
- **Live bookings:** `catalog_providers.dart` takes bookings from `RentalBackend.bookings()`; `bookingRequestsEnabledProvider` is `true`. Requests now go to `create_booking_request` with the retry key you already generate.
- **My bookings** (stream, live): every booking with status chip, price and "Pay now" hint.
- **Booking detail:** next-step banner, cost card with the manual-payment label, contact card (first name and area always, phone and exact address only when the server unlocks them), handover code card (hidden until tapped, fetched only then), progress list, cancel button (before payment).
- **Payment screen:** "Manual payment (prototype)", exact amount, channel chips (eSewa, Khalti, bank), static QR from `assets/payment_qr/` (with a clear fallback when the image is missing), reference, screenshot (gallery or camera, compressed), borrower terms with a Read link and the tick, submit only when everything is filled in. Shows rejection reasons on the booking.
- **Data layer:** `BorrowerPaymentRepository` (terms, latest payment, submit proof, handover code, contact) plus `PaymentRecord` and `BookingContact`, `FakeBorrowerPaymentRepository`, and `FakeBookingRepository` rebuilt on the shared `FakeBookingStore` (same behaviour, same constructor, new optional `store`).
- **Error texts:** all Phase 2 error codes in `friendlyBookingError`.
- **Docs:** `docs/test-plan.md` (inventory, log, Phase 2 checklist), READMEs of `borrower_bookings` and `item_details`.
- **Tests:** `borrower_payment_flow_test.dart` (rental_data), `next_step_test.dart`, `payment_screen_test.dart`.

## Not in this build (on purpose)
Receipt confirmation, return and refund status (Phase 3), notifications and reviews (Phase 4), idempotency for the payment proof (a second tap returns INVALID_STATE, which the screen explains).

## Checked here, and what was not
Nothing in this zip was compiled or run (no Flutter SDK). Run `dart format .`, `flutter analyze`, `flutter test` in `packages/rental_data` and `apps/mobile`. `payment_screen_test.dart` is the likeliest to need a small fix (it drives a bottom sheet and a decoded image): send me the output.

## Done when (Smaran's gate)
Tests pass, a request sent in fake mode can be followed in My bookings, and with Srijan's zip merged and the keys set a Borrower can pay for an approved order from the phone and see the handover code once an admin verifies it.
