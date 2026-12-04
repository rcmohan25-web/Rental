# Smaran Aryal: Borrower experience, money library, notifications, analytics, QA

## Role
Owns the Borrower side of the mobile app, the money library and its fixtures, the terms tick widget, the
notifications and reviews features, the admin analytics and audit log screens, and quality assurance (test plan and
release test log). Co-owns the API contract and the models with Srijan. The notifications, reviews, analytics and
audit log screens were built by Mohan in Build 0.7; Smaran reviewed them as CODEOWNER and owns them from now on.

## Your files

| Area | Files |
| --- | --- |
| Money | `packages/rental_core/lib/money/money.dart`, `shared/fixtures/money_cases.json`, `packages/rental_core/test/money_test.dart` |
| Terms tick | `packages/rental_core/lib/widgets/terms_checkbox.dart` and its test |
| Models (with Srijan) | `packages/rental_data/lib/models/`, repository interfaces |
| Borrower app | `apps/mobile/lib/features/explore/`, `item_details/`, `borrower_bookings/` (requests, My bookings, next step, payment, handover code, receipt, refund) |
| Notifications and reviews | `apps/mobile/lib/features/notifications/`, `reviews/` (texts in `notification_text.dart`) |
| Admin | `apps/admin_web/lib/features/analytics/`, `audit_log/` |
| QA | `docs/test-plan.md`, `docs/release/test-log.md`, `apps/mobile/integration_test/`, Borrower widget tests, `packages/rental_data/test/release_lifecycle_test.dart` |

## Two-minute walk-through

1. **One money formula.** `Money.breakdown` turns dates, daily price, declared value and the rates (basis points,
   integers only) into fee, deposit, commission, earning and total; half-up rounding is `(amount * bps + 5000) ~/ 10000`.
   The same `money_cases.json` cases are checked against the SQL calculator, so the app and the server always agree.
2. **Item details.** The date picker greys out dates from `get_blocked_dates`; the cost card uses `Money.breakdown` with
   the live settings; **Send request** carries a retry key so a double tap creates one booking.
3. **My bookings.** `next_step.dart` turns status, payment, receipt and settlement into one banner ("Pay now", "Show
   handover code", "Confirm receipt", "Refund on the way"); pure Dart, unit tested.
4. **Payment.** Upload stays disabled until the borrower terms are ticked; the tick, terms id and app version go to
   `submit_payment_proof`; "Manual payment (prototype)" is always visible.
5. **QA.** The test log matrix is the plan's manual list; every automated level has a command in `docs/test-plan.md`.

## Questions and answers

- *Why basis points?* `0.1 + 0.2` is not `0.3` in floating point; integers make every rupee exact and reproducible in SQL.
- *What if the settings change while the Borrower is on the screen?* The server recomputes from its own snapshot at
  request time; the shown price is a preview and a changed rate applies only to new requests.
- *How does the Borrower know what to do next?* The next-step banner, the notification bell (live count via Realtime)
  and scheduled reminders (pay now, pickup day, return tomorrow).
- *How did you test?* Unit tests on the money fixtures, widget tests on Explore, Item details, payment and next step,
  the lifecycle test on fakes, the manual matrix on two phones, and the SQL suites for parity.
