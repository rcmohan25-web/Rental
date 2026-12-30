# renter_bookings

My bookings, booking detail with the next-step banner, payment screen (QR, proof upload, renter terms tick), contact and handover code cards, receipt confirmation, deposit refund status (with any late fee or deduction), rating prompt, "Terms you accepted" link, "Report a problem with the Owner". Updates live.

In Peer-to-Peer the list says that these bookings continue and that new rentals are arranged in Messages.

Layout
- `routes.dart`: `/bookings`, `/bookings/:id`, `/bookings/:id/pay`.
- `application/booking_providers.dart`: `myBookingsProvider` (stream of the newest 50; `myBookingsLimitProvider` makes it longer), `myBookingProvider(id)` (one booking however old; the detail and payment screens use it), payment record, contact, renter terms, handover code and item title providers. The booking status is part of the key of the payment and contact providers, so they refetch when the booking moves on.
- Also in `booking_providers.dart`: `renterHandoverRepositoryProvider`, `receiptProvider`, `settlementProvider`.
- `application/next_step.dart`: `nextStepFor` (also takes the receipt and the settlement: Confirm receipt, Refund on the way, Deposit refunded, Item overdue) and `timelineIndex` (pure logic, unit tested).
- `presentation/renter_bookings_screen.dart`, `booking_detail_screen.dart`, `payment_screen.dart`, `widgets/booking_cards.dart`, `widgets/handover_cards.dart` (`ReceiptCard`, `RefundCard`).

Rules shown to the user
- Every payment screen shows "Manual payment (prototype)" and the QR instruction. The app moves no money.
- The Renter ticks the renter terms before the proof can be sent. The version id sent with the tick is the one snapshotted on the booking.
- Phone number and exact pickup address appear only when the server says the contact is unlocked (payment verified). The handover code is fetched only when the Renter taps "Show handover code".
- After the handover the Renter confirms the item is fine or reports a problem with a note (once; a problem goes to the admins). After the return the deposit card shows held, refund due or refunded (with the reference), and any deduction Sapati decided. Admin notes are never shown.
- The payment screen sends one retry key per visit (a double tap creates one payment); from the handover on, booking detail shows the item photos recorded at pickup and return (`shared/handover_photos_section.dart`).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
