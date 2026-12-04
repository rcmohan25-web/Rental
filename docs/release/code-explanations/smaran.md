# Smaran: Borrower experience, money library, notifications, analytics, QA

## Your files

| Area | Files |
| --- | --- |
| Money | `packages/rental_core/lib/money/money.dart`, `shared/fixtures/money_cases.json`, `packages/rental_core/test/money_test.dart` |
| Terms tick | `packages/rental_core/lib/widgets/terms_checkbox.dart` and its test |
| Borrower app | `apps/mobile/lib/features/explore/`, `item_details/`, `borrower_bookings/` (requests, My bookings, next step, payment with the borrower terms tick, handover code card, receipt, refund) |
| Notifications and reviews | `apps/mobile/lib/features/notifications/`, `reviews/` (screens built with Mohan in Build 0.7; texts in `notification_text.dart`) |
| Admin | `apps/admin_web/lib/features/analytics/`, `audit_log/` |
| QA | `docs/test-plan.md`, `docs/release/test-log.md`, `apps/mobile/test/` for your features, `packages/rental_data/test/release_lifecycle_test.dart` (the whole lifecycle on fakes) |

## Two-minute walk-through

1. **One money formula.** `Money.breakdown` turns dates, daily price, declared value and the two rates (in basis points,
   integers only) into fee, deposit, commission, earning and total. Rounding is half-up with integer arithmetic
   (`(amount * bps + 5000) ~/ 10000`), never doubles. The same cases in `money_cases.json` are checked against the SQL
   function, so the app and the server always agree.
2. **Item details.** The date picker greys out dates from `get_blocked_dates`; the cost card uses `Money.breakdown` with
   the live settings; **Send request** carries a retry key so a double tap creates one booking.
3. **My bookings.** `next_step.dart` turns a booking's status, payment, receipt and settlement into one banner
   ("Pay now", "Show handover code", "Confirm receipt"...); it is pure Dart and unit-tested.
4. **Payment.** The upload stays disabled until the borrower terms are ticked; the tick, the terms id and the app version
   go to `submit_payment_proof`; "Manual payment (prototype)" is always visible.
5. **QA.** The test log matrix is the plan's manual list; every automated level has a command in `test-plan.md`.

## Questions and answers

- *Why basis points?* `0.1 + 0.2` is not `0.3` in floating point. Integer basis points make every rupee exact and
  reproducible in SQL.
- *What if the settings change while the Borrower is on the screen?* The server recomputes everything from the snapshot
  it takes at request time; the shown price is a preview, and a changed rate applies only to new requests.
- *How does the Borrower know what to do next?* The next-step banner, the notification bell (live count through
  Realtime) and reminders from the scheduled job (pay now, pickup day, return tomorrow).
- *How did you test?* Unit tests on the money fixtures, widget tests on Explore, item details, payment and next step,
  the lifecycle test on fakes, the manual matrix on two phones, and the SQL suites for parity.
