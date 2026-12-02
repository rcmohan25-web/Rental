# borrower_bookings

**Owner: Smaran**

My bookings, booking detail with the next-step banner, payment screen (QR, proof upload, borrower terms tick), contact and handover code cards. Updates live.

Layout
- `routes.dart`: `/bookings`, `/bookings/:id`, `/bookings/:id/pay`.
- `application/booking_providers.dart`: `myBookingsProvider` (stream), payment record, contact, borrower terms, handover code and item title providers. The booking status is part of the key of the payment and contact providers, so they refetch when the booking moves on.
- `application/next_step.dart`: `nextStepFor` and `timelineIndex` (pure logic, unit tested).
- `presentation/borrower_bookings_screen.dart`, `booking_detail_screen.dart`, `payment_screen.dart`, `widgets/booking_cards.dart`.

Rules shown to the user
- Every payment screen shows "Manual payment (prototype)" and the QR instruction. The app moves no money.
- The Borrower ticks the borrower terms before the proof can be sent. The version id sent with the tick is the one snapshotted on the booking.
- Phone number and exact pickup address appear only when the server says the contact is unlocked (payment verified). The handover code is fetched only when the Borrower taps "Show handover code".
- Receipt confirmation, return and refund views belong to Phase 3.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
