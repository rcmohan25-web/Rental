# Build log

Each build adds one entry. Each member's zip replaces the files it lists.

## Build 0.1, Phase 0 skeleton (Mohan)
- Added: full monorepo folder structure from plan Section 9, Dart workspace, shared lint rules.
- Added: `.github` (CODEOWNERS, PR template, issue templates, 5 workflows).
- Added: `packages/rental_core` (brand theme, shared widgets, formatters, honesty texts), `packages/rental_data` (empty barrels).
- Added: `apps/mobile` and `apps/admin_web` with placeholder screens for every feature, routers, admin shell and side nav.
- Added: README files, setup instructions, bootstrap scripts, `docs/` placeholders.
- Placeholders owned by others: `money.dart`, `terms_checkbox.dart` (Smaran), models and contract (Smaran + Srijan), `supabase/` (Srijan).
- Fixed after first CI run: stray root Flutter files removed, Android Gradle plugin raised to 9.1.1.

## Build 0.2, Phase 0 completion (Mohan)
- Supervisor decisions recorded in `docs/business-rules.md` (minimum fixed deposit, no renter fee, static QR payments, Sapati legal review).
- Added: `SettingKeys` and `PaymentChannel` in `rental_core`, new honesty texts, widget and constant tests.
- Added: Rental branding for the admin web (title, manifest, theme colour) and the Android launch splash (brand navy).
- Added: `assets/payment_qr/` guide for the static eSewa, Khalti and bank QR images.
- Added: branch ruleset file, Dependabot for Actions, `scripts/setup_github.mjs` (labels and Phase 0/1 issues), CI Flutter version in one place.
- Updated: README files, setup guides (`docs/setup/`), `docs/00-START-HERE.md`, `docs/honesty-rules.md`.

## Build 0.3, API contract v1.0 freeze (Mohan)
- Added: `docs/api-contract.md` v1.0 (frozen on merge), updated `docs/business-rules.md` (20% deposit example), `docs/state-machine.md`, `scripts/setup_github.mjs` money issue text.
- Process: changes to the contract or models need a PR labelled `contract-change` and all three approvals.
- Delivered in parallel by the others (already on GitHub): Smaran's `money.dart`, fixtures, models, fakes, Explore and Item details; Srijan's 19 backend migrations and 3 SQL test suites on `srijan/backend` (see `supabase/IMPLEMENTATION_STATUS.md`).

## Build 0.4, Phase 1: identity and listing (three zips, one per member)
Merge order: **Mohan, then Srijan and Smaran** (those two do not depend on each other).

- **Mohan** (`build-0.4-mohan.zip`): auth and sign-up with optional ID step, profile and Verify identity, ID gate helper, bottom navigation, photo selector with compression, admin sign-in and role guard, admin ID verification queue, identity repository interfaces and fakes, `RentalBackend` seam (stub), INTERNET permission. Manifest: `docs/builds/build-0.4-mohan.md`.
- **Srijan** (`build-0.4-srijan.zip`): Supabase implementations of every repository (replaces the `RentalBackend` stub), migrations for the public items view, soft delete, public settings and the minimum deposit, listings repository and the renter listings screens, dev seed, tests, data model and security docs. Manifest: `docs/builds/build-0.4-srijan.md`.
- **Smaran** (`build-0.4-smaran.zip`): minimum deposit in `money.dart`, fixtures, settings and booking models (a `contract-change` PR), Explore and Item details switched to `RentalBackend` with the ID gate, `TermsCheckbox` widget, test plan. Manifest: `docs/builds/build-0.4-smaran.md`.

Phase 1 gate: sign up, submit ID, renter lists an item, borrower sees it.

Next (Build 0.5, Phase 2): request to payment. Booking and payment repositories live, renter inbox with the terms tick, borrower payment screen with QR and proof upload, admin order queue and payment verification, terms manager and platform settings screens, `admin_verify_payment` and the handover code RPCs.

## Build 0.4 � Srijan (27 November 2026)

