# Build 0.8, Mohan (Phase 5: release, version 1.0.0, the whole phase)

> **Update 1 (4 December 2026): brand pack applied.** The zip now also carries Sapati's brand files and their use:
> icons, native and **animated splash** (the R draws itself on; video `docs/brand/splash_motion.mp4`), the welcome
> screen on the landing design, **How Rental works** onboarding, the auth header, the admin logo, login hero, favicon,
> og image and loading screen, and the README banner. Map of every file: `docs/brand/README.md`. Copy the whole zip
> again (it replaces the first Build 0.8 zip). Extra checks: run the app on a phone and watch the splash; Android 12+
> shows the system splash in navy first; long-press the launcher icon on Android 13 with themed icons on.

**One zip this build** (`build-0.8-mohan.zip`). Mohan implements every Phase 5 item, including the parts the plan gives
to Smaran (integration test, test log, accessibility checks) and Srijan (migration, security tests, seed, data and
security docs). Smaran and Srijan have **no code to merge**; they review the PR as CODEOWNERS and do the team checks below.
Branch: `feature/phase5-release`. Labels `phase-5`, `contract-change` (adds four RPCs; contract v2.0).

## What this build delivers

**Database** (`supabase/migrations/20261217010000_phase5_release.sql`, details in `supabase/PHASE5_STATUS.md`)
- Handover code secret in **Supabase Vault** (copied, checked, then removed from the plain table; codes already issued
  keep working). Without Vault (plain PostgreSQL) nothing changes.
- Settings `min_app_version` and `service_notice`; `get_app_status()` (also signed out).
- `get_my_terms_acceptances` (re-read the exact accepted versions).
- Legal review of terms: `terms_documents.reviewed_by/at/review_note`, `admin_record_terms_review`.
- `admin_release_status`: go-live checklist (11 checks) computed by the database.

**Mobile** (`apps/mobile`)
- Profile: **Terms you accepted** (`/profile/terms`), one version with **Share as PDF** and **Print**
  (`/profile/terms/view`), **About Rental** (`/profile/about`).
- Borrower booking: "Terms you accepted" link from payment submitted onwards.
- Tabs: red "please update" bar when the build is older than the minimum version; blue service notice bar.
- Version `1.0.0+1`; release signing (`android/key.properties`, example file added); brand launcher icon and splash.
- New dependencies: `pdf`, `printing`; dev `integration_test`.

**Admin web** (`apps/admin_web`)
- **Release checks** (`/release`): summary, the 11 checks, record the legal review of each active terms version,
  minimum app version and service notice.
- Version in the side navigation; brand icons and favicon; `web/_headers`, `web/robots.txt`, `noindex`.

**Data layer** (`packages/rental_data`): `release_repositories.dart` (models and three interfaces),
`fake/fake_release_repositories.dart`, `supabase/supabase_release_repositories.dart`, barrel `phase5/release_ops.dart`,
`RentalBackend.appStatus()`, `termsHistory()`, `adminRelease()`. **No frozen model changed.**

**Tests**
- SQL: `supabase/tests/phase5_release.test.sql` (69), `supabase/tests/security_regression.test.sql` (74);
  `run_local_regression.py` runs both (expects 101, 85, 40, 74, 129, 153, 69, 74).
- Dart: `packages/rental_data/test/phase5_release_test.dart`, `release_lifecycle_test.dart` (request to payout),
  `apps/mobile/test/phase5_mobile_test.dart`, `apps/admin_web/test/phase5_admin_test.dart`.
- Device: `apps/mobile/integration_test/app_smoke_test.dart`.

**CI and tools**
- `.github/workflows/release.yml` (new): on tag `v*`, tests, signed and obfuscated APKs (universal and per CPU type,
  symbols kept), admin web zip, checksums, certificate check (refuses the debug key), **draft** GitHub release.
- `deploy-admin.yml`: also on tags, Flutter pinned, version passed, `_headers` checked.
- `db-ci.yml`: new fast job on the runner's PostgreSQL (no Docker) next to the Supabase stack job.
- `backup-db.yml`: three-file Supabase CLI dump (roles, schema, data incl. `auth.users` and `rental_private`) with checks.
- `tools/sql_standalone/` (run every migration and suite on plain PostgreSQL; generate `docs/rpc-reference.md`),
  `tools/release_check.sh`, `tools/create_demo_users.mjs`, `tools/brand/make_icons.py`.
- Seed: `supabase/seed/demo_scenario.sql` (six bookings, one per stage, for the demo); `seed.sql` adds the two keys.

**Docs**: `docs/architecture.md`, `docs/rpc-reference.md` (generated), `docs/api-contract.md` v2.0, the release pack
`docs/release/` (runbook, backup and restore, demo script, rehearsal and recording, test log, limitations and future work,
release notes, user guide, code explanations for all three), evidence `docs/evidence/build-0.8-sql-run.md`; updates to the
state machine (diagram), data model, security, business rules, honesty rules, test plan, start-here, BUILD_LOG and READMEs.

