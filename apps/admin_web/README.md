# apps/admin_web (Rental Admin, Flutter Web)

Panel for Sapati staff, version **1.0.0+1**, hosted on Cloudflare Pages (project `rental-admin`; optional domain admin.sapati.com).

## Run
```bash
flutter run -d chrome --dart-define-from-file=../../env/dev.json
flutter build web --release --dart-define-from-file=../../env/demo.json
```
Without the env file the panel runs on fakes (admin@sapati.test / admin12345) with demo data in every queue: orders and
payments to check, one case per disputes and settlement queue, demo users, two open reports, audit entries, and an
overview and analytics computed from the same fake bookings.

## Structure
```
lib/main.dart, app.dart           entry and MaterialApp.router (Mohan)
lib/router/admin_router.dart      ShellRoute plus each feature's routes.dart (Mohan)
lib/config/                       env and brand assets (Mohan)
lib/features/<feature>/           one folder per page, see each README
web/                              index.html (brand loading screen, og:image, noindex), manifest, icons, _headers, robots.txt
```

| Page | Feature folder | Owner |
| --- | --- | --- |
| Sign-in, side navigation, guard | `shell` | Mohan |
| Overview (work to do, scheduled checks, Run checks now) | `overview` | Mohan |
| ID verification | `kyc_queue` | Mohan |
| Orders, Payments | `orders`, `payments` | Mohan |
| Disputes and case page | `disputes` | Mohan |
| Settlement and ledger | `settlement` | Mohan |
| Users | `users` | Mohan |
| Reports | `reports` | Mohan |
| Terms manager, Platform settings | `terms_manager`, `settings` | Mohan |
| Analytics, Audit log | `analytics`, `audit_log` | Smaran (built by Mohan) |
| Release checks | `release` | Mohan |

Charts are plain Flutter widgets (no chart package). `image_picker` is used for the optional payout screenshot.
Deployed by `.github/workflows/deploy-admin.yml` on every release tag or by hand (`docs/release/release-runbook.md`).

## Tests
`flutter test`: `widget_test` (overview), `kyc_queue_test`, `orders_payments_test`, `settings_values_test`,
`cases_ledger_users_test`, `phase4_admin_test`, `phase5_admin_test`.

## Builds 1.3 to 1.6
- **eSewa payments (test)** (`/payments/esewa`): every eSewa attempt, read-only, with "refund due" rows.
- **Moderation** (`/moderation`): hide or show reviews, handle reported chat messages. **Users > Legal name**.
- Platform settings: "eSewa online payment (test mode)", "Instant booking payment time (minutes)", "Delivery address
  required".
- `web/_headers`: Content-Security-Policy in report-only mode; the loading-screen script moved to `web/loading.js`.
- Sentry when `SENTRY_DSN` is set (`lib/config/monitoring.dart`, no personal data).

## Build 1.7
- **Rental agreements** (`/agreements`, `?booking=<id>`): open, print (package `printing`) and check a booking's
  agreement; opening one is audited.
- New login without the photo (navy gradient panel with the drawn R); side navigation with a pink pill on the selected
  page; Plus Jakarta Sans and the new card look from `AppTheme`.