- Integrated renter listing UI, repository implementations, Supabase migrations, seed data, and regression test files.
- Flutter analysis: passed (no issues).
- Backend Flutter tests: passed (67 tests).
- Supabase migrations: all pending local migrations applied successfully.
- Full mobile widget test suite: renter-listing test appeared to hang; needs further investigation.
- Phase 1 SQL regression suite: not yet executed.
- API contract v1.1: proposal only, pending team review.

## Build 0.5 (Phase 2: request to payment)

| Item | State |
| --- | --- |
| Mohan: admin orders, payments, terms manager, settings screens; shared `FakeBookingStore`; admin repositories and fakes | delivered, not yet compiled in the build environment |
| Smaran: live bookings and My bookings, booking detail, payment screen (QR, proof, borrower terms tick), handover code and contact cards | see build-0.5-smaran.md |
| Srijan: migrations 20261127010000 to 010200, pgTAP phase2 suite (74 assertions), Supabase repositories, renter inbox with terms tick | see build-0.5-srijan.md |

Phase 2 gate: request through `payment_verified` on two phones and Chrome.


## Build 0.6, Phase 3: handover, return and settlement (three zips, one per member)
Merge order: **Mohan first**, then **Smaran** and **Srijan** (those two do not depend on each other; Srijan's `backend.dart` replaces Mohan's interim one, so if both are open, merge Srijan's last).
Most of the build is in Mohan's zip (the admin screens and the whole Phase 3 data seam: interfaces, fakes and the shared fake store for all three actors). Smaran's and Srijan's zips hold only their own parts.

- **Mohan** (`build-0.6-mohan.zip`): admin **Disputes** (queues and the case page: evidence, code state, decisions, code reset), **Settlement and ledger** (settle, record payouts and refunds with a reference), **Users** (search, suspend, reactivate); the Phase 3 data seam (`AdminCase`, `AdminLedger`, `AdminUser`, `BorrowerHandover`, `RenterHandover` repositories and fakes, `ledger_kind.dart`, `FakeBookingStore` with the Phase 3 rules and demo cases, `phase3/` barrels, interim `backend.dart`); honesty texts for legal and claims; settlement rules in `docs/business-rules.md`; READMEs. Manifest: `docs/builds/build-0.6-mohan.md`.
- **Smaran** (`build-0.6-smaran.zip`): Borrower **receipt confirmation** (OK or a problem with a note), **deposit refund card** (held, due, refunded with reference, deduction), next steps for Phase 3, error texts, test plan. Manifest: `docs/builds/build-0.6-smaran.md`.
- **Srijan** (`build-0.6-srijan.zip`): migrations `20261203010000` and `20261203010100` (`record_handover` with counted attempts, `admin_resolve_case`, `admin_mark_ledger_paid`, case, settlement, earnings and users reads), `phase3_regression.test.sql` (129 assertions), Supabase repositories for Phase 3, final `backend.dart`, Renter **handover** (ID check, photos, checklist, code), **return**, **damage report**, **earnings**; inbox and listings links; data model, security, state machine, contract v1.3 proposal, SQL evidence. Manifest: `docs/builds/build-0.6-srijan.md`.

Checked in the build environment: all 28 migrations from scratch on PostgreSQL 16 + pgTAP, 423 assertions, 0 failures. All changed Dart files parse; **no Dart was compiled, analyzed, formatted or run** (no Flutter SDK).

Phase 3 gate: full lifecycle including one damage case (request to payout) on two phones and Chrome.

Next (Build 0.7, Phase 4): pg_cron jobs (request expiry, overdue, reminders, retention), notifications centre, analytics and audit log (Smaran), reviews, account deletion, payout proof upload, overview counts, RLS and storage review, backups, error and offline states.

## Build 0.7, Phase 4: automation and hardening (one zip, Mohan)
Mohan implemented the whole phase from his own machine, including the parts that the plan gives to Smaran (notifications, reviews,
analytics, audit log) and Srijan (migrations, jobs, Edge Functions, Supabase repositories, pgTAP). **No Smaran or Srijan zip this
build**: they review the PR as CODEOWNERS of their folders and run the checks listed in `docs/builds/build-0.7-mohan.md`.

- **Database** (3 migrations `20261210010000` to `010200`): pg_cron jobs (request expiry every 15 minutes, overdue hourly, reminders
  hourly, escalation notice daily) with a job log and `admin_run_jobs`; notification centre RPCs; reviews (1 to 5 stars), reports
  with admin decisions, favourites; `admin_overview`, `admin_analytics`, `admin_list_audit_log`; `request_account_deletion` (soft
  delete, `profiles -> auth.users` cascade dropped); retention of handover ID photos (service-role functions); setting
  `id_photo_retention_days`. Details: `supabase/PHASE4_STATUS.md`.
- **Edge Functions:** `delete-user` and `purge-identity-photos`; workflow `retention.yml` (daily).
- **Admin web:** Overview (counts and scheduled checks), Reports, Analytics, Audit log, payout screenshot in Settlement, retention
  setting in Platform settings.
- **Mobile:** notification centre and bell on every tab, rating after completion (Borrower booking, Renter earnings), item ratings,
  report a listing or a person, saved listings, delete account, offline bar.
- **Data layer:** `phase4/` barrels, 9 interfaces with fakes and Supabase implementations; `markPaid` takes an optional proof.
- **Tests:** `phase4_regression.test.sql` (139), `rental_data/test/phase4_test.dart`, `admin_web/test/phase4_admin_test.dart`,
  `mobile/test/phase4_mobile_test.dart`; `admin_web/test/widget_test.dart` updated for the real overview.

Checked in the build environment: all 31 migrations from scratch on PostgreSQL 16 with a pgTAP-compatible shim, **568 assertions, 0
failures**; every Dart file parses (tree-sitter). **No Dart was compiled, analyzed, formatted or run, and the TypeScript functions
were not run** (no Flutter SDK or Deno here).

Phase 4 gate: jobs run on their own on Supabase, notifications and ratings on two phones, a report actioned in Chrome, an account
deleted, a retention run logged.

Next (Phase 5, release): full test pass on devices, release APK and deployed admin web, documentation and demo rehearsal. Open
decisions: late-fee policy, retention period (Sapati legal), Vault for the handover code secret.

### Build 0.7 update 2 (3 December 2026): supervisor approvals and test fixes (Mohan, changed files only)
- Supervisor approved the late-return policy, the reminder timing, the 30-day retention of handover ID photos and the account
  deletion refusal rules.
- Late fee implemented: migration `20261210010300` (snapshot of multiplier and grace per booking, `rental_private.late_fee` equal
  to `Money.lateDays`/`lateFee`, `settle_booking` applies it, late-only returns in Settle, `get_late_fee_preview`). Fake store,
  texts and docs updated. Old assertions expecting `LATE_RULE_NOT_APPROVED` updated (phase0, phase3 SQL; `phase3_fakes_test`,
  `cases_ledger_users_test`).
- Test fixes from the first run: admin `widget_test` (card below the test surface), `phase4_admin_test` and `phase4_mobile_test`
  (awaited fakes inside `testWidgets` hung; now `tester.runAsync`).
- SQL here: 32 migrations, 582 assertions, 0 failures. Dart parses; not compiled here.

## Build 0.8, Phase 5: release, version 1.0.0 (one zip, Mohan)
Mohan implemented the whole phase from his own machine, including the parts of the plan for Smaran (integration test,
test log, accessibility rows) and Srijan (migration, security tests, seed, contract and data docs). **No Smaran or
Srijan zip this build**: they review the PR as CODEOWNERS and do the team checks in `docs/builds/build-0.8-mohan.md`.

- **Database** (migration `20261217010000_phase5_release.sql`, `supabase/PHASE5_STATUS.md`): handover code secret moved
  into Supabase Vault (same secret, issued codes stay valid; plain table only where Vault does not exist); settings
  `min_app_version` and `service_notice` with `get_app_status()` (the only new anon function); `get_my_terms_acceptances`;
  legal review of terms (`reviewed_*` columns, `admin_record_terms_review`); `admin_release_status` (go-live checklist).
- **Tests:** `phase5_release.test.sql` (69), `security_regression.test.sql` (74: the plan's whole security list as real
  client roles); `tools/sql_standalone/` runs every migration and suite on plain PostgreSQL (725 assertions) and is a
  new fast job in `db-ci.yml`; `rental_data/test/phase5_release_test.dart`, `release_lifecycle_test.dart` (request to
  payout on fakes), `mobile/test/phase5_mobile_test.dart`, `admin_web/test/phase5_admin_test.dart`,
  `mobile/integration_test/app_smoke_test.dart` (on a device).
- **Mobile:** Terms you accepted (list, full text, Share as PDF, Print), About Rental, update-required and service
  notice bars on the tabs, "Terms you accepted" on the Borrower booking, version 1.0.0+1, brand icon and splash,
  release signing from `android/key.properties`. New packages `pdf`, `printing`; dev `integration_test`.
- **Admin web:** Release checks (go-live checklist, record the legal review, minimum version and notice), version in the
  side navigation, brand icons, `_headers`, `robots.txt`, `noindex`.
- **Data layer:** `phase5/release_ops.dart`; `AppStatusRepository`, `TermsHistoryRepository`, `AdminReleaseRepository`
  with fakes and Supabase implementations; three `RentalBackend` factories. No frozen model changed.
- **CI and tools:** `release.yml` (tag `v*`: tests, signed obfuscated APKs, admin zip, checksums, draft release),
  `deploy-admin.yml` on tags with Flutter pinned, `backup-db.yml` with the three-file CLI dump and checks,
  `tools/release_check.sh`, `tools/create_demo_users.mjs`, `tools/brand/make_icons.py`,
  `tools/sql_standalone/rpc_reference.py`; seed `demo_scenario.sql` (six bookings, one per stage).
- **Docs:** `docs/architecture.md` (diagrams), `docs/rpc-reference.md` (generated), API contract v2.0, `docs/release/`
  (runbook, backup and restore, demo script, rehearsal and recording, test log, limitations and future work, release
  notes, user guide, code explanations), updated state machine (diagram), data model, security, business rules, test
  plan, READMEs.

Checked in the build environment: 33 migrations from scratch on PostgreSQL 16 with the committed stand-in and pgTAP shim,
**725 assertions, 0 failures**; seed, demo seed and demo scenario applied (twice). Every Dart file parses (tree-sitter).
**No Dart was compiled, analyzed, formatted or run here** (no Flutter SDK), and no APK or web build was made.

Phase 5 gate (release): CI green; `v1.0.0` draft release with a Sapati-signed APK; admin panel deployed; Release checks
with no red line on the demo project; the test log matrix filled in on two phones and Chrome; two timed rehearsals and
the backup recording; restore test recorded.

### Build 0.8 update 1 (4 December 2026): brand pack applied (Mohan)
Sapati's brand files (launcher icon, logos, splash and landing designs, onboarding illustrations, auth banner, admin
hero and mark, og image, README banner) are in `docs/brand/source/` and applied (`docs/brand/README.md`):
- **Mobile:** launcher icon from `ic_launcher_512` (square, round, adaptive with monochrome layer), native launch screen
  and Android 12+ splash in brand navy with the white R, an **animated splash** drawn in code (halo, the R draws itself
  on, "Rental", "from Sapati"; reduced motion respected), the welcome screen rebuilt on the landing design,
  **How Rental works** (`/onboarding`, three illustrated pages), the auth header banner on Log in and Create account.
- **Admin web:** logo in the side navigation, R tile in the app bar and login card, login hero on wide screens, brand
  icons and favicon, `og:image`, brand loading screen until Flutter starts.
- **Shared:** `RentalMark` (rental_core) draws the R from the brand geometry, animatable.
- **Docs and tools:** README banner, `docs/brand/README.md`, `docs/brand/splash_motion.mp4` and `.gif` (the splash as a
  video for slides and the demo), `tools/brand/make_icons.py` (regenerates everything from the source files),
  `tools/brand/render_splash_video.py`.
- **Tests:** `rental_core/test/rental_mark_test.dart`, `mobile/test/branding_test.dart`; `auth_redirect_test.dart`
  allows `/onboarding`. New asset folders in both pubspecs; no new package.