## Files in folders owned by others (tell them in the PR)
- Smaran: `apps/mobile/lib/features/borrower_bookings/presentation/booking_detail_screen.dart` (one link, "Terms you
  accepted"), `apps/mobile/integration_test/`, `docs/test-plan.md`, `docs/release/test-log.md`.
- Srijan: `supabase/**` (migration, two suites, `run_local_regression.py`, seeds, READMEs),
  `packages/rental_data/lib/repositories/supabase/supabase_release_repositories.dart` and the barrel line,
  `docs/data-model.md`, `docs/security.md`, `docs/state-machine.md`, `docs/api-contract.md`.

## Install
1. `git checkout main && git pull && git checkout -b feature/phase5-release`
2. Copy everything inside the zip's `repo/` folder over the repository root (replace when asked). **No file is deleted.**
3. `flutter pub get` (root), then `dart format .` and `dart fix --apply` (trailing commas, const), then `flutter analyze`.
4. Tests: `cd packages/rental_core && flutter test`, `cd packages/rental_data && flutter test`,
   `cd apps/admin_web && flutter test`, `cd apps/mobile && flutter test`.
5. On a phone or emulator: `cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device id>`.
6. Database (local stack): `supabase db reset`, then `python -B supabase/tests/run_local_regression.py fresh`
   (expect 101, 85, 40, 74, 129, 153, 69, 74). Without Docker:
   `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` on a scratch PostgreSQL (725).
7. Commit, push, open the PR. Send me any analyzer or test output that is not green.

## Deploy and release (after merge; full steps in `docs/release/release-runbook.md`)
1. **Dev, then demo project:** `supabase db push`. Expect the notice "Handover code secret moved to Vault." and the Vault
   secret `rental_handover_code_secret` in Project Settings > Vault. Paste the two new lines of `seed.sql` (or set them
   in Release checks).
2. **Demo data:** `node tools/create_demo_users.mjs` (env vars in the runbook), then `demo_seed.sql`, then `demo_scenario.sql`.
3. **Signing key and secrets:** runbook parts 2 and 3 (`ANDROID_KEYSTORE_BASE64` and the three passwords/alias).
4. `bash tools/release_check.sh`, then `git tag -a v1.0.0 -m "Rental 1.0.0 (prototype)" && git push origin v1.0.0`.
5. Check the draft release (`signatures.txt` says `CN=Sapati`), paste `docs/release/release-notes.md`, publish.
6. Admin panel: Release checks with no red line.

## Checked here, and what was not
- SQL: all 33 migrations from scratch on PostgreSQL 16.15 with the committed stand-in and pgTAP shim:
  **725 assertions, 0 failures** (every earlier suite unchanged). `seed.sql`, `demo_seed.sql` and `demo_scenario.sql`
  (twice) applied. `admin_release_status` on the demo data: 8 OK, 3 expected warnings outside Supabase.
- Dart: every file parses (tree-sitter). **Not compiled, analyzed, formatted or run** (no Flutter SDK here): run steps
  3 to 5 and send me anything red.
- Not run: the Supabase Docker stack with real pgTAP, pg_cron, Vault on Supabase, Storage HTTP, the Edge Functions,
  the GitHub workflows, an APK or web build.

## Team checks (no code)
- **Smaran**: run the mobile and admin tests and the integration test on your phone; fill in your rows of
  `docs/release/test-log.md` (including accessibility rows 33 and 34); read `docs/release/code-explanations/smaran.md`
  and correct anything you would explain differently; rehearse your parts of `demo-script.md`.
- **Srijan**: review the migration and `PHASE5_STATUS.md`; run `run_local_regression.py fresh` on the Docker stack and paste
  the output into `docs/evidence/build-0.8-sql-run.md`; check the Vault notice on the dev project; read
  `code-explanations/srijan.md`; rehearse your parts of the demo.
- **All three**: approve contract v2.0; two timed rehearsals; the backup recording; the restore test record in
  `docs/release/backup-and-restore.md`.

## Done when (Phase 5 gate)
CI green (both DB jobs, Flutter CI); `v1.0.0` published with a Sapati-signed APK installed on two phones; admin panel
deployed and showing version 1.0.0+1; Release checks with no red line on the demo project; the test log matrix filled
in; the demo run twice within 15 minutes; the backup video stored; the restore test recorded.

## Decisions for the team (none blocks the build)
- Record Sapati legal's review of the three terms versions when it arrives (Release checks); until then the warning stays
  and is listed in the limitations.
- Custom domain `admin.sapati.com` for the admin panel (Cloudflare Pages > Custom domains), optional.
- Whether to turn e-mail confirmation back on after the demo (needs a custom SMTP sender).
