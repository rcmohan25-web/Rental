# Backend status, Phase 4 (Build 0.7)

Updated 3 December 2026 (second delivery: late rule approved). Written by Mohan (backend role for Phases 3 and 4). `IMPLEMENTATION_STATUS.md`, `PHASE2_STATUS.md` and
`PHASE3_STATUS.md` stay as records; this file adds Phase 4. Four additive migrations, no earlier file edited.

## 1. `20261210010000_phase4_jobs_and_notifications.sql`
- Setting **`id_photo_retention_days`** (whole days above 0) added to `validate_setting`. Seed value 30 (approved by the supervisor on 3 Dec 2026).
- **`rental_private.job_runs`**: one row per job run (job, start, end, rows changed, error, who triggered it). Pruned after 30 days.
- Job bodies (all idempotent; a reminder goes once per user, booking and event):
  - `expire_requests` (existing body): unanswered requests past `expires_at` become `expired`.
  - `flag_overdue_bookings` (replaced): same rule as Phase 3 (handed_over past end date + grace becomes `disputed` with
    `is_overdue`) **plus** a `booking_overdue` notification to every active admin.
  - `send_reminders` (new): `reminder_return_tomorrow` and `reminder_return_today` (both parties), `reminder_pickup_today`
    (both, payment verified and start date reached), `reminder_pay_now` (Borrower, approved over 12 hours ago),
    `reminder_request_expiring` (Renter, request expires within 6 hours). Dates are Kathmandu dates.
  - `flag_escalation_due` (new): tells each active admin once (`case_escalation_due`) when an overdue disputed booking has
    passed `legal_action_period_days` and is not escalated. **Escalating stays an admin decision with a note.**
- `rental_private.run_job(job)` runs one job inside its own block (a failing job is logged with its error, its changes rolled
  back, and returns -1); `run_all_jobs()` runs the four in order; **`admin_run_jobs()`** (admin, audited as `run_jobs`) is the
  "Run checks now" button.
- **pg_cron**: when the extension is available (Supabase) the migration creates it and schedules four named jobs:
  `rental-expire-requests` every 15 minutes, `rental-flag-overdue` hourly at :05, `rental-send-reminders` hourly at :20,
  `rental-escalation-due` daily at 03:15 UTC (09:00 Kathmandu). Re-running the migration updates the same named jobs.
  Without pg_cron (this build environment) it prints a NOTICE and the admin button does the work.
- Notification centre: `list_my_notifications(limit, before)` (newest first, max 100, with `item_title` and `role`:
  borrower, renter or admin), `mark_notifications_read(ids)` (null = all), `count_unread_notifications()`. Indexes for unread
  rows and for (booking, event).

