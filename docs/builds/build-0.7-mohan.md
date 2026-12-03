# Build 0.7, Mohan (Phase 4: automation and hardening, the whole phase)

> **Update 2 (3 December 2026): supervisor approvals and test fixes.** Only the changed files are in the new zip
> (`build-0.7-mohan-update2.zip`); copy them over the first Build 0.7 zip. What changed:
> - **Late-return rule approved** and implemented: migration `20261210010300_phase4_late_fee_approved.sql` (snapshot columns,
>   `rental_private.late_fee`, `settle_booking` applies the fee, late-only returns move to Settle, `get_late_fee_preview`).
>   Fake store, settings help text, error texts, money comments and fixtures notes follow. Two old SQL assertions and two
>   Dart tests that expected `LATE_RULE_NOT_APPROVED` now expect the approved behaviour.
> - **Reminder timing, the 30-day retention and the deletion refusal rules approved**: docs and texts no longer call them
>   placeholders. No code change needed for these.
> - **Test fixes from your run:** `widget_test.dart` no longer looks for "Scheduled checks" (that card is below the 800x600
>   test surface); `phase4_admin_test.dart` and `phase4_mobile_test.dart` hung because they awaited a fake repository directly
>   inside `testWidgets` (its `Future.delayed` never fires under the fake clock): those reads now use `tester.runAsync`.
> - SQL here: 32 migrations, **582 assertions, 0 failures** (phase4 suite now 153).

**One zip this build.** Mohan implements every Phase 4 item from his own machine, including the parts the plan gives to Smaran
(notifications, reviews, analytics, audit log) and Srijan (migrations, jobs, Edge Functions, Supabase repositories, pgTAP). Smaran
and Srijan have **no code to merge**; they review the PR as CODEOWNERS and run the checks in "Team checks" below.
Branch: `feature/phase4`. Label the PR `phase-4` and `contract-change` (it adds RPCs; see `docs/proposals/contract-v1.4-phase4.md`).

## What this build delivers
**Database** (`supabase/migrations/20261210010000` to `010300`, details in `supabase/PHASE4_STATUS.md`)
- Scheduled jobs on pg_cron: request expiry (every 15 minutes), overdue (hourly, now also tells admins), reminders (hourly: return
  tomorrow and today, pickup day, pay now, request expiring), escalation notice (daily 09:00 Kathmandu). Idempotent, logged in
  `rental_private.job_runs`. `admin_run_jobs()` is "Run checks now".
- Notification centre RPCs; reviews (1 to 5 stars, once per person per completed booking); reports with admin decisions (pause a
  listing); favourites; `admin_overview`, `admin_analytics`, `admin_list_audit_log`.
- Account deletion: `request_account_deletion` (soft delete and anonymisation; refused while a booking is in progress, a case is
  open or a payout is due), `profiles -> auth.users` cascade dropped.
- Retention: handover ID and face photos of undisputed bookings deleted `id_photo_retention_days` (new admin setting, seed 30)
  after settlement, through service-role-only functions.

**Edge Functions and CI**: `supabase/functions/delete-user/` (user token, then service role for files and the auth user),
`supabase/functions/purge-identity-photos/` (needs `x-cron-secret`), `_shared/http.ts`, `.github/workflows/retention.yml` (daily).

**Admin web**: new **Overview** (counts that need work, platform size, scheduled checks and "Run checks now") and **Reports**
(decide with a note, optionally pause the listing); **Analytics** and **Audit log** replace their placeholders; **Settlement**
records a payout with an optional screenshot; **Platform settings** has "Keep handover ID photos (days)"; side nav has Reports.
New dependency: `image_picker` (browser file picker).

**Mobile**: notification centre (`/notifications`) and a bell with the live unread count on Explore, Bookings, Listings and
Profile; rating after completion (`/reviews/:bookingId`, from the Borrower booking screen and Renter earnings); ratings on item
details; report a listing or its Renter (item details menu) and the Renter of a booking; saved listings (heart on item details,
`/profile/saved`); delete account (`/profile/delete-account`); an orange offline bar on the tab screens.

**Data layer** (`packages/rental_data`): `phase4/admin_ops.dart`, `phase4/app_ops.dart`; interfaces `NotificationRepository`,
`ReviewRepository`, `ReportRepository`, `FavouriteRepository`, `AccountRepository`, `AdminOverviewRepository`,
`AdminAnalyticsRepository`, `AdminAuditRepository`, `AdminReportRepository`, their fakes and Supabase implementations; nine new
`RentalBackend` factories. `AdminLedgerRepository.markPaid` takes `ImageUpload? proof`. **No frozen model changed.**

**rental_core**: `SettingKeys.idPhotoRetentionDays`; honesty texts `reviewsHonest`, `deletionKeepsRecords`,
`notificationsInApp`, `jobsAutomatic`.

