# Mohan: lead, foundation, identity, admin operations, release

## Your files

| Area | Files |
| --- | --- |
| Repository and CI | `.github/` (CODEOWNERS, rulesets, workflows: flutter-ci, db-ci, release, deploy-admin, backup-db, keepalive, retention), root `pubspec.yaml` (Dart workspace), `analysis_options.yaml`, `scripts/`, `tools/` |
| Theme and shared widgets | `packages/rental_core/lib/theme/`, `widgets/` (except `terms_checkbox.dart`), `constants/` |
| Data seam | `packages/rental_data/lib/repositories/backend.dart` (`RentalBackend`), Phase 4 and 5 interfaces and fakes (`phase4/`, `phase5/`, `release_repositories.dart`) |
| Mobile | `apps/mobile/lib/{main,app}.dart`, `router/`, `shared/` (main shell, ID gate, offline bar, app status banners), `features/auth/`, `features/profile_kyc/` (profile, ID upload, saved, delete account, accepted terms and PDF, About) |
| Admin web | `apps/admin_web/lib/features/` shell, overview, users, kyc_queue, orders, payments, settlement, disputes, reports, terms_manager, settings, release |
| Release | `apps/mobile/android/app/build.gradle.kts` (signing), `tools/release_check.sh`, `docs/release/` |
| Implemented for the team (Build 0.6 to 0.8) | Phase 4 and 5 migrations, pgTAP suites (phase4, phase5, security), Edge Functions, notifications and reviews screens, analytics and audit log screens, `tools/sql_standalone/` |

## Two-minute walk-through

1. **Monorepo with one owner per folder.** Four Dart packages in one workspace; CODEOWNERS makes the owner review every
   change in their folder; `main` is protected; CI runs format, analyze, every test and every SQL suite.
2. **The seam.** Screens read Riverpod providers; providers call `RentalBackend.<factory>()`; with build-time keys it
   returns the Supabase repository, without them an in-memory fake that follows the same rules. Show
   `backend.dart` and one provider, for example `appStatusRepositoryProvider` in `apps/mobile/lib/shared/app_status.dart`.
3. **The ID gate.** `shared/id_gate.dart` stops a request or a listing until an ID is submitted; the database refuses it
   anyway (`KYC_REQUIRED`), so the app check is only for a friendly message.
4. **Admin operations.** Every admin action is one RPC that checks `is_admin()` and writes `audit_log`; the screens only
   collect the decision and a reason. Show Payment verification: the admin types the amount received and the server
   compares it with the snapshot.
5. **Release.** Tag `v1.0.0`: `release.yml` builds signed, obfuscated APKs, refuses a debug-signed APK, attaches
   checksums to a draft release. The admin **Release checks** screen asks the database for a go-live checklist.

## Questions and answers

- *Why Riverpod and go_router?* Riverpod providers are easy to override in tests (every widget test swaps a fake in);
  go_router gives one redirect function for the auth guard, tested in `auth_redirect_test.dart`.
- *Why fakes as well as Supabase?* Parallel work from day one (screens before the RPCs existed), offline demos, fast
  widget tests. The SQL suites are the reference; the fakes copy the rules.
- *How is the admin role protected?* `profiles.role` has no client update grant; admins are set by hand in SQL; every
  admin RPC checks `is_admin()`; the admin web guard is only for the UI.
- *How is the release APK signed?* Upload key in a password manager and in four GitHub secrets; `build.gradle.kts`
  reads `key.properties`; the workflow writes it, builds, checks the certificate with `apksigner` and deletes the key.
- *What does Release checks really check?* `admin_release_status()` in the Phase 5 migration: settings present, one
  active terms version per audience and its legal review, admins, bucket privacy, RLS on every table, `search_path` on
  every security-definer function, nothing callable signed-out except two functions, pg_cron schedules and last run,
  the code secret in Vault, the minimum app version. Each check is proven to detect a fault in `phase5_release.test.sql`.
- *What would you do differently?* Generate the API contract from the database earlier (now `docs/rpc-reference.md`);
  start the integration test on a device in Phase 1, not Phase 5.
