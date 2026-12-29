# owner_earnings

Earnings screen: totals on hold, due and paid, and one line per booking; "Rate the Renter" on completed bookings.

Layout
- `routes.dart`: `/earnings` (from the Listings tab and the Handovers screen).
- `application/earnings_providers.dart`: `earningsProvider` (`list_my_earnings`, page by page), `earningTotalsProvider` (`get_my_earning_totals`, over all rows).
- `presentation/owner_earnings_screen.dart`: totals with `EarningTotals`, lines with status and, when paid, the transfer reference.

On hold = paid by the Renter, not settled yet (also while in dispute). Due = Sapati owes it. Paid = recorded by an admin with a reference. "Payouts and refunds are recorded here, but paid outside the app by an admin."

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
