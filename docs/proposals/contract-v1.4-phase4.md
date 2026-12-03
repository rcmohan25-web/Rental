# Proposal: API contract v1.4 (Build 0.7, Phase 4)

Open a PR labelled `contract-change` that edits `docs/api-contract.md` as below (all three approvals). Additive: no existing RPC
changes its arguments or results. One existing behaviour is extended (`flag_overdue_bookings` also notifies admins).

## Status changes (PLANNED to IMPLEMENTED)
| RPC | Notes |
| --- | --- |
| `request_account_deletion()` | Returns `{ok, user_id, kyc_paths}`. Errors `NOT_AUTHENTICATED`, `INVALID_STATE` (already deleted), `CANNOT_TARGET_ADMIN`, `OPEN_CASE_EXISTS`, `ACTIVE_BOOKINGS_EXIST`, and new **`PAYOUT_PENDING`** (a ledger row of the user is due or on hold). Called by the `delete-user` Edge Function with the user's token. |
| Section 12 item 9 | Done: `profiles_id_fkey` dropped, `profiles.deleted_at`. |
| Section 12 item 10 | Done: pg_cron schedules (expiry, overdue, reminders, escalation notice) and the retention function. |

## New supplemental RPCs
| RPC | Caller | Returns |
| --- | --- | --- |
| `admin_run_jobs()` | admin | `{expire_requests, flag_overdue, send_reminders, escalation_due}` rows changed per job (-1 = failed); audited `run_jobs` |
| `list_my_notifications(p_limit int = 50, p_before timestamptz?)` | signed in | array of `{id, event, booking_id, item_title, created_at, read_at, role}`; role borrower, renter, admin or null; at most 100 |
| `mark_notifications_read(p_ids uuid[]?)` | signed in | integer changed; null marks all |
| `count_unread_notifications()` | signed in | integer |
| `submit_review(p_booking_id, p_rating int, p_comment text?)` | party of a completed booking | `{id, booking_id, rating, reviewer_role}`; errors `INVALID_VALUE`, `NOT_ALLOWED`, `INVALID_STATE`, `ALREADY_REVIEWED`, `ACCOUNT_RESTRICTED` |
| `get_booking_reviews(p_booking_id)` | parties, admin | `{booking_id, status, can_review, mine?, theirs?}`; a review is `{rating, comment, created_at, reviewer_role}` |
| `get_item_reviews(p_item_id)` | signed in | `{item_id, average, count, reviews: [{rating, comment, created_at, reviewer_first_name}]}` (Borrower reviews, newest 20) |
| `get_user_rating(p_user_id)` | signed in | `{user_id, average, count}` |
| `submit_report(p_item_id?, p_user_id?, p_reason)` | signed in, active | `{id, status}`; errors `INVALID_VALUE`, `REASON_REQUIRED`, `ITEM_UNAVAILABLE`, `NOT_ALLOWED`, `CANNOT_TARGET_ADMIN`, **`ALREADY_REPORTED`** |
| `admin_list_reports(p_status = 'open')` | admin | array of report rows with reporter, item, target person, resolver and `other_open_reports`; status open, dismissed, actioned or all |
| `admin_resolve_report(p_report_id, p_outcome, p_note, p_pause_item = false)` | admin | `{id, status, item_paused}`; errors `INVALID_VALUE`, `NOTE_REQUIRED`, `INVALID_STATE` |
| `toggle_favourite(p_item_id)` | signed in | `{item_id, favourite}`; adding a non-public item `ITEM_UNAVAILABLE` |
| `admin_overview()` | admin | `{counts: {...}, jobs: [{job, started_at, finished_at, changed, error}], scheduler, generated_at}` |
| `admin_analytics(p_days int = 30)` | admin | `{days, from, to, totals, daily[], status_counts, by_category[], by_area[], people}`; days clamped 7 to 365 |
| `admin_list_audit_log(p_action?, p_limit = 100, p_before_id?)` | admin | `{entries: [...], actions: [...]}` |
| `service_identity_photos_due(p_limit = 100)`, `service_mark_identity_purged(p_ids uuid[])` | **service role only** | due pickup records with their two paths; number marked |

## Tables and settings
`reviews.rating`, `reviews.reviewer_role` (comment optional); `reports.status`, `resolution_note`, `resolved_by`, `resolved_at`;
new table `favourites`; `profiles.deleted_at`; `handover_records.identity_purged_at`; private `rental_private.job_runs`.
New setting key **`id_photo_retention_days`** (whole days above 0; not in `get_public_settings`).

## Notification events
Existing `booking_<status>`, `receipt_disagreement`, `return_issue`, `damage_report`, `handover_code_locked`, `payout_paid`,
`refund_paid`, plus `booking_overdue`, `case_escalation_due`, `report_submitted` (admins), `reminder_return_tomorrow`,
`reminder_return_today`, `reminder_pickup_today`, `reminder_pay_now`, `reminder_request_expiring`, `review_received`,
`report_reviewed`. Apps must show a readable fallback for unknown events.

## Edge Functions
`delete-user` (user JWT; `{ok, warnings}` or `{error: CODE}` with status 409) and `purge-identity-photos` (`x-cron-secret`).

## Late-return policy (approved by the supervisor on 3 Dec 2026; removes it from section 13)
- `settle_booking` no longer raises `LATE_RULE_NOT_APPROVED` (the code is retired). Late fee = half up(late days x
  agreed daily rate x `late_fee_multiplier`), capped at the deposit, moved from the refund to the Renter earning; late days =
  every started 24 hours after the end of the end date + `return_grace_hours`. Result adds `late_days`, `late_fee`,
  `recoverable_amount`. A late return is recorded in `booking_cases` as `deduct` with a note.
- `bookings.late_fee_multiplier`, `bookings.return_grace_hours` snapshot columns (immutable), matching the frozen model.
- `admin_list_cases`: a return whose only flag is `late_return` is in `settle`.
- New `get_late_fee_preview(p_booking_id)` (parties, admin): `{late_days, fee, uncapped_fee, multiplier, grace_hours, deadline}`.
- `shared/fixtures/money_cases.json` lateFee cases marked approved; SQL checks them in `phase4_regression.test.sql`.

## Section 13 (deferred) after this change
Vault for the code secret, push notifications, review moderation.

Change log row: `v1.4 | 2026-12-03 | Phase 4: jobs, notification centre, reviews, reports, favourites, admin reads, account deletion, retention; late-return policy approved by the supervisor | pending approvals`.
