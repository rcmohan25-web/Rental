# Smaran's build log

Team overview: `docs/BUILD_LOG.md`.

| Build | PR | Branch | What Smaran delivered |
| --- | --- | --- | --- |
| 0.2 / 0.3 | #26 | `feature/money-utilities-smaran` | `money.dart` (days, fee, deposit, commission, earning, late fee placeholders), `money_cases.json`, `money_test.dart`, hand-written models, fake repositories, first Explore and Item details screens, Phase 0 Dart mapping (now merged into the contract, section 1.1). |
| 0.4 | #31 | `feature/phase1-borrower-money` | Minimum deposit in `Money.deposit` and `Money.breakdown` (14 breakdown cases), `AppSettings.minDepositAmount` and `Booking.minDepositAmount` (`contract-change`), Explore and Item details on `RentalBackend` with the ID gate, `TermsCheckbox`, test plan. |
| 0.5 | #34 | `feature/phase2-borrower` | Live requests with a retry key, My bookings (stream), booking detail (next step, cost, contact, handover code, progress, cancel), payment screen (channel, static QR, reference, screenshot, borrower terms tick), `BorrowerPaymentRepository` and fake, `FakeBookingRepository` on the shared store, error texts, tests `borrower_payment_flow_test`, `next_step_test`, `payment_screen_test`. |
| 0.6 | #39, #40 | `feature/phase3-borrower` | Receipt confirmation (fine or a problem with a note), deposit refund card (held, due, refunded with reference, deduction), next-step states for Phase 3, `NOTE_REQUIRED` text, `borrower_handover_test`. Fix: the problem dialog disposes its controller after the closing animation. |
| 0.7 | review of #42 | | Reviewed the notifications, reviews, analytics and audit log screens built by Mohan; Phase 4 manual checks added to the test plan. |
| 0.8 | review of #43 | | Reviews the integration test, the release test log and the one-line "Terms you accepted" link in booking detail. |
| 1.1 | #45 | `build-1.1` | Built by Mohan in Smaran's folders: payment screen sends a retry key, booking detail shows the handover item photos, `PHONE_REQUIRED` text for requests, fake payment retry test. Smaran reviews as CODEOWNER. |
| 1.2 | #46 | `build-1.2` | Built by Mohan in Smaran's folders: Push and e-mail settings screen and route, event groups and labels, settings button on the notifications screen, notifications README. Smaran reviews as CODEOWNER. |
| 1.3 to 1.6 | review | `build-1.3-1.7` | Built by Mohan in Smaran's folders: `money.dart` delivery fee (`MoneyBreakdown.deliveryFee`, `maxDeliveryFee`) with the `delivery` fixtures and tests; models `Booking` and `Item` (delivery fee, instant, hold, Renter photo and ID badge); new features `gateway_payment` (eSewa checkout in a web view), `delivery` (map pin address picker, Borrower delivery card), `chat` (chat screen, chat button); payment screen with the eSewa card, address check and instant-booking rule; booking detail with delivery, trust and chat; item details with delivery fee, instant badge and the Renter's trust card; new error texts; notification texts for chat, review hidden, refunds and reports. Smaran reviews as CODEOWNER. |
| 1.7 | review | `build-1.3-1.7` | Built by Mohan in Smaran's folders: Explore restyled (navy gradient header with the search and filters inside), "Rental agreement (PDF)" button on booking detail. Smaran reviews these screens on a phone and approves contract v2.8. |

## Open (Phase 5 gate)
Run the mobile and admin tests and the integration test on your phone; fill in your rows of `docs/release/test-log.md`
(including the accessibility rows); rehearse your parts of `docs/release/demo-script.md`; approve contract v2.1.
