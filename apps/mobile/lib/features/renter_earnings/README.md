# renter_earnings

**Owner: Srijan** (built by Mohan in Build 0.6)

Earnings screen: totals on hold, due and paid, and one line per booking; "Rate the Borrower" on completed bookings.

Layout
- `routes.dart`: `/earnings` (from the Listings tab and the Handovers screen).
- `application/earnings_providers.dart`: `earningsProvider` (`list_my_earnings`).
- `presentation/renter_earnings_screen.dart`: totals with `EarningTotals`, lines with status and, when paid, the transfer reference.

On hold = paid by the Borrower, not settled yet (also while in dispute). Due = Sapati owes it. Paid = recorded by an admin with a reference. "Payouts and refunds are recorded here, but paid outside the app by an admin."

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
