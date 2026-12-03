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

Charts are plain Flutter widgets (bars with the number written next to them), so the panel needs no chart package. The admin
panel depends on `image_picker` (browser file picker) for the optional payout screenshot.

The `web/` platform folder is created once by `scripts/bootstrap.sh` (or `.ps1`) at the repo root, then committed.