## 2. `20261210010100_phase4_reviews_reports_favourites.sql`
- **Reviews**: `reviews.rating` (1 to 5), `reviewer_role`, comment optional (1 to 500). `submit_review(booking, rating, comment)`:
  a party of a **completed** booking, about the other party, once (`ALREADY_REVIEWED`); notifies the target (`review_received`).
  Reads: `get_booking_reviews` (parties and admin: `can_review`, `mine`, `theirs`), `get_item_reviews` (Borrower reviews of
  the item's Renter: average, count, newest 20 with **first name only**), `get_user_rating` (average and count, no comments).
  Clients still cannot write the table directly.
- **Reports**: `reports.status` (open, dismissed, actioned), resolution note, resolver, time. Triggers on every insert path:
  no second open report from the same person on the same target (`ALREADY_REPORTED`), and a `report_submitted` notification to
  the admins. `submit_report(item, user, reason)`: exactly one target, reason 5 to 500 characters, not your own listing or
  yourself (`NOT_ALLOWED`), not an admin (`CANNOT_TARGET_ADMIN`), not a deleted listing (`ITEM_UNAVAILABLE`).
  `admin_list_reports(status)` and `admin_resolve_report(report, outcome, note, pause_item)`: note required, `pause_item`
  only for an actioned listing report; audited (`resolve_report`); the reporter gets `report_reviewed`. The reported person
  never sees the report or who sent it.
- **Favourites**: table `favourites` (own rows readable, no direct writes), `toggle_favourite(item)` (saving needs a public
  item, removing always works).

## 3. `20261210010200_phase4_admin_reads_deletion_retention.sql`
- `admin_overview()`: counts that need work (IDs, orders, payments, handovers, returns to settle, disputes, overdue, escalation
  due, locked codes, payouts due and total, open reports), platform size, the last run of each job, and `scheduler`
  (`pg_cron` or `manual`).
- `admin_analytics(days)` (7 to 365): totals (requests, paid bookings, completed, rental value, commission of settled bookings,
  deductions, recorded payouts, request-to-payment percentage), one row per Kathmandu day, bookings by status, by category and
  by area, people and listings, average rating. Money as whole NPR integers.
- `admin_list_audit_log(action, limit, before_id)`: newest first, with actor name, plus every action name for the filter.
- **Account deletion** (contract section 9): the `profiles -> auth.users` cascade is **dropped**; `profiles.deleted_at`.
  `request_account_deletion()` refuses for admins (`CANNOT_TARGET_ADMIN`), an open dispute (`OPEN_CASE_EXISTS`), a booking from
  renter_accepted to returned (`ACTIVE_BOOKINGS_EXIST`) or a payout or refund still due or on hold (`PAYOUT_PENDING`, new code).
  Otherwise: pending requests cancelled (as Borrower) or declined (as Renter, reason `account_deleted`), ID submissions
  deleted, phone, area and payout details erased, pickup addresses deleted, listings soft-deleted, favourites and
  notifications deleted, profile becomes "Deleted user" with status `deleted`; audited. Returns the caller's own KYC paths for
  the `delete-user` Edge Function, which removes the files and the auth user with the service role.
- **Retention**: `handover_records.identity_purged_at`. `service_identity_photos_due(limit)` and
  `service_mark_identity_purged(ids)` run only with the service-role JWT (granted to `service_role` only, and checked inside).
  Due: undisputed bookings (no case opened or escalated, no damage report, no receipt concern, not overdue) settled more than
  `id_photo_retention_days` ago. The `purge-identity-photos` Edge Function deletes the files through the Storage API
  (Supabase does not allow direct deletes from `storage.objects`) and marks the rows; the run is logged in `job_runs`.

## 4. `20261210010300_phase4_late_fee_approved.sql` (supervisor approval, 3 Dec 2026)
- `bookings.late_fee_multiplier` and `bookings.return_grace_hours`: copied from the settings when a booking is created
  (trigger), immutable afterwards (`SNAPSHOT_IMMUTABLE`). Names match the frozen Booking model.
- `rental_private.late_fee(booking)`: deadline = end of the end date in Kathmandu + grace; every started 24 hours after it is
  one late day; fee = half up(days x daily rate x multiplier), at most the deposit; the uncapped excess is reported. Back by
  the end of the end date is never late; a late return without the settings gives `SETTING_UNAVAILABLE` (never guessed).
- `settle_booking`: no more `LATE_RULE_NOT_APPROVED`; a late return is settled with the fee (earning + fee, refund - fee) and
  recorded as a `deduct` decision in `booking_cases` with an explanatory note. Returns `late_days`, `late_fee`,
  `recoverable_amount`.
- `admin_list_cases`: a return whose only flag is `late_return` is in **Settle**, not Disputes.
- `get_late_fee_preview(booking)` (parties, admin): the rule's numbers before settlement.
- Two earlier assertions describe the old behaviour and were updated: `phase0` "late rule not guessed" now expects
  `SETTING_UNAVAILABLE`; `phase3` section C settles the late return with the fee (same number of assertions).

## Tests
`tests/phase4_regression.test.sql`: **153 assertions** (139 plus the six shared late-fee fixtures as late days and fee, the snapshot and its immutability) (privileges of every new function and table, retention setting, every
job including idempotency, notification centre isolation, review rules, report rules and admin decisions, favourites, overview,
analytics and audit reads, every deletion refusal and the anonymisation, the profile surviving the auth user, retention with the
service role). Run here on PostgreSQL 16.15 with a local stand-in for the Supabase `auth`, `storage` and `extensions` schemas
and **all 32 migrations from scratch**: phase0 101, corrections 85, phase1 40, phase2 74, phase3 129, phase4 153 = **582
assertions, 0 failures**. See `docs/evidence/build-0.7-sql-run.md`. `run_local_regression.py` now includes the Phase 4 suite.

**Not run here:** the Supabase Docker stack, pg_cron itself, the Edge Functions (no Deno here), Storage HTTP deletes, Realtime.

## Still open
Vault for the handover code secret, avatars, terms PDF,
push notifications (future work), an admin action to hide a single review.
