# apps/admin_web (Rental Admin, Flutter Web)

Panel for Sapati staff. Title: **Rental Admin**. Hosted on Cloudflare Pages (for example admin.sapati.com).

## Run
```bash
flutter run -d chrome --dart-define-from-file=../../env/dev.json
flutter build web --release --dart-define-from-file=../../env/dev.json
```
Without the env file the panel runs on fakes: sign in with admin@sapati.test / admin12345. The fake Orders and Payments
queues start with two demo orders (one to approve, one payment to check). Since Build 0.6 the fake Disputes, Settlement and
Users screens start with one demo case per queue: a smooth return to settle, a damage case (with a Borrower concern), a late
return, an overdue item, a locked handover code, a settled booking with a payout due, and four demo users. Since Build 0.7 the
fake Reports screen starts with two open reports (a listing and a person), the audit log with demo entries, and the overview
and analytics are computed from the same fake bookings ("Run checks now" logs runs that change nothing in fake mode).

## Structure
```
lib/main.dart, app.dart           entry and MaterialApp.router (Mohan)
lib/router/admin_router.dart      ShellRoute plus each feature's routes (Mohan)
lib/features/shell/               side navigation, layout, admin role guard, providers, error texts (Mohan)
lib/features/<feature>/           one owner per folder, see each README
```

| Feature | Owner | State after Build 0.6 |
| --- | --- | --- |
| shell, kyc_queue | Mohan | done (Phase 1) |
| orders, payments, terms_manager, settings | Mohan | done (Phase 2) |
| users, settlement, disputes | Mohan | done (Phase 3); settlement takes an optional payout screenshot since Build 0.7 |
| overview, reports | Mohan | **done (Phase 4, Build 0.7)**: counts that need work, scheduled checks with "Run checks now", report decisions |
| analytics, audit_log | Smaran | **done (Phase 4, Build 0.7, built by Mohan)**: totals, daily chart, status, category and area; read-only log with filter |
| release | Mohan | **done (Phase 5, Build 0.8)**: go-live checklist from the database, legal review of the terms, minimum app version and service notice |

Build 0.8 update 1 (brand pack): the logo at the top of the side navigation, the R tile in the app bar and on the login
card, the "Operations at a glance" hero on the left of the login page on wide screens, brand favicon and icons, a
link-preview image (`og:image`) and a brand loading screen in `web/index.html` until Flutter starts. Images in
`assets/brand/` (`lib/config/brand_assets.dart`).

Build 0.8: version `1.0.0+1` (shown at the bottom of the side navigation; release builds pass `APP_VERSION`), brand icons and
favicon, `web/_headers` (security headers for Cloudflare Pages), `web/robots.txt` and a `noindex` meta tag. Deployed by
`.github/workflows/deploy-admin.yml` on every release tag or by hand (`docs/release/release-runbook.md`).

Charts are plain Flutter widgets (bars with the number written next to them), so the panel needs no chart package. The admin
panel depends on `image_picker` (browser file picker) for the optional payout screenshot.

The `web/` platform folder is created once by `scripts/bootstrap.sh` (or `.ps1`) at the repo root, then committed.
