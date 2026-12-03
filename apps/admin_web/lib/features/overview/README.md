# overview

**Owner: Mohan** (Build 0.7)

The admin home page (`/`). Tiles with what needs work now (IDs to check, orders, payments, locked codes, returns to settle,
disputes, overdue items, escalation due, payouts due, reports), each opening its screen; platform size; and the scheduled
checks with their last run and a **Run checks now** button (`admin_run_jobs`).

- Data: `AdminOverviewRepository` (`admin_overview`, `admin_run_jobs`). Fake: counts from the shared `FakeBookingStore`.
- "Runs automatically (pg_cron)" appears only when the database really has pg_cron; otherwise the chip says the checks
  must be run by hand.
- Layout: `routes.dart`, `application/overview_providers.dart`, `presentation/overview_screen.dart`.
