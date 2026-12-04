# item_details

**Owner: Smaran**

Photo carousel, condition, daily price, deposit shown separately, date picker with blocked dates, cost breakdown, ratings (`ItemRatingSection`), save (heart) and report (menu).

Layout
- `routes.dart`: `/item-details` and `/item-details/:id`.
- `application/`: `itemDetailsProvider` (item, blocked dates, settings loaded together, never throws), friendly error texts for every booking and payment error code (`friendlyBookingError`), idempotency key.
- `presentation/`: the screen, `CostBreakdownCard`, `PhotoCarousel`.

Money: every number comes from `Money` in `rental_core` (deposit = max(deposit rate x declared value, `min_deposit_amount`)). Nothing is calculated in a widget.
ID gate: "Send rental request" calls `ensureIdSubmitted` (`shared/id_gate.dart`) first.
Requests are live: the button calls `create_booking_request` with a retry key (a double tap or a retry returns the same booking). Blocked dates come from `get_blocked_dates`; an overdue or disputed item is blocked from today on. `bookingRequestsEnabledProvider` is now `true` and only exists so tests can switch it off.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
