# item_details

Photo carousel, condition, price, ratings (`ItemRatingSection`), save (heart), report (menu), and what the active marketplace mode offers:
- **Managed Rental:** deposit, delivery, date picker with blocked dates, cost breakdown, "Send rental request" (`RentalRequestSection`).
- **Peer-to-Peer:** asking price, the notice about money, "Contact Owner" (`ContactOwnerSection`, feature `messages`).
- Mode loading or unknown: neither. The mode is read again each time the page opens (`listingModeProvider`), and after
  `MODE_NOT_ACTIVE`; then a card says that nothing was sent.

Layout
- `routes.dart`: `/item-details` and `/item-details/:id`.
- `application/`: `itemDetailsProvider` (item, blocked dates, settings loaded together, never throws), friendly error texts for every booking and payment error code (`friendlyBookingError`), idempotency key.
- `presentation/`: the screen, the two sections, `CostBreakdownCard`, `PhotoCarousel`.

Money: every number comes from `Money` in `rental_core` (deposit = max(deposit rate x declared value, `min_deposit_amount`)). Nothing is calculated in a widget.
ID gate: "Send rental request" calls `ensureIdSubmitted` (`shared/id_gate.dart`) first.
Requests are live: the button calls `create_booking_request` with a retry key (a double tap or a retry returns the same booking). Blocked dates come from `get_blocked_dates`; an overdue or disputed item is blocked from today on.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