**Tests**: `supabase/tests/phase4_regression.test.sql` (139), `packages/rental_data/test/phase4_test.dart`,
`apps/admin_web/test/phase4_admin_test.dart`, `apps/mobile/test/phase4_mobile_test.dart`; `apps/admin_web/test/widget_test.dart`
now expects the real overview. `run_local_regression.py` runs the Phase 4 suite.

**Docs**: `PHASE4_STATUS.md`, contract v1.4 proposal, business rules, security, data model, state machine (jobs), test plan,
evidence `docs/evidence/build-0.7-sql-run.md`, BUILD_LOG, READMEs (root, both apps, rental_data, supabase, every touched feature).

## Files in folders owned by others (tell them in the PR)
- Smaran: `apps/mobile/lib/features/{notifications,reviews,explore,item_details,borrower_bookings}`, admin `analytics`, `audit_log`.
  In Explore and My bookings only the app bar changed (bell). Item details: app bar (heart, report menu) and the ratings section.
  Booking detail: the rating card for completed bookings and "Report a problem with the Renter".
- Srijan: `supabase/**`, `packages/rental_data/lib/repositories/supabase/*`, `apps/mobile/lib/features/renter_listings` (bell
  only) and `renter_earnings` ("Rate the Borrower" on completed bookings).

## Install
1. `git checkout main && git pull && git checkout -b feature/phase4`
2. Copy everything inside the zip's `repo/` folder over the repository root (replace when asked). No file is deleted.
3. `flutter pub get` (root), then `dart format .` and `dart fix --apply` (trailing commas), then `flutter analyze`.
4. Tests: `cd packages/rental_core && flutter test`, `cd packages/rental_data && flutter test`, `cd apps/admin_web && flutter test`,
   `cd apps/mobile && flutter test`.
5. Database (local stack): `supabase db reset`, then `python -B supabase/tests/run_local_regression.py fresh`
   (expect 101, 85, 40, 74, 129, 153).
6. Commit, push, open the PR. Send me any analyzer or test output that is not green.

## Deploy to the Supabase projects (after merge; Mohan, dev first, then demo)
1. `supabase db push` (or paste the four migrations in order in the SQL editor). On Supabase the first migration creates
   **pg_cron** and the four schedules. Check: Database > Cron shows `rental-expire-requests`, `rental-flag-overdue`,
   `rental-send-reminders`, `rental-escalation-due`; the admin overview says "Runs automatically (pg_cron)".
   If pg_cron is not enabled on the project, enable it under Database > Extensions and run the migration's last `DO` block again.
2. `insert into app_settings(key, value) values ('id_photo_retention_days', '30') on conflict do nothing;` (or set it in
   Platform settings).
3. Edge Functions: `supabase functions deploy delete-user` and `supabase functions deploy purge-identity-photos`;
   `supabase secrets set CRON_SECRET=<random, 16+ characters>`.
4. GitHub: secret `RETENTION_CRON_SECRET` (same value). Run "Retention job" once from the Actions tab: it should answer
   `{"ok":true,"due":0,...}`.
5. Realtime: `notifications` is already in the `supabase_realtime` publication (Phase 0); the bell needs nothing else.

## Checked here, and what was not
- SQL: all 32 migrations from scratch on PostgreSQL 16 with a local stand-in for the Supabase schemas and a pgTAP-compatible
  shim: **582 assertions, 0 failures** (every earlier suite passes; two old late-rule assertions updated). Seed applied without
  errors.
- Dart: Flutter 3.47.3; `dart format --output=none --set-exit-if-changed apps packages` passed (280 files, no changes);
  `flutter analyze` reported **No issues found**; tests passed for `rental_core`, `rental_data`, mobile and admin.
- TypeScript Edge Functions: **not run** (no Deno here). pg_cron, Storage HTTP and Realtime not exercised.

## Team checks (no code)
- **Smaran**: review the notifications, reviews, analytics and audit log screens and the text in
  `notifications/application/notification_text.dart`; run the mobile and admin tests; add the Phase 4 manual checks
  (`docs/test-plan.md`) to the test log.
- **Srijan**: review the four migrations and `PHASE4_STATUS.md`; run `run_local_regression.py fresh` on the Docker stack and paste
  the output into `docs/evidence/build-0.7-sql-run.md`; deploy and test the two Edge Functions on the dev project.
- **All three**: approve contract v1.4 (`docs/proposals/contract-v1.4-phase4.md`).

## Done when (Phase 4 gate)
CI green; on the dev project the four jobs show runs on the overview without anyone pressing the button; two phones receive
reminders and status notifications in the bell; both parties rate a completed booking; a listing report is actioned in Chrome
and the listing leaves Explore; a test account is deleted (signed out, "Deleted user" in Users, KYC files gone); a retention run
is logged.

## Decisions (approved by the supervisor on 3 December 2026)
Reminder timing (12 hours to pay, 6 hours before expiry), the 30-day retention period, the deletion refusal rules (including
`PAYOUT_PENDING`) and the late-return policy (`docs/business-rules.md`, "Late-return rule"). Still team decisions: escalation
stays manual, ratings are final once sent.
