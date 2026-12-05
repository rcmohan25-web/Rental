# borrower_bookings

**Owner: Smaran**

My bookings, booking detail with the next-step banner, payment screen (QR, proof upload, borrower terms tick), contact and handover code cards, receipt confirmation, deposit refund status (with any late fee or deduction), rating prompt, "Terms you accepted" link, "Report a problem with the Renter". Updates live.

Layout
- `routes.dart`: `/bookings`, `/bookings/:id`, `/bookings/:id/pay`.
- `application/booking_providers.dart`: `myBookingsProvider` (stream), payment record, contact, borrower terms, handover code and item title providers. The booking status is part of the key of the payment and contact providers, so they refetch when the booking moves on.
- Also in `booking_providers.dart`: `borrowerHandoverRepositoryProvider`, `receiptProvider`, `settlementProvider`.
- `application/next_step.dart`: `nextStepFor` (now also takes the receipt and the settlement: Confirm receipt, Refund on the way, Deposit refunded, Item overdue) and `timelineIndex` (pure logic, unit tested).
- `presentation/borrower_bookings_screen.dart`, `booking_detail_screen.dart`, `payment_screen.dart`, `widgets/booking_cards.dart`, `widgets/handover_cards.dart` (`ReceiptCard`, `RefundCard`).

Rules shown to the user
- Every payment screen shows "Manual payment (prototype)" and the QR instruction. The app moves no money.
- The Borrower ticks the borrower terms before the proof can be sent. The version id sent with the tick is the one snapshotted on the booking.
- Phone number and exact pickup address appear only when the server says the contact is unlocked (payment verified). The handover code is fetched only when the Borrower taps "Show handover code".
- After the handover the Borrower confirms the item is fine or reports a problem with a note (once; a problem goes to the admins). After the return the deposit card shows held, refund due or refunded (with the reference), and any deduction Sapati decided. Admin notes are never shown.
- Build 1.1: the payment screen sends one retry key per visit (a double tap creates one payment); from the handover on, booking detail shows the item photos recorded at pickup and return (`shared/handover_photos_section.dart`).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
