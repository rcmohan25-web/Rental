# apps/admin_web (Rental Admin, Flutter Web)

Panel for Sapati staff, version **1.0.0+1**, hosted on Cloudflare Pages (project `rental-admin`; optional domain admin.sapati.com).

## Run
```bash
flutter run -d chrome --dart-define-from-file=../../env/dev.json
flutter build web --release --dart-define-from-file=../../env/demo.json
```
Without the env file a **development** build runs on fakes (admin@sapati.test / admin12345) with demo data in every queue: orders and
payments to check, one case per disputes and settlement queue, demo users, two open reports, audit entries, and an
overview and analytics computed from the same fake bookings. A **release** build without usable keys shows only
"Rental Admin cannot start" and a code (`docs/environments.md`).

## Structure
```
lib/main.dart, app.dart           entry and MaterialApp.router
lib/router/admin_router.dart      ShellRoute plus each feature's routes.dart
lib/config/                       env and brand assets
lib/features/<feature>/           one folder per page, see each README
web/                              index.html (brand loading screen, og:image, noindex), manifest, icons, _headers, robots.txt
```

| Page | Feature folder |
| --- | --- |
| Sign-in, side navigation, guard | `shell` |
| Overview (work to do, scheduled checks, Run checks now) | `overview` |
| ID verification | `kyc_queue` |
| Orders, Payments | `orders`, `payments` |
| Disputes and case page | `disputes` |
| Settlement and ledger | `settlement` |
| Users | `users` |
| Complaints | `complaints` |
| Prohibited items | `prohibited_items` |
| Reports | `reports` |
| Marketplace Settings | `marketplace`: mode, history, switch |
| Terms manager, Platform settings | `terms_manager`, `settings` |
| Analytics, Audit log | `analytics`, `audit_log` |
| eSewa payments | `payments` (`/payments/esewa`): every attempt, read-only, with "refund due" rows |
| Moderation | `moderation`: hide or show reviews, handle reported chat messages |
| Rental agreements | `agreements`: open, print and check a booking's agreement (audited) |
| Release checks | `release` |

Charts are plain Flutter widgets (no chart package). `image_picker` is used for the optional payout screenshot.
Deployed by `.github/workflows/deploy-admin.yml` on every release tag or by hand (`docs/operations/release-runbook.md`).

## Tests
`flutter test` covers the overview, ID queue, orders and payments, settings values, cases, ledger and users, reports and
audit log, release checks, eSewa and moderation, agreements, Marketplace Settings, the login screen and the second sign-in step. See `docs/development/testing.md`.

## Web hosting and monitoring
- `web/_headers` sends the security headers. The Content-Security-Policy is enforced (`docs/security.md`, last section).
  The loading-screen script is in `web/loading.js` so the policy needs no inline script.
- Sentry runs when `SENTRY_DSN` is set (`lib/config/monitoring.dart`, no personal data).
