# analytics

**Owner: Smaran** (built by Mohan in Build 0.7; Smaran reviews as CODEOWNER)

Totals for 7, 30, 90 or 365 days (requests, paid bookings, completed, rental value paid, Sapati commission of settled
bookings, deposit deductions, recorded payouts, request-to-payment percentage), a daily bar chart (requests and paid
bookings), and bars for bookings by status, category and area, plus people and listings.

- Data: `AdminAnalyticsRepository` (`admin_analytics`). Every number is computed in the database; nothing is estimated.
- Charts are plain Flutter widgets with the number written next to each bar (colour is never the only signal). Swapping in
  `fl_chart` later only touches `presentation/analytics_screen.dart`.

Layout
- `routes.dart`: exposes `analyticsRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `presentation/`: screens and widgets. `application/`: Riverpod providers.
