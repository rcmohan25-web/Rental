# Mohan Rokaya: lead, foundation, identity, admin operations, release

## Role
Team lead and repository admin (`rcmohan25-web`). Owns the repository setup, CI and releases, the shared theme and
widgets, mobile `auth` and `profile_kyc`, and the admin panel except analytics and audit log. From Build 0.6 he also
built parts planned for the others: Srijan's Phase 3 backend and Renter screens (with access to Srijan's Supabase
project), and all of Phases 4 and 5 (migrations, pgTAP suites, Edge Functions, notifications and reviews, analytics and
audit log screens). Smaran and Srijan reviewed those PRs as CODEOWNERS.

## Your files

| Area | Files |
| --- | --- |
| Repository and CI | `.github/` (CODEOWNERS, ruleset, templates, workflows: flutter-ci, db-ci, release, deploy-admin, backup-db, keepalive, retention), root `pubspec.yaml`, `analysis_options.yaml`, `scripts/`, `tools/` |
| Theme and shared widgets | `packages/rental_core/lib/theme/`, `widgets/` (except `terms_checkbox.dart`), `constants/`, `formatters/`, `errors/` |
| Data seam | `packages/rental_data/lib/repositories/backend.dart` (`RentalBackend`), identity, admin, Phase 4 and 5 interfaces and fakes, `FakeBookingStore` |
| Mobile | `apps/mobile/lib/{main,app}.dart`, `router/`, `config/`, `shared/`, `features/auth/`, `features/profile_kyc/` |
| Admin web | `apps/admin_web/lib/features/` shell, overview, users, kyc_queue, orders, payments, settlement, disputes, reports, terms_manager, settings, release |
| Built for the team | Phase 3 to 5 migrations and suites (`phase3`, `phase4`, `phase5_release`, `security_regression`), `supabase/functions/`, `tools/sql_standalone/`, notifications, reviews, analytics, audit log, Renter handover, return and earnings screens |
| Docs | `README.md`, `CONTRIBUTING.md`, `docs/BUILD_LOG.md`, `docs/architecture.md`, `docs/business-rules.md`, `docs/release/`, `docs/brand/`, `docs/team/` |

## Two-minute walk-through

1. **Monorepo, one owner per folder.** Four Dart packages in one workspace; CODEOWNERS makes the owner review every
   change in their folder; `main` is protected; CI runs format, analyze, every test and every SQL suite.
2. **The seam.** Screens read Riverpod providers; providers call `RentalBackend.<factory>()`; with build-time keys it
   returns the Supabase repository, without them an in-memory fake that follows the same rules. Show `backend.dart` and
   `appStatusRepositoryProvider` in `apps/mobile/lib/shared/app_status.dart`.
3. **The ID gate.** `shared/id_gate.dart` stops a request or a listing until an ID is submitted; the database refuses it
   anyway (`KYC_REQUIRED`), so the app check only gives a friendly message.
4. **Admin operations.** Every admin action is one RPC that checks `is_admin()` and writes `audit_log`; the screens only
   collect the decision and a reason. Show Payment verification: the admin types the amount received and the server
   compares it with the snapshot.
5. **Release.** Tag `v1.0.0`: `release.yml` builds signed, obfuscated APKs, refuses a debug-signed APK and attaches
   checksums to a draft release. The admin **Release checks** screen asks the database for a go-live checklist.

## Questions and answers

- *Why Riverpod and go_router?* Providers are easy to override in tests (every widget test swaps a fake in); go_router
  gives one redirect function for the auth guard, tested in `auth_redirect_test.dart`.
- *Why fakes as well as Supabase?* Parallel work from day one, offline demos, fast widget tests. The SQL suites are the
  reference; the fakes copy the rules.
- *How is the admin role protected?* `profiles.role` has no client update grant; admins are set by hand in SQL; every
  admin RPC checks `is_admin()`; the admin web guard is only for the UI.
- *How is the release APK signed?* Upload key in a password manager and four GitHub secrets; `build.gradle.kts` reads
  `key.properties`; the workflow writes it, builds, checks the certificate with `apksigner` and deletes the key.
- *What does Release checks check?* `admin_release_status()`: settings, one active terms version per audience and its
  legal review, admins, bucket privacy, RLS on every table, `search_path` of every definer function, the signed-out
  surface, pg_cron schedules and the last run, the code secret in Vault, the minimum app version. Each check is proven
  to catch a planted fault in `phase5_release.test.sql`.
- *What would you do differently?* Generate the API contract from the database earlier (now Appendix A of
  `docs/api-contract.md`) and start the device integration test in Phase 1, not Phase 5.

## Repository administration
- Ruleset: import `.github/rulesets/main-protection.json` (pull request with one Code Owner review, squash only, linear
  history, required check "Analyze and test"; add the database jobs as required checks when convenient).
- Secrets, signing key, Supabase projects, Edge Functions and deployment: `docs/release/release-runbook.md` parts 1 to 3.
- Labels and the first issues were created once with `scripts/setup_github.mjs`.
- The Flutter version is pinned once in `.github/workflows/flutter-ci.yml` (3.47.3).
