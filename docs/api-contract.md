# Rental by Sapati: API contract

**Version 2.16** (30 Dec 2026). This is the only API contract in the repository. Section 14 lists what each version changed;
Appendix A lists every function and is generated from the migrations. `20270112010000_bookings_by_listing.sql` adds only an index.

| | |
| --- | --- |
| Precedence | `docs/business-rules.md` > this contract > the code |
| Matches | the 50 migrations in `supabase/migrations/` (up to `20270113010000_stuck_deliveries.sql`) and `packages/rental_data` |
| Proof | 1,466 SQL assertions in 22 suites, 0 failures (standalone runner); Appendix A is generated from the migrations |

## 0. How this contract changes

- This file and the models in `packages/rental_data/lib/models/` are the shared interface. Dart is written against it; SQL must match it.
- **To change it:** a PR labelled `contract-change`, with a version bump and a change-log row (section 14).
- **Versions:** `2.1.x` wording only; `2.2` additive (new RPC, new optional field); `3.0` breaking (argument, result or error code changes).
- After any migration that adds or changes a function, regenerate Appendix A:
  `python3 -B tools/sql_standalone/run_standalone.py --keep`, then `python3 -B tools/sql_standalone/rpc_reference.py <database>`.
- Where a table in sections 5 to 9 and Appendix A disagree on an argument list, Appendix A is right and the table is fixed.
- Items marked **NOT BUILT** are agreed names that do not exist yet. Never call them.

## 1. Conventions

- **Roles:** UI **Owner** lends the item; UI **Renter** takes it. Database and JSON use `lender_id` and `borrower_id`. One account can act as both. Admins are Sapati staff (`profiles.role = 'admin'`, set only by hand in SQL). An admin with an authenticator app counts as one only in a session that passed the second step (section 5.1).
- **Casing:** SQL and wire JSON `snake_case`; Dart `camelCase`. Only `fromJson`/`toJson` know database names (sections 1.1 and 1.2).
- **Types:** IDs are UUID; timestamps `timestamptz`, ISO-8601 UTC. Booking dates are `YYYY-MM-DD` in **Asia/Kathmandu**, both ends **inclusive**: `days = end - start + 1`.
- **Money is whole NPR.** Rates are stored as fractional `NUMERIC(5,4)` (`0.2000`). Dart converts them to **integer basis points** (2000) and the late multiplier to x100 (150) at the repository boundary only (`Money.bpsFromRate`, `Money.multiplierX100FromFactor`). Never multiply doubles.
- **Formulas (approved):**

```
days               = end_date - start_date + 1
rental_fee         = days x agreed_daily_rate
deposit_amount     = max( round_half_up(declared_value_snapshot x deposit_rate), min_deposit_amount )
commission_amount  = round_half_up(rental_fee x commission_rate)
delivery_fee       = items.delivery_fee (set by the Owner, 0 to 100,000)
lender_earning     = rental_fee - commission_amount + delivery_fee      (Dart: ownerEarning)
borrower_pays      = rental_fee + deposit_amount + delivery_fee         (rental_private.borrower_total)
late_fee           = min( round_half_up(late_days x agreed_daily_rate x late_fee_multiplier), deposit_amount )
```

  `round_half_up` rounds to whole NPR including `.5`; in Dart `(amount * bps + 5000) ~/ 10000`. The Owner pays no fee.
  The Owner delivers and keeps the whole delivery fee (no commission on it, decided 6 Dec 2026). The
  7-argument `rental_private.calculate_money(..., p_delivery_fee)` adds it; the 5- and 6-argument forms are unchanged.
  Negative, fractional, NaN or out-of-range inputs fail with `INVALID_MONEY`. The server computes every amount; a total sent by a client is never trusted.
- **Snapshot:** `create_booking_request` copies `delivery_fee`, `commission_rate`, `deposit_rate`, `min_deposit_amount`, `late_fee_multiplier`, `return_grace_hours`, the agreed daily rate, the declared value, every computed amount and the three active terms versions into the booking. Later changes never alter it (`SNAPSHOT_IMMUTABLE`).
- **Safety:** only RPCs (and scheduled jobs) change status, money, settings, ledger or privileged profile columns. Every RPC is `SECURITY DEFINER` with an empty `search_path`, checks the caller, account status, role and current state first, runs atomically and returns only fields the caller may see. Nothing returns secrets, ID documents, code hashes or another person's private details.
- **Errors:** a failed RPC raises `RAISE EXCEPTION '<CODE>'` (SQLSTATE `P0001`), so the message is the symbolic code of section 11. `supabase_helpers.dart` maps it to `AppException(code)`; each screen has friendly text. Exception: a wrong handover code is **returned**, not raised (section 8).
- **Retry safety:** `create_booking_request`, `submit_payment_proof`, `start_gateway_payment` take an optional `p_idempotency_key uuid`; the same key from the same user returns the first result. `send_booking_message` takes `p_client_id` the same way.
- **Payment honesty:** QR payments (eSewa, Khalti or bank QR to the Sapati account) are checked by an admin; eSewa online payment runs in **TEST MODE: no real money** and verifies the booking through the server's own status check. Payouts and refunds stay manual. Screens show "Manual payment (prototype)" or "Test mode: no real money" (`docs/honesty-rules.md`).
- **Audit:** every admin change (settings, terms, users, KYC, orders, payments, cases, ledger, reports, jobs, terms review) writes `audit_log` with actor, action, target, before and after.

### 1.1 Old role words in the database

People read **Owner** (lends) and **Renter** (takes). The database is older and calls them renter and borrower, so the
stored word `renter` means the **Owner**. These names stay ([ADR-007](adr/ADR-007-owner-and-renter-names.md)):

| In the database or JSON | Means |
| --- | --- |
| `lender_*` columns and keys | Owner |
| `borrower_*` columns, keys and arguments | Renter |
| the value `renter` in `audience`, `role`, `reviewer_role`, `viewer`; the key `renter` in an agreement | Owner |
| the value `borrower` in the same places; the key `borrower` in an agreement | Renter |
| `renter_accepted`, `booking_renter_accepted`, `renter_decide_booking`, `list_renter_inbox`, `renter_standing_terms`, `accept_standing_renter_terms` | accepted by, decided by, inbox of, terms of the Owner |

- Never show such a value. Use the `label` of the Dart enum, `termsTitleFromDb` or `roleWordsFromDb`.
- New tables and fields use `owner_id` and `renter_id`. No new value or function uses a bare `renter` for a role.
- Comments in merged migrations still use the old words.
- `packages/rental_data/test/role_words_test.dart` checks every old value against its meaning.

### 1.2 Dart mapping

| Wire | Dart | Note |
| --- | --- | --- |
| `profiles.display_name` | `Profile.fullName`, `firstName` (first word) | role, status and KYC default to the least privilege |
| `items.daily_rate`, `pickup_area` | `Item.dailyPrice`, `pickupArea` | `declared_value` null reads as 0 |
| `bookings.lender_earning` | `Booking.ownerEarning` | snapshot columns as section 2.2 |
| `ledger_entries.kind = 'lender_earning'` | `LedgerType.ownerEarning` | read with `ledgerTypeFromDb` |
| `app_settings` rows | `AppSettings.fromRows` | a missing required key throws; no silent defaults |
| `terms_documents.content` | `TermsDocument.body` | |
| status text | `BookingStatus.fromWire` | rejects anything outside the 12 values |

Models are hand-written with `equatable` (no `freezed`, no `build_runner`). Types used by one repository live next to its interface; shared ones are in `models/`.

### 1.3 Long lists

No list is cut off silently. A function that returns a long list takes `p_limit` and `p_after`:

1. Ask for one row more than the page shows (`p_limit = 51` for 50 rows). If it comes, there is another page.
2. Every row has a text field `cursor`, its place in the list. Send the `cursor` of the **last row shown** as `p_after` to get
   the following rows. Rows that are added, changed or removed in between neither repeat nor hide others.
3. Never build or read a cursor. One that did not come from the server fails with `INVALID_VALUE`.

- Without these arguments a list answers as before v2.15, so installed apps keep working. `p_limit` is 1 to 500 (notifications: 100).
- `p_newest` turns the order around where a list has it. What an admin works through comes longest waiting first.
- Exceptions: `admin_list_audit_log` continues with `p_before_id`, messages and conversations with `p_before`, and bookings, IDs and
  the Owner's own listings are read as tables.
- In Dart: `ListPage` (`rental_core`) holds a page; `PagedNotifier` in each app loads the next one; `PagedListView` and `MoreRows`
  say how many rows are shown and offer the rest.

## 2. Data model

Full column notes and the ER diagram: `docs/data-model.md`.

### 2.1 Tables

| Table | Purpose and access |
| --- | --- |
| `profiles` | `avatar_path` (bucket `avatars`, through `set_my_avatar`). `display_name`, `role` (`user`/`admin`), `status` (`active`/`suspended`/`deleted`), `kyc_status` (`none`/`pending`/`verified`/`rejected`), `deleted_at`. Not cascaded from `auth.users`. |
| `profile_private` | Owner and admin: `phone`, `area`, `payout_details` (jsonb); `address_text`, `address_lat`, `address_lng`, `address_note` (RPC only); `legal_name` (admin only). |
| `kyc_submissions` | ID and face photo paths, status, reason, reviewer. Admin read only. |
| `items` | Listing: title, description, `daily_rate`, `declared_value`, `pickup_area`, `status` (`draft`/`active`/`paused`), `category`, `condition`, `rules`, `photo_paths` (1 to 5), `deleted_at` (soft delete); `delivery_fee` (owner-writable), `auto_accept` (only `set_auto_accept`). |
| `item_pickup_details` | Old pick-up address (retired from the apps: the Owner delivers). Owner and admin. |
| `booking_delivery` | The Renter's delivery address and map pin per booking. No client access; `get_booking_delivery`, `get_booking_contact`. |
| `renter_standing_terms` | The Owner's standing tick of one owner-terms version (auto-accept). No client access. |
| `payment_intents` | One row per eSewa attempt: `transaction_uuid`, `amount` (snapshot total), `status` (`pending`/`completed`/`failed`/`expired`/`superseded`/`refund_due`), `gateway_ref`. No client access. |
| `booking_messages` | Chat messages of a booking or a conversation: exactly one of `booking_id` and `conversation_id` is set; RLS read for the two parties and admins, in the realtime publication; no direct writes. Contact details of bookings masked before `payment_verified`. |
| `conversations` | One per listing and Renter: `item_id`, `owner_id`, `renter_id`, `marketplace_mode`, `marketplace_config_version`, `last_message_at`, `closed_at`, `closed_reason`. RLS read for the two people and admins; no direct writes. |
| `user_blocks` | `blocker_id`, `blocked_id`. No client access. |
| `peer_terms_acceptances` | Immutable: person, version of the Peer-to-Peer terms, time, app version. No client access. |
| `booking_message_originals` | The unmasked text when masking changed it. Admin only (through `admin_list_message_reports`). |
| `message_reports` | Reported chat messages, status `open`/`dismissed`/`actioned`. No client access. |
| `bookings` | Section 2.2. No client update grant. |
| `marketplace_config` | Exactly one row: `active_mode`, `version`, `updated_at`, `updated_by`. No client access; section 5.6a. |
| `admin_permissions` | `user_id`, `permission` (`marketplace_mode`), `granted_at`. Written in SQL only. No client access. |
| `terms_documents` | `audience` (`general`/`borrower`/`renter`/`privacy`/`peer_to_peer`), text `version`, `content`, `status`, `is_active`, `published_at`, `archived_at`, `reviewed_by`, `reviewed_at`, `review_note`. Published text is immutable. |
| `booking_terms` | The three versions snapshotted on a booking, one row per audience. |
| `terms_acceptances` | Immutable tick record: booking, user, role, terms id, accepted version, server time, `app_version`. |
| `general_terms_acceptances` | The general-terms version accepted with each tick (one row per `terms_acceptances` row, written by a trigger). |
| `device_tokens` | Firebase token per phone (token, user, platform, app version). No client access; RPCs only. At most 10 per user; deleted on account deletion. |
| `notification_preferences` | Push on/off, e-mail on/off, muted event codes. No client access; RPCs only. |
| `notification_deliveries` | Outbox, one row per notification and channel (`push`, `email`): `pending`, `sending`, `sent`, `failed` (3 tries, 2 minutes apart), `skipped`. Rows older than 30 days are removed. |
| `booking_payments` | Proof path, reference, `channel` (`esewa`/`khalti`/`bank`), status (`submitted`/`verified`/`rejected`), amount received, reason, reviewer; `source` (`manual`/`gateway`), `intent_id`. |
| `booking_handover_codes` | Nonce, `code_hash`, `attempts`, `locked_at`, `used_at`, `reset_count`. No client access. |
| `handover_records` | `stage` (`pickup`/`return`), item photos, checklist, Renter face and ID photo paths, `no_issues`, note, `identity_purged_at`. Admin read only. |
| `receipt_confirmations` | Renter receipt and condition note. |
| `damage_reports` | Description, photos, `claimed_amount`, status (`open`/`resolved`/`escalated`), `escalated_at`. |
| `booking_cases` | Admin decision per booking: decision, deduction, recoverable amount, note. Admin read only. |
| `ledger_entries` | `kind` (`lender_earning`/`deposit_refund`), amount, status (`on_hold`/`due`/`paid`), reference, `paid_at`, `proof_path`. |
| `app_settings` | `key`, `value jsonb`; written only by `admin_update_setting`, checked by the `validate_setting` trigger. |
| `notifications` | Recipient-only `event`, `booking_id`, `conversation_id`, `read_at`; in the realtime publication. |
| `reviews` | 1 to 5 `rating`, optional comment (1 to 500), `reviewer_role`; one per person per completed booking; written only through `submit_review`. `hidden_at`, `hidden_by`, `hidden_reason` (admin moderation). |
| `reports` | Item or user target, reason, status (`open`/`dismissed`/`actioned`), resolution note, resolver. |
| `favourites` | Saved listings; own rows readable; written only through `toggle_favourite`. |
| `audit_log` | Append through RPCs; admin read. |
| `idempotency_keys` | Retry keys of `create_booking_request`. No client access. |
| `rental_agreements` | One frozen agreement per booking (`content jsonb`, SHA-256 `fingerprint`, `issued_at`); written on first read from `payment_verified` on, never updated or deleted (`AGREEMENT_IMMUTABLE`); no client access, read through `get_rental_agreement`. |
| `rental_private.*` | Not exposed: `job_runs`, the handover code secret fallback, internal helpers. |

Views: `public_items` (public cards with `lender_first_name`, never the address; adds `delivery_fee`, `auto_accept`; adds `lender_avatar_path`, `lender_id_verified`), `admin_booking_attention`.

### 2.2 `bookings`

Identity and dates: `id`, `item_id`, `lender_id`, `borrower_id`, `start_date`, `end_date`, `rental_days` (generated), `status`.
Snapshot (all set together): `commission_rate`, `deposit_rate`, `min_deposit_amount`, `late_fee_multiplier`, `return_grace_hours`, `agreed_daily_rate`, `declared_value_snapshot`, `rental_fee`, `deposit_amount`, `commission_amount`, `lender_earning`, `snapshot_recorded_at`.
`delivery_fee` (snapshot, immutable), `instant` (auto-accepted), `payment_hold_until`.
Marketplace: `marketplace_mode`, `marketplace_config_version`; set by the server on insert, never changed (`SNAPSHOT_IMMUTABLE`).
Workflow: `expires_at`, `receipt_confirmed_at`, `returned_at`, `decline_reason`, `is_overdue` (flag, not a status), `terms_version_ids` (compatibility only; `booking_terms` is canonical).

**The 12 statuses** (no others): `requested`, `declined`, `expired`, `cancelled`, `renter_accepted`, `awaiting_payment`, `payment_submitted`, `payment_verified`, `handed_over`, `returned`, `completed`, `disputed`.

## 3. Settings and rules

### 3.1 Settings (`app_settings`, admin-set)

| Key | Type | Meaning | Seed (dev and demo) |
| --- | --- | --- | --- |
| `commission_rate` | 0 to 1, 4 dp | Sapati share of the rental fee | **0.1000** (approved, also in the migrations) |
| `deposit_rate` | 0 to 1, 4 dp | Deposit share of the declared value | **0.2000** (approved, also in the migrations) |
| `late_fee_multiplier` | number ≥ 0 | Late fee multiplier | **1.5** (approved, also in the migrations) |
| `min_deposit_amount` | whole NPR ≥ 0, ≤ `min_declared_value` | Minimum deposit for low-value items | 1000 |
| `min_declared_value` | whole NPR ≥ `min_deposit_amount` | Smallest declared value for a listing | 2000 |
| `return_grace_hours` | number ≥ 0 | Grace after the end date | 24 |
| `legal_action_period_days` | number > 0 | Days before a non-return case may be escalated | 14 |
| `request_expiry_hours` | number > 0 | Unanswered request lifetime | 48 |
| `auto_approve_orders` | boolean | Approve automatically when both IDs are verified | true |
| `id_photo_retention_days` | whole days > 0 | Days after an undisputed settlement before handover ID photos are deleted | 30 (approved) |
| `min_app_version` | string `"1.2.3"` | Older apps show "please update" | `"1.0.0"` |
| `service_notice` | string ≤ 280, `""` = none | Banner for every user | `""` |
| `phone_required` | boolean | A saved mobile number is needed to request, accept or publish (`PHONE_REQUIRED`); missing = off; not snapshotted | **true**  |
| `gateway_payments` | boolean | eSewa test-mode payment offered (`GATEWAY_DISABLED` when off); also needed for auto-accept | **true**  |
| `payment_hold_minutes` | whole minutes 5 to 1440 | Time an instant booking waits for its online payment | **30** (approved 5 Dec 2026) |
| `delivery_address_required` | boolean | A delivery address is needed before paying (`ADDRESS_REQUIRED`); missing = off | **true**  |
| `admin_two_step_required` | boolean | Every admin needs the second sign-in step; missing = off. Turning it on needs a session that passed it (`TWO_STEP_REQUIRED`) | not set |
| `complaint_response_days` | whole days 1 to 90 | Deadline of a new complaint; open complaints keep theirs | **15** (draft, a lawyer must confirm it) |
| `prohibited_items_approved` | boolean | Sapati and a lawyer agreed to the prohibited items list; missing = off. `admin_save_prohibited_item` switches it off | not set |
| `company_name`, `company_registration_number`, `company_pan`, `company_listing_number`, `company_address`, `company_contact_person`, `support_email`, `support_phone` | string ≤ 200, one line, `""` = not filled in | Company details for every reader of `get_legal_info`. The e-mail and the phone are checked for their form | not set |

- Migrations seed only the three approved financial values; the rest come from `supabase/seed/seed.sql` or the admin panel. A missing setting makes the dependent RPC fail with `SETTING_UNAVAILABLE`; it never falls back to 0.
- Changes apply to bookings created afterwards. `get_public_settings` returns the booking-related keys only (not retention, version or notice; those come from `get_app_status`).

### 3.2 ID gate

| Moment | Rule |
| --- | --- |
| `kyc_status = none` | `create_booking_request`, publishing a listing and accepting a request fail with `KYC_REQUIRED`. |
| `pending` | Requests and accepts work; the order waits in the admin ID queue; no payment instructions. |
| Both parties `verified` | The order moves to `awaiting_payment` (automatic with `auto_approve_orders`, else `admin_approve_order`). |
| `rejected` | The user sees the reason and may resubmit. |
| No saved phone | With `phone_required` on: a new request (Renter), an accept (Owner) and publishing a listing (Owner) fail with `PHONE_REQUIRED` (triggers on `bookings` and `items`). Drafts, pausing and deleting never need a phone. |

**Phone numbers.** Nepali mobile only: optional `+977`, `00977` or `977`, spaces, dashes and brackets
ignored, then ten digits starting with 96, 97 or 98; stored as the ten digits (`rental_private.normalize_phone`, the same
rule as `NepaliPhone` in `rental_core`). One account per number (partial unique index). A sign-up may send the number
as user metadata `phone` (installed apps up to 1.0.0 do, newer ones ask later); `handle_new_user` keeps it when valid and free, and never blocks the sign-up otherwise.

"Verified" always means checked by an admin. No automatic face matching.

### 3.3 Payments

**QR (manual).** Channels `esewa`, `khalti`, `bank`, each a static QR to the Sapati account. The Renter pays the snapshot total (`rental_private.borrower_total`: fee + deposit + delivery fee), uploads a screenshot and reference, picks the channel and ticks the renter terms. The admin types the amount received; anything but the exact total fails with `AMOUNT_MISMATCH`. A rejected payment returns the booking to `awaiting_payment` with a reason.

**eSewa online, TEST MODE.** `start_gateway_payment` (through the Edge Function `esewa`, which signs the ePay v2 form with the merchant secret) records the renter tick and creates a `payment_intents` row whose amount is the snapshot total. After the eSewa page, the function asks eSewa's status API and calls `service_complete_gateway_payment`: `COMPLETE` with the exact amount moves the booking to `payment_verified` exactly like `admin_verify_payment` (handover code, contact unlocked), with a `booking_payments` row (`source = gateway`). A replay returns `already_completed`; a callback naming another transaction raises `GATEWAY_MISMATCH`; a wrong amount, a closed booking or a second payment becomes `refund_due` (admins notified, refund by hand). An uploaded QR proof is closed when eSewa wins. Instant bookings are paid online only (`ONLINE_PAYMENT_ONLY`). With `delivery_address_required`, both ways need a delivery address (`ADDRESS_REQUIRED`).

### 3.4 Shared money fixtures

`shared/fixtures/money_cases.json` is read by `money_test.dart` and, through `supabase/tests/approved_money_cases.json` and the regression runners, by the SQL suites. Both implementations must match every case, including the late-fee cases and the invalid inputs.

| Case | Days | Daily | Declared | Min deposit | Fee | Deposit | Commission | Earning | Renter pays |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| approved_three_days | 3 | 3,500 | 160,000 | 0 | 10,500 | 32,000 | 1,050 | 9,450 | 42,500 |
| low_value_min_applies | 1 | 100 | 2,000 | 1,000 | 100 | 1,000 | 10 | 90 | 1,100 |
| low_value_min_not_needed | 1 | 100 | 2,000 | 300 | 100 | 400 | 10 | 90 | 500 |
| approved_boundary | 1 | 5 | 5 | 0 | 5 | 1 | 1 | 4 | 6 |

delivery cases (section `delivery` of the fixture file; also in `auto_accept_and_delivery.test.sql`): worked example with a 300 delivery fee gives earning 9,750 and Renter pays 42,800; minimum deposit 1,000 with delivery 150 gives earning 240 and 1,250.

## 4. Booking lifecycle

Diagram: `docs/state-machine.md`. Every change is an RPC or a scheduled job; the app never writes `status`.

| # | From | Trigger | To | Caller and guards |
| --- | --- | --- | --- | --- |
| 1 | new | `create_booking_request` | `requested` | Managed Rental active; Renter; ID submitted; active; item public and not own; dates free (also the open-ended block, section 6); settings and terms present; snapshot taken |
| 2 | `requested` | `renter_decide_booking` (decline) | `declined` | Owner, optional reason |
| 3 | `requested` | job `expire_requests` | `expired` | after `request_expiry_hours` |
| 4 | `requested`, `renter_accepted`, `awaiting_payment` | `cancel_booking` | `cancelled` | Renter |
| 5 | `requested` | `renter_decide_booking` (accept) | `renter_accepted` | Owner ID submitted; owner terms ticked, version equals the snapshot; overlapping pending requests auto-declined (`dates_taken`) |
| 5a | new | `create_booking_request` on an auto-accept listing | `awaiting_payment` (`instant`) | both IDs verified, the Owner's standing tick covers the snapshot owner version, eSewa on; the standing tick is recorded as the owner acceptance; `payment_hold_until` = now + `payment_hold_minutes` |
| 5b | `awaiting_payment` (`instant`) | job `release_payment_holds` | `cancelled` (`payment_hold_expired`) | hold passed and no open eSewa attempt |
| 6 | `renter_accepted` | auto approval or `admin_approve_order` (approve) | `awaiting_payment` | both IDs verified, neither suspended |
| 7 | `renter_accepted` | `admin_approve_order` (decline) | `cancelled` | admin with reason |
| 8 | `awaiting_payment` | `submit_payment_proof` | `payment_submitted` | Renter; terms tick; proof, reference, channel |
| 9 | `payment_submitted` | `admin_verify_payment` (approve) | `payment_verified` | exact amount; both IDs verified; both ticks present; handover code issued; contact unlocked |
| 9a | `awaiting_payment` or `payment_submitted` | `service_complete_gateway_payment` (eSewa `COMPLETE`) | `payment_verified` | exact snapshot total; both IDs verified; both ticks present; handover code issued; a submitted QR proof is closed |
| 10 | `payment_submitted` | `admin_verify_payment` (reject) | `awaiting_payment` | admin with reason |
| 11 | `payment_verified` | `record_handover` | `handed_over` | Owner; evidence first, then the correct unused code |
| 12 | `handed_over` | `confirm_receipt` | stays | Renter OK, or a concern with a note |
| 13 | `handed_over` (or overdue `disputed` without return) | `record_return` | `returned` (stays `disputed`) | Owner; 1 to 5 photos; an issue needs a note |
| 14 | `handed_over` | job `flag_overdue_bookings` | `disputed` + `is_overdue` | after end date + grace without a return; admins notified |
| 15 | `returned` / `disputed` with return | `report_damage` | stays | Owner; one open report at a time |
| 16 | `returned`, or `handed_over` past grace | `admin_resolve_case` (`open_dispute`) | `disputed` | admin with note |
| 17 | `returned` | `settle_booking` | `completed` | admin; no open case; writes two ledger rows; a late return is settled with the late fee; idempotent |
| 18 | `returned` / `disputed` | `admin_resolve_case` (`no_deduction`, `deduct`) | `completed` | admin with note; deduction 1 to the deposit, moved to the Owner earning; excess is `recoverable_amount` |
| 19 | `disputed` | `admin_resolve_case` (`escalate`) | stays, case escalated | after due date + `legal_action_period_days` |

Overdue is a flag and escalated is a timestamp; neither is a status.

## 5. RPCs by area

All RPCs are granted to `authenticated` only, except `get_app_status`, `get_legal_info` and the internal helper `item_is_public` (also `anon`). Exact signatures: Appendix A.

### 5.1 Identity and accounts

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `submit_kyc(p_id_path, p_face_path)` | user | `{submission_id, kyc_status}`; two different own files in `kyc` | `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED`, `EVIDENCE_MISSING`, `INVALID_VALUE` |
| `get_my_kyc_status()` | user | `{kyc_status, reason, submitted_at, reviewed_at}`; never paths | |
| `admin_review_kyc(p_user_id, p_decision, p_reason)` | admin | `{user_id, kyc_status}`; `verified`/`rejected` | `NOT_ADMIN`, `INVALID_VALUE`, `REASON_REQUIRED`, `INVALID_STATE` |
| `admin_set_user_status(p_user_id, p_status, p_reason)` | admin | `{user_id, status}`; `active`/`suspended` | `NOT_ADMIN`, `CANNOT_TARGET_ADMIN`, `REASON_REQUIRED`, `INVALID_STATE`, `INVALID_VALUE` |
| `admin_list_users(p_search?, p_limit = 200, p_after?)` | admin | newest first: `{id, display_name, role, status, kyc_status, created_at, phone, area, open_bookings}[]` | `NOT_ADMIN` |
| `request_account_deletion()` | owner (through the `delete-user` Edge Function) | `{ok, user_id, kyc_paths}`; anonymises ("Deleted user"), erases phone, area, payout details, KYC rows, addresses, favourites, notifications; soft-deletes listings; ends pending requests | `NOT_AUTHENTICATED`, `INVALID_STATE`, `CANNOT_TARGET_ADMIN`, `OPEN_CASE_EXISTS`, `ACTIVE_BOOKINGS_EXIST`, `PAYOUT_PENDING` |

| `set_my_phone(p_phone)` | user | `{phone}` in the ten-digit form | `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED`, `INVALID_PHONE`, `PHONE_TAKEN` |
| `get_my_phone_status()` | user | `{has_phone, required}` | |

Helpers `is_admin()`, `is_active_user()`, `can_rent()`, `item_is_public()`, `item_photo_is_referenced()`, `can_read_handover_item_photo()` are policy helpers, not data reads.

**Second sign-in step.** `is_admin()` is true for an active admin whose session passed the second step (JWT claim `aal` = `aal2`). A session with only a password counts while the admin has no verified authenticator app **and** `admin_two_step_required` is off. Otherwise every admin RPC raises `NOT_ADMIN` and every admin read returns nothing. The factors live in Supabase Auth; the panel uses `TwoStepRepository`.

### 5.2 Listings and catalogue

| RPC or read | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `public_items` view | anyone | public cards with `lender_first_name` | |
| `items` (RLS) | owner | own rows, write through the table with the publish checks | `KYC_REQUIRED`, `INVALID_VALUE` |
| `delete_item(p_item_id)` | owner | `{id, deleted: true}`; soft delete; pending requests declined `item_deleted` | `ACCOUNT_RESTRICTED`, `NOT_ALLOWED`, `ACTIVE_BOOKINGS_EXIST` |
| `get_public_settings()` | signed in | booking-related settings (section 3.1) | |
| `get_blocked_dates(p_item_id)` | signed in | `{ranges: [{start_date, end_date}], blocked_from}`; no user ids | |
| `toggle_favourite(p_item_id)` | signed in | `{item_id, favourite}` | `ITEM_UNAVAILABLE` |

**Prohibited items.** Publishing a listing, or changing the title of a published one, raises `PROHIBITED_ITEM` when the title contains a word of a group that is switched on. Whole words, any case, punctuation ignored; a group's allowed phrases are taken out first ("toy pistol"). Drafts are free, and published listings are not touched by a later change of the list. Only the title is read. Group: `{id, name, examples, words[], allowed[], active}`.

| RPC | Who | Returns | Errors |
| --- | --- | --- | --- |
| `get_prohibited_items()` | signed in | `{approved, items[group]}`, only groups that are on | `NOT_AUTHENTICATED` |
| `admin_list_prohibited_items()` | admin | `{approved, items[group], listings[{id, title, group}]}`: every group, and published listings that match today | `NOT_ADMIN` |
| `admin_save_prohibited_item(p_id, p_name, p_examples, p_words, p_allowed, p_active)` | admin; `p_id` null adds a group | the group with cleaned words. Audited `save_prohibited_item`, takes the approval back | `NOT_ADMIN`, `NOT_FOUND`, `INVALID_VALUE` |

### 5.3 Request to payment

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `create_booking_request(p_item_id, p_start_date, p_end_date, p_idempotency_key?)` | Renter | booking summary with the snapshot | `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED`, `KYC_REQUIRED`, `PHONE_REQUIRED`, `OWN_ITEM`, `ITEM_UNAVAILABLE`, `INVALID_DATES`, `DATES_TAKEN`, `DUPLICATE_REQUEST`, `SETTING_UNAVAILABLE`, `TERMS_UNAVAILABLE`, `INVALID_MONEY`, `ITEM_UNAVAILABLE` also after a block, `MODE_NOT_ACTIVE` (a repeat with the same key still returns the first booking) |
| `renter_decide_booking(p_booking_id, p_accept, p_terms_accepted, p_terms_id?, p_reason?, p_app_version?)` | Owner | `{id, status}` | `NOT_ALLOWED`, `INVALID_STATE`, `KYC_REQUIRED`, `PHONE_REQUIRED`, `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `DATES_TAKEN`, `ITEM_UNAVAILABLE` |
| `list_renter_inbox(p_limit = 100, p_after?, p_statuses?, p_booking_id?)` | Owner | newest first: `{booking, item_title, borrower_first_name}[]`; one status group, or one booking however old | |
| `admin_list_bookings(p_statuses?, p_limit = 200, p_after?, p_newest = false)` | admin | oldest first: `{booking, item_title, lender_name, borrower_name, lender_kyc, borrower_kyc, payment}[]` | `NOT_ADMIN` |
| `admin_approve_order(p_booking_id, p_approve, p_reason?)` | admin | `{id, status}` | `NOT_ADMIN`, `INVALID_STATE`, `KYC_NOT_VERIFIED`, `REASON_REQUIRED` |
| `cancel_booking(p_booking_id, p_reason?)` | Renter | `{id, status}` | `NOT_ALLOWED`, `INVALID_STATE` |
| `get_active_terms(p_audience)` | signed in | `{id, audience, version, content, published_at}` | `TERMS_UNAVAILABLE` |
| `submit_payment_proof(p_booking_id, p_terms_accepted, p_terms_id, p_proof_path, p_reference, p_channel, p_app_version, p_idempotency_key?)` | Renter | `{id, status, payment_id}`; a repeat with the same key returns the first result | `NOT_ALLOWED`, `INVALID_STATE`, `KYC_NOT_VERIFIED`, `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `PROOF_MISSING`, `INVALID_VALUE` (also: key already used for another booking) |
| `admin_verify_payment(p_booking_id, p_approve, p_amount_received, p_reason?)` | admin | `{id, status, payment_status}`; never the code | `NOT_ADMIN`, `INVALID_STATE`, `AMOUNT_MISMATCH`, `KYC_NOT_VERIFIED`, `REASON_REQUIRED` |
| `get_booking_contact(p_booking_id)` | parties, admin | `{first_name, area, unlocked, phone, exact_address, latitude, longitude, delivery_note, legal_name}`; all but name and area null before `payment_verified`. For the Owner `exact_address` is the Renter's delivery address with its pin; `legal_name` is the other party's verified name | `NOT_ALLOWED` |

**eSewa test mode**

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `start_gateway_payment(p_booking_id, p_terms_accepted, p_terms_id, p_app_version, p_idempotency_key?)` | Renter (through the Edge Function `esewa`) | `{intent_id, booking_id, gateway, transaction_uuid, amount, expires_at, test_mode}` | `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED`, `NOT_ALLOWED`, `GATEWAY_DISABLED`, `INVALID_STATE`, `ADDRESS_REQUIRED`, `KYC_NOT_VERIFIED`, `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `INVALID_VALUE` |
| `get_gateway_payment(p_booking_id)` | Renter, admin | newest attempt or null | `NOT_ALLOWED` |
| `admin_list_gateway_payments(p_status?, p_limit = 100, p_after?)` | admin | attempts with item, Renter, booking status (read-only) | `NOT_ADMIN`, `INVALID_VALUE` |

**Auto-accept and delivery**

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `set_my_address(p_address, p_lat, p_lng, p_note?)`, `get_my_address()` | user | `{address, latitude, longitude, note}` or null | `INVALID_VALUE` (pin outside Nepal, text under 5) |
| `set_booking_delivery(p_booking_id, p_address, p_lat, p_lng, p_note?, p_save_as_default = false)` | Renter, until payment | as `get_booking_delivery` | `NOT_ALLOWED`, `INVALID_STATE`, `INVALID_VALUE` |
| `get_booking_delivery(p_booking_id)` | parties, admin | `{booking_id, delivery_fee, has_address, unlocked, address, latitude, longitude, note}`; the Owner gets the address only from `payment_verified` | `NOT_ALLOWED` |
| `accept_standing_renter_terms(p_terms_id, p_app_version)` | Owner | auto-accept status | `TERMS_VERSION_MISMATCH`, `INVALID_VALUE` |
| `get_auto_accept_status()` | Owner | `{terms_id, terms_version, terms_content, terms_accepted, kyc_verified, gateway_on, hold_minutes, items[]}` | |
| `set_auto_accept(p_item_id?, p_enabled)` | Owner; null item = all own listings | `{updated, enabled}` | `NOT_ALLOWED`, `KYC_NOT_VERIFIED`, `TERMS_NOT_ACCEPTED`, `GATEWAY_DISABLED` |

### 5.4 Handover, return and settlement

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `get_handover_photos(p_booking_id)` | parties, admin | `[{stage, recorded_at, paths}]`: the item photos of pickup and return, never face or ID; files read with signed URLs | `NOT_AUTHENTICATED`, `NOT_ALLOWED` |
| `get_handover_code(p_booking_id)` | Renter | `{code}` (six digits), only in `payment_verified` | `NOT_ALLOWED`, `INVALID_STATE`, `CODE_USED`, `CODE_LOCKED`, `CODE_SECRET_MISSING` |
| `get_handover_check(p_booking_id)` | Owner | `{booking_id, item_title, borrower_name, borrower_verified, attempts_left, locked, used}` | `NOT_ALLOWED`, `INVALID_STATE` |
| `record_handover(p_booking_id, p_code, p_item_photo_paths, p_checklist, p_borrower_face_path, p_borrower_id_photo_path)` | Owner | `{id, status, handover_id}`, or **returned** `{id, status, error: CODE_INVALID or CODE_LOCKED, attempts_left}` | raised: `NOT_ALLOWED`, `INVALID_STATE`, `EVIDENCE_MISSING`, `CODE_USED`, `CODE_LOCKED` (already locked) |
| `admin_reset_handover_code(p_booking_id, p_reason)` | admin | `{booking_id, reset_count}` | `NOT_ADMIN`, `INVALID_STATE`, `REASON_REQUIRED` |
| `confirm_receipt(p_booking_id, p_ok, p_note?)` | Renter | `{id, status, receipt_confirmed_at, condition_ok}` | `NOT_ALLOWED`, `INVALID_STATE`, `NOTE_REQUIRED` |
| `record_return(p_booking_id, p_return_photo_paths, p_no_issues, p_note?)` | Owner | `{id, status, returned_at}` | `NOT_ALLOWED`, `INVALID_STATE`, `EVIDENCE_MISSING`, `NOTE_REQUIRED` |
| `report_damage(p_booking_id, p_description, p_photo_paths, p_claimed_amount)` | Owner | `{report_id, status, booking_status}` | `NOT_ALLOWED`, `INVALID_STATE`, `EVIDENCE_MISSING`, `INVALID_VALUE` |
| `get_late_fee_preview(p_booking_id)` | parties, admin | `{late_days, fee, uncapped_fee, multiplier, grace_hours, deadline}` | `NOT_ALLOWED`, `SETTING_UNAVAILABLE` |
| `settle_booking(p_booking_id)` | admin | `{id, status, already_settled, ledger[], late_days, late_fee, recoverable_amount}` | `NOT_ADMIN`, `INVALID_STATE`, `OPEN_CASE_EXISTS`, `PAYMENT_NOT_VERIFIED`, `HANDOVER_MISSING`, `RETURN_EVIDENCE_MISSING`, `TERMS_NOT_ACCEPTED`, `LEDGER_MISMATCH`, `SETTING_UNAVAILABLE` |
| `admin_resolve_case(p_booking_id, p_decision, p_deduction_amount?, p_note)` | admin | `{id, decision, status, deduction_amount?, recoverable_amount?, ledger?, escalated?}` | `NOT_ADMIN`, `INVALID_STATE`, `INVALID_VALUE`, `NOTE_REQUIRED`, `SETTING_UNAVAILABLE`, `PAYMENT_NOT_VERIFIED`, `HANDOVER_MISSING`, `LEDGER_MISMATCH` |
| `admin_list_cases(p_queue, p_limit = 200, p_after?)` | admin | earliest end date first, `closed` newest first. `handover`, `settle`, `disputes`, `closed`; booking rows plus `flags`, `late_days`, `decision`, `deduction_amount`, `recoverable_amount` | `NOT_ADMIN` |
| `admin_get_case(p_booking_id)` | admin | case row plus pickup, return, receipt, damage, case, code state (never the code or hash), ledger, settings | `NOT_ADMIN` |
| `get_booking_settlement(p_booking_id)` | parties, admin | `{status, deposit_amount, lender_earning, decision, deduction_amount, in_dispute, escalated, entries}`; never admin notes | `NOT_ALLOWED` |
| `list_my_earnings(p_limit = 300, p_after?)` | Owner | newest end date first: ledger rows plus `on_hold` rows for unsettled bookings | |
| `get_my_earning_totals()` | Owner | `{on_hold, due, paid}` over all rows | `NOT_AUTHENTICATED` |
| `admin_list_ledger(p_status?, p_limit = 500, p_after?, p_newest = false)` | admin | by payment date, or by creation while unpaid: ledger rows with payee name, phone and payout details | `NOT_ADMIN` |
| `admin_ledger_totals(p_status)` | admin | `{rows, earnings, refunds}` over all rows with that status | `NOT_ADMIN`, `INVALID_VALUE` |
| `admin_mark_ledger_paid(p_ledger_entry_id, p_reference, p_proof_path?)` | admin | `{id, status, paid_at}`; payee notified | `NOT_ADMIN`, `INVALID_STATE`, `REASON_REQUIRED`, `PROOF_MISSING` |

A 0 NPR ledger row is written as `paid` with reference `NOTHING_DUE`.

### 5.5 Engagement

**Trust and chat**

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `set_my_avatar(p_path?)` | user; own file in `avatars` or null | `{avatar_path}` | `EVIDENCE_MISSING` |
| `get_user_trust(p_user_id)` | signed in | `{first_name, avatar_path, id_verified, phone_added, rating, rating_count, completed_rentals, member_since, badges[], legal_name (self and admin only)}` | `NOT_FOUND` |
| `admin_set_legal_name(p_user_id, p_legal_name?)` | admin, audited | `{user_id, legal_name}` | `NOT_ADMIN`, `INVALID_VALUE`, `NOT_FOUND` |
| `admin_list_reviews(p_hidden_only = false, p_limit = 100, p_after?)`, `admin_hide_review(p_review_id, p_hidden, p_reason?)` | admin, audited | reviews / `{id, hidden}` | `NOT_ADMIN`, `REASON_REQUIRED`, `INVALID_STATE`, `NOT_FOUND` |
| `send_booking_message(p_booking_id, p_body, p_client_id?)` | parties; open from the request on, closed when declined, expired or cancelled | the message; masked before `payment_verified` | `NOT_ALLOWED`, `INVALID_STATE`, `INVALID_VALUE`, `RATE_LIMITED` (20 a minute) |
| `list_booking_messages(p_booking_id, p_before?, p_limit = 50)` | parties, admin | `{messages[], can_send, masking}` | `NOT_ALLOWED` |
| `mark_booking_messages_read(p_booking_id)`, `count_unread_messages()` | parties / signed in | count / `{total, by_booking, conversations_total, by_conversation}`; `total` counts bookings only, because an installed app cannot open a conversation | `NOT_ALLOWED` |
| `report_booking_message(p_message_id, p_reason)` (also conversations) | the other party | `{id, status}` | `NOT_ALLOWED`, `REASON_REQUIRED`, `ALREADY_REPORTED` |
| `admin_list_message_reports(p_status = 'open', p_limit = 200, p_after?, p_newest = true)`, `admin_resolve_message_report(p_report_id, p_outcome, p_note, p_hide_message = false)` | admin, audited | reports with the original text, `booking_id` or `conversation_id` / `{id, status, message_hidden}` | `NOT_ADMIN`, `INVALID_VALUE`, `NOTE_REQUIRED`, `INVALID_STATE` |

Masking (`rental_private.mask_contact`): e-mail addresses, links (http, www, common domains) and numbers of 9 or more digits become `[email hidden]`, `[link hidden]`, `[number hidden]`; dates, prices and times stay. One `chat_message` notification (push) per unread conversation. Hidden reviews leave every average.

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `list_my_notifications(p_limit = 50, p_before?, p_after?)` | signed in | `{id, event, booking_id, conversation_id, item_title, created_at, read_at, role}[]` (≤ 100) | |
| `mark_notifications_read(p_ids?)` | signed in | integer; null marks all | |
| `count_unread_notifications()` | signed in | integer | |
| `register_device_token(p_token, p_platform = 'android', p_app_version?)` | signed in, active | `{registered}`; a token moves to the user signed in on that phone | `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED`, `INVALID_VALUE` |
| `remove_device_token(p_token)` | signed in | `{removed}`; another user's token is left alone | `NOT_AUTHENTICATED` |
| `get_my_notification_preferences()` | signed in | `{push_enabled, email_enabled, muted_events[], events[], email_events[]}` (defaults: on, on, none) | `NOT_AUTHENTICATED` |
| `set_my_notification_preferences(p_push_enabled?, p_email_enabled?, p_muted_events?)` | signed in | as above; null keeps the saved value | `NOT_AUTHENTICATED`, `INVALID_VALUE` (unknown event) |
| `submit_review(p_booking_id, p_rating, p_comment?)` | party of a completed booking | `{id, booking_id, rating, reviewer_role}` | `INVALID_VALUE`, `NOT_ALLOWED`, `INVALID_STATE`, `ALREADY_REVIEWED`, `ACCOUNT_RESTRICTED` |
| `get_booking_reviews(p_booking_id)` | parties, admin | `{booking_id, status, can_review, mine?, theirs?}` | `NOT_ALLOWED` |
| `get_item_reviews(p_item_id)` | signed in | `{item_id, average, count, reviews[]}` (newest 20, first names only) | |
| `get_user_rating(p_user_id)` | signed in | `{user_id, average, count}` | |
| `submit_report(p_item_id?, p_user_id?, p_reason)` | signed in, active | `{id, status}`; exactly one target | `INVALID_VALUE`, `REASON_REQUIRED`, `ITEM_UNAVAILABLE`, `NOT_ALLOWED`, `CANNOT_TARGET_ADMIN`, `ALREADY_REPORTED` |
| `admin_list_reports(p_status = 'open', p_limit = 500, p_after?, p_newest = true)` | admin | report rows with reporter, target, resolver, `other_open_reports` | `NOT_ADMIN` |
| `admin_resolve_report(p_report_id, p_outcome, p_note, p_pause_item = false)` | admin | `{id, status, item_paused}` | `NOT_ADMIN`, `INVALID_VALUE`, `NOTE_REQUIRED`, `INVALID_STATE` |

**Complaints** always get a number, a deadline and an answer; reports do not. JSON of a complaint: `{id, number, booking_id, item_title, category, description, status, created_at, due_at, answer, closed_at}`. Categories: `payment`, `item`, `person`, `account`, `privacy`, `other`. Statuses: `received` → `in_review` → `resolved` or `rejected` (review may be skipped; closed is final).

| RPC | Who | Returns | Errors |
| --- | --- | --- | --- |
| `submit_complaint(p_category, p_description, p_booking_id?)` | signed in, **suspended too**; with a booking only its parties | the complaint; the same open text again returns the first one | `INVALID_VALUE`, `NOT_ALLOWED`, `RATE_LIMITED` (5 open) |
| `list_my_complaints()` | signed in, suspended too | own complaints, newest first | `NOT_AUTHENTICATED` |
| `admin_list_complaints(p_open = true, p_limit = 200, p_after?)` | admin | open: nearest deadline first; closed: newest first. Adds `user_id`, `user_name`, `user_status`, `closed_by_name` | `NOT_ADMIN` |
| `admin_update_complaint(p_complaint_id, p_status, p_answer?)` | admin | the complaint. `in_review` takes no answer, `resolved` and `rejected` need one (5 to 2000). Audited `update_complaint` | `NOT_ADMIN`, `NOT_FOUND`, `INVALID_STATE`, `NOTE_REQUIRED`, `INVALID_VALUE` |

**Push and e-mail.** A new `notifications` row queues a push (user has a phone, push on, event not muted)
and, for `booking_renter_accepted`, `booking_payment_verified`, `booking_completed`, `complaint_received` and
`complaint_answered`, an e-mail (e-mail on, event not muted). The bell is never filtered.

Notification events (also `gateway_refund_due`, `chat_message`, `conversation_message`, `message_reported`, `review_hidden`): `booking_<status>`, `receipt_disagreement`, `return_issue`, `damage_report`, `handover_code_locked`, `payout_paid`, `refund_paid`, `booking_overdue`, `case_escalation_due`, `report_submitted`, `report_reviewed`, `complaint_received`, `complaint_in_review`, `complaint_answered`, `complaint_submitted` (admins), `review_received`, `reminder_return_tomorrow`, `reminder_return_today`, `reminder_pickup_today`, `reminder_pay_now`, `reminder_request_expiring`. Apps show a readable fallback for unknown events.

### 5.5a Rental agreement

| RPC | Who | Returns | Errors |
| --- | --- | --- | --- |
| `get_rental_agreement(p_booking_id)` | Renter, Owner, admin; from `payment_verified` on | `{agreement_number, booking_id, item{title, category, condition, declared_value}, start_date, end_date, rental_days, money{daily_rate, rental_fee, deposit_amount, delivery_fee, commission_amount, lender_earning, borrower_total, late_fee_multiplier, return_grace_hours, currency}, borrower{name, legal_name, legal_name_verified, phone, id_verified}, renter{...}, delivery{address, latitude, longitude, note}?, terms[{role, title, version, accepted_at, app_version}], company, notes[], fingerprint, issued_at, status, viewer}`. Frozen on the first call; an admin who is not a party is audited (`print_agreement`). | `NOT_AUTHENTICATED`, `NOT_ALLOWED`, `AGREEMENT_NOT_READY` |
| `verify_rental_agreement(p_booking_id, p_fingerprint)` | parties, admin | `{matches, issued_at}` (case and surrounding spaces ignored) | `NOT_ALLOWED`, `AGREEMENT_NOT_READY` |

The PDF (both names, booking, money, accepted terms, signature lines for both parties, fingerprint on every page) is
drawn by `buildAgreementPdf` in `packages/rental_data/lib/documents/agreement_pdf.dart` for the mobile app and the
admin panel. Signing is optional; the accepted terms apply either way.

### 5.6 Admin operations and release

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `admin_update_setting(p_key, p_value)` | admin | `{key, previous_value, value}` | `NOT_ADMIN`, `INVALID_KEY`, `INVALID_VALUE` |
| `admin_publish_terms(p_audience, p_body)` | admin | `{id, version, audience}`; archives the previous version | `NOT_ADMIN`, `INVALID_VALUE` |
| `admin_record_terms_review(p_terms_id, p_note)` | admin | `{id, audience, version, reviewed}` | `NOT_ADMIN`, `NOTE_REQUIRED`, `INVALID_VALUE`, `NOT_FOUND`, `INVALID_STATE` |
| `admin_overview()` | admin | `{counts, jobs[], scheduler (pg_cron or manual), generated_at}` | `NOT_ADMIN` |
| `admin_analytics(p_days = 30)` | admin | `{days, from, to, totals, daily[], status_counts, by_category[], by_area[], people}`; 7 to 365 days | `NOT_ADMIN` |
| `admin_list_audit_log(p_action?, p_limit = 100, p_before_id?)` | admin | `{entries[], actions[]}` | `NOT_ADMIN` |
| `admin_run_jobs()` | admin | rows changed per job (-1 = failed); audited `run_jobs` | `NOT_ADMIN` |
| `admin_release_status()` | admin | `{generated_at, checks[{key, label, level, detail}], terms[], app}`; checks `settings`, `terms_active`, `terms_reviewed`, `privacy_policy`, `company_details`, `prohibited_items`, `marketplace_mode`, `peer_terms`, `admins`, `admin_two_step`, `buckets`, `rls`, `definer_path`, `anon_surface`, `jobs`, `code_secret`, `app_version` | `NOT_ADMIN` |
| `get_app_status()` | anyone, also signed out | `{min_app_version, service_notice}` | |
| `get_legal_info()` | anyone, also signed out | `{company{<each company key>: text or null}, privacy{version, content, published_at, reviewed} or null}` | |
| `get_my_terms_acceptances(p_booking_id?)` | signed in | own acceptances with the full accepted text, item and dates | `NOT_AUTHENTICATED`, `NOT_ALLOWED` |
| `admin_delivery_status()` | admin | `{pg_net, vault_configured, stuck, devices, last_24h{<channel>_<status>: n}, last_errors[]}` | `NOT_ALLOWED` |

### 5.6a Marketplace mode

One mode is active for the whole marketplace: `managed_rental` or `peer_to_peer`. It decides only what may **begin**.
Every booking stores the mode and configuration version it began with, and no function for a running booking reads the
active mode.

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `get_marketplace_config()` | signed in | `{active_mode, version}` | `NOT_AUTHENTICATED` |
| `admin_get_marketplace_config()` | admin | `{active_mode, version, updated_at, updated_by_name, can_change, peer_terms_published, open_managed_bookings, history[{at, by_name, from_mode, to_mode, version, reason}]}`; the last 50 switches, newest first | `NOT_ADMIN` |
| `admin_set_marketplace_mode(p_mode, p_expected_version, p_reason)` | admin with the permission `marketplace_mode` | `{active_mode, version, updated_at}`; audited `set_marketplace_mode` | `NOT_ADMIN`, `PERMISSION_REQUIRED`, `INVALID_VALUE` (unknown mode, reason over 500), `REASON_REQUIRED`, `STALE_VERSION`, `INVALID_STATE` (already active), `TERMS_UNAVAILABLE` (no published Peer-to-Peer terms) |

- **One at a time.** A switch takes the advisory lock 624003 alone; a new request shares it. A request is therefore handled
  completely under one mode, and of two admins with the same version exactly one succeeds.
- **Permission.** A row in `admin_permissions`, written in SQL only. Existing admins got it with the migration; new admins do not.
- **Apps older than 1.1.0** have no Peer-to-Peer screens. Raise the minimum app version before the first switch.

### 5.6b Peer-to-Peer conversations

A Renter writes to the Owner of a listing. The two arrange everything themselves: a conversation never creates a booking, a
payment or a ledger entry, and nothing is masked. Messages share the table, reports and moderation of the booking chat.

| RPC | Caller | Returns | Errors |
| --- | --- | --- | --- |
| `get_peer_terms()` | signed in | `{terms{id, audience, version, content, published_at}, accepted}` | `TERMS_UNAVAILABLE` |
| `start_conversation(p_item_id, p_body, p_terms_id?, p_app_version?, p_client_id?)` | Renter | `{conversation_id, message}`; continues the conversation when there is one for this listing | `MODE_NOT_ACTIVE`, `ACCOUNT_RESTRICTED`, `KYC_REQUIRED`, `PHONE_REQUIRED`, `OWN_ITEM`, `ITEM_UNAVAILABLE`, `USER_BLOCKED`, `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `TERMS_UNAVAILABLE`, `INVALID_VALUE`, `RATE_LIMITED` |
| `send_conversation_message(p_conversation_id, p_body, p_client_id?, p_terms_id?, p_app_version?)` | the two people | the message | `NOT_ALLOWED`, `ACCOUNT_RESTRICTED`, `INVALID_STATE` (closed), `USER_BLOCKED`, the three terms codes, `INVALID_VALUE`, `RATE_LIMITED` |
| `list_my_conversations(p_before?, p_limit = 30)` | signed in | `{id, item_id, item_title, item_photo_path, i_am_owner, other_user_id, other_first_name, last_message, last_message_at, unread, closed}[]`, newest first; `p_before` is the last `last_message_at` shown | |
| `list_conversation_messages(p_conversation_id, p_before?, p_limit = 50)` | the two people, admin | `{conversation_id, item_id, item_title, i_am_owner, other_user_id, other_first_name, messages[], masking (false), closed, blocked_by_me, terms_needed, can_send}` | `NOT_ALLOWED` |
| `mark_conversation_read(p_conversation_id)` | the two people | count | `NOT_ALLOWED` |
| `set_user_block(p_user_id, p_blocked)` | signed in | `{blocked}` | `INVALID_VALUE` (yourself), `NOT_ALLOWED` (an admin, or no conversation or booking with this person) |
| `list_my_blocks()` | signed in | `{user_id, first_name, blocked_at}[]` | |

- **Mode.** Only a new conversation needs Peer-to-Peer to be active. An open one continues after a switch back.
- **Terms.** Each person accepts each published version once, with their first message under it: `p_terms_id` is the version
  on the screen. Leave both terms arguments out when `accepted` is true or `terms_needed` is false.
- **Limits.** 10 new conversations in 24 hours and 20 messages a minute per person, over all conversations.
- **Block.** Works both ways for Peer-to-Peer messages (`USER_BLOCKED` for both) and for new booking requests
  (`ITEM_UNAVAILABLE`). The chat of a running booking stays open.
- **Closed** when one of the two deletes the account. A paused or deleted listing does not close it.

### 5.7 Service role only

`service_identity_photos_due(p_limit = 100)` and `service_mark_identity_purged(p_handover_ids)` are granted to `service_role` only and are called by the `purge-identity-photos` Edge Function. `check_evidence_paths` is an internal helper.

`service_gateway_intent(p_intent_id)` and `service_complete_gateway_payment(p_intent_id, p_transaction_uuid, p_gateway_status, p_total_amount, p_gateway_ref?)` (returns `completed`, `already_completed`, `pending`, `failed` or `refund_due`; raises only `NOT_FOUND`, `GATEWAY_MISMATCH`, `INVALID_VALUE`). `service_ops_status()` and `service_bucket_objects(p_bucket, p_after?, p_limit = 500)`. Jobs `expire_payment_intents` and `release_payment_holds` (every 5 minutes, also in "Run checks now").

`service_claim_deliveries(p_limit = 50)` (marks rows `sending`, returns event, role, item title, display name,
tokens for push or the e-mail address for e-mail) and `service_finish_deliveries(p_results)` (`[{id, ok, error?,
skipped?, invalid_tokens?}]`; invalid tokens are deleted) are called by `deliver-notifications`. pg_cron job
`rental-deliver-notifications` runs `rental_private.run_notification_delivery()` every minute; it calls the function
through pg_net with the Vault secrets `rental_functions_url` and `rental_cron_secret`.

### 5.8 Edge Functions

| Function | Auth | Result |
| --- | --- | --- |
| `delete-user` | the user's own JWT | `200 {ok, warnings}` or `409 {error: CODE}` with the code from `request_account_deletion`; also removes the avatar files |
| `esewa` | the user's JWT | `start`: intent and signed ePay fields; `verify`: `{intent_id, booking_id, result, booking_status, error?}`; `400 GATEWAY_MISMATCH` for a forged callback (secrets `ESEWA_*`, test merchant by default) |
| `ops-check` | anon key plus `x-cron-secret` | `service_ops_status()`: release checks, alerts and a level `ok`/`warn`/`fail` |
| `backup-manifest` | anon key plus `x-cron-secret` | 15-minute links to the files of `kyc`, `handover`, `payment-proof`, 500 per call |
| `purge-identity-photos` | anon key plus `x-cron-secret` (GitHub secret `RETENTION_CRON_SECRET`) | `{ok, due, purged, ...}` |
| `deliver-notifications` | `x-cron-secret` only (`verify_jwt = false`); secrets `FCM_SERVICE_ACCOUNT`, `GMAIL_USER`, `GMAIL_APP_PASSWORD`, `MAIL_FROM_NAME` | `{ok, claimed, sent, failed, skipped}` |

## 6. Availability

- `prevent_double_booking` (GiST exclusion) blocks overlapping ranges of one item in `renter_accepted` through `returned` and `disputed`. `requested`, `declined`, `expired`, `cancelled` and `completed` do not block.
- The first accept wins and auto-declines overlapping pending requests (`dates_taken`); a concurrent loser sees `INVALID_STATE`.
- **Open-ended block:** while an item has an overdue `handed_over` or any `disputed` booking it is unavailable from today on (`create_booking_request` and `get_blocked_dates`).
- Pausing blocks new requests only. Deleting is soft and refused while an accepted-or-later booking exists.

## 7. Terms

- Three audiences, exactly one active published version each; publishing archives the previous one; published text is immutable.
- **Privacy policy:** the audience `privacy`. Published, versioned and reviewed like the terms, but never ticked and never part of a booking. The app calls it a draft until its review is recorded (`get_legal_info`, `reviewed`).
- `create_booking_request` snapshots the three versions in `booking_terms`.
- **Owner tick** inside `renter_decide_booking` (accept); **Renter tick** inside `submit_payment_proof`. Each writes one immutable `terms_acceptances` row with the role version, server time and app version. A false flag or a version other than the snapshot is refused.
- **General terms.** Every `terms_acceptances` row also writes one `general_terms_acceptances` row (trigger) with the general version of the same booking snapshot, the same time and app version, and the source acceptance id. It is a separate table so the role foreign key of `terms_acceptances` stays exact. Users read their own rows; admins read all; nobody writes them. Bookings ticked before Build 1.1 have no general row (no backfill).
- A tick is a recorded acceptance, not a certified e-signature. Sapati legal's review is recorded with `admin_record_terms_review`; users still see "Prototype terms, not legal advice".
- **Peer-to-Peer terms:** the audience `peer_to_peer`. Published, versioned and reviewed like the others, never part of a booking. The mode cannot be switched to Peer-to-Peer before they are published.

## 8. Handover code

- Issued when the admin verifies the payment. Six digits derived as `HMAC-SHA256(secret, booking_id || nonce)` mod 1,000,000; only a verifier hash is stored.
- The secret is read only through `rental_private.handover_secret()`: Supabase Vault (`rental_handover_code_secret`) first, the private table only where Vault does not exist. Migrations `20261217010000` and `20261217020000` move it; issued codes stay valid.
- `get_handover_code`: Renter only. Admins have no way to read a code.
- `record_handover` checks the evidence first, then the code in constant time. A wrong code is counted and **returned** (so the counter survives); the fifth locks the code and notifies the admins. Success marks it used.
- `admin_reset_handover_code` rotates the nonce, clears attempts and the lock, and is audited.

## 9. Account deletion and retention

- `profiles` is not cascaded from `auth.users`; deleting the auth user keeps the anonymised profile so bookings, ledger and audit rows stay valid.
- `request_account_deletion` refusals: admin, open case, a booking from `renter_accepted` to `returned`, a payout or refund due or on hold.
- Handover ID and face photos of undisputed bookings are deleted `id_photo_retention_days` after settlement by `purge-identity-photos` (daily `retention.yml`). Disputed evidence is kept.

## 10. Storage and privacy

| Bucket | Visibility | Rule |
| --- | --- | --- |
| `avatars` | public read | `<user_id>/<file>`, owner uploads and deletes, 2 MiB; set with `set_my_avatar`; removed on account deletion |
| `item-photos` | public read | `<user_id>/<file>`; owner writes; referenced photos cannot be replaced or deleted |
| `kyc` | private | `<user_id>/<file>`; owner uploads; admin reads |
| `handover` | private | `<renter_id>/<booking_id>/<file>` (damage photos too); admin reads; the item photos recorded in `handover_records` (pickup and return) are also readable by the two parties; face and ID photos stay admin-only |
| `payment-proof` | private | `<borrower_id>/<booking_id>/<file>`, payout screenshots `<admin_id>/payouts/<file>`; uploader and admin read; never the Owner |

JPEG, PNG and WebP only, under 5 MiB. Private files are served by short-lived signed URLs; the app strips location data before upload. Phone and exact address are server-gated until `payment_verified`. The apps hold only the anon key.

## 11. Error codes

| Code | Meaning |
| --- | --- |
| `NOT_AUTHENTICATED`, `ACCOUNT_RESTRICTED` | not signed in / suspended or deleted |
| `NOT_ALLOWED`, `NOT_ADMIN`, `CANNOT_TARGET_ADMIN`, `NOT_FOUND` | not a party / not an admin / admin target / no such row |
| `KYC_REQUIRED`, `KYC_NOT_VERIFIED` | no ID submitted / not both verified |
| `PHONE_REQUIRED`, `INVALID_PHONE`, `PHONE_TAKEN` | no saved mobile number / not a Nepali mobile number / used by another account |
| `PROHIBITED_ITEM` | the title is on the prohibited items list |
| `INVALID_STATE`, `ITEM_UNAVAILABLE`, `OWN_ITEM` | wrong status / not bookable / own item |
| `INVALID_DATES`, `DATES_TAKEN`, `DUPLICATE_REQUEST` | bad range / reserved / identical live request |
| `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `TERMS_UNAVAILABLE` | no tick / not the snapshot / no published terms |
| `PROOF_MISSING`, `AMOUNT_MISMATCH` | no proof file / amount differs from the snapshot |
| `CODE_INVALID`, `CODE_LOCKED`, `CODE_USED`, `CODE_SECRET_MISSING` | handover code problems |
| `EVIDENCE_MISSING`, `NOTE_REQUIRED`, `REASON_REQUIRED` | required files or text missing |
| `OPEN_CASE_EXISTS`, `ACTIVE_BOOKINGS_EXIST`, `PAYOUT_PENDING` | settlement, deletion or delete-item blocked |
| `ALREADY_REVIEWED`, `ALREADY_REPORTED` | duplicate review or open report |
| `INVALID_KEY`, `INVALID_VALUE`, `INVALID_MONEY`, `SETTING_UNAVAILABLE` | bad setting, input or money / setting missing |
| `GATEWAY_DISABLED`, `GATEWAY_MISMATCH`, `ONLINE_PAYMENT_ONLY` | eSewa off / callback for another transaction / instant booking paid by QR |
| `ADDRESS_REQUIRED` | no delivery address before paying |
| `RATE_LIMITED` | more than 20 chat messages a minute / 5 complaints open already |
| `AGREEMENT_NOT_READY` | no rental agreement before `payment_verified` |
| `TWO_STEP_REQUIRED` | an admin without the second step tried to require it |
| `MODE_NOT_ACTIVE` | this kind of interaction cannot begin in the active marketplace mode; read the mode again |
| `STALE_VERSION` | someone else switched the mode first; read again |
| `USER_BLOCKED` | one of the two blocked the other; it does not say who |
| `PERMISSION_REQUIRED` | an admin without the needed permission |
| `CONTACT_LOCKED` | reserved, not raised |

Integrity codes (generic message in the app, code logged): `INVALID_SNAPSHOT`, `SNAPSHOT_REQUIRED`, `SNAPSHOT_IMMUTABLE`, `TERMS_SNAPSHOT_INCOMPLETE`, `TERMS_IMMUTABLE`, `AGREEMENT_IMMUTABLE`, `LEGACY_RECONCILIATION_REQUIRED`, `PAYMENT_NOT_VERIFIED`, `HANDOVER_MISSING`, `RETURN_EVIDENCE_MISSING`, `LEDGER_MISMATCH`.
Client-side codes (Auth, Storage, network, Edge Functions): `INVALID_CREDENTIALS`, `EMAIL_TAKEN`, `WEAK_PASSWORD`, `SAME_PASSWORD`, `EMAIL_NOT_CONFIRMED`, `INVALID_CODE`, `TOO_MANY_REQUESTS`, `TWO_STEP_REQUIRED`, `NETWORK`, `IMAGE_TOO_LARGE`, `UPLOAD_FAILED`, `FUNCTION_MISSING`, `GATEWAY_UNREACHABLE`, `UNKNOWN`.
Retired (only in superseded function bodies of old migrations): `ORDER_REJECTION_NOT_APPROVED`, `DELETION_NOT_APPROVED`, `LATE_RULE_NOT_APPROVED`.

## 12. Dart repositories

Every interface has a fake (`repositories/fake/`) and a Supabase implementation (`repositories/supabase/`). `RentalBackend` (`backend.dart`) is the only place that picks one: Supabase when the build has `SUPABASE_URL` and `SUPABASE_ANON_KEY`, fakes otherwise. `repositories.dart` exports every interface, grouped by domain; see `packages/rental_data/README.md`.

## 13. Not built yet (agreed names only)

| Item | Note |
| --- | --- |
| Live (real-money) eSewa, Khalti gateway, automatic payouts and refunds, escrow, insurance, automated KYC | `docs/limitations.md` |

## 14. Change log

| Version | Date | Change |
| --- | --- | --- |
| v0.1 to v0.3 | 24 Nov 2026 | Drafts; financial rules approved (20% deposit, 10% commission, 1.5x, basis points, half-up rounding) |
| v1.0 | 26 Nov 2026 | Frozen: minimum deposit, ID gate, channels, handover code design, availability, deletion, terms |
| v1.1 | 27 Nov 2026 | `delete_item`, `public_items`, `get_public_settings`, `min_deposit_amount`, client codes |
| v1.2 | 30 Nov 2026 | Channel, idempotent request, order decline, handover code, contact gate, reads |
| v1.3 | 3 Dec 2026 | Returned code result, case resolution, payout marking, case and earnings reads |
| v1.4 | 3 Dec 2026 | Jobs, notifications, reviews, reports, favourites, admin reads, deletion, retention, approved late fee |
| v2.0 | 4 Dec 2026 | Release: app status, accepted terms, terms review, release checks, Vault |
| v2.1 | 5 Dec 2026 | Documentation consolidation: one contract with the proposals merged, the generated reference as Appendix A, accurate NOT BUILT list, Vault fix migration noted. No behaviour change. |
| v2.2 | 5 Dec 2026 | `phone_required`, `set_my_phone`, `get_my_phone_status`, `PHONE_REQUIRED`/`INVALID_PHONE`/`PHONE_TAKEN`, retry key on `submit_payment_proof`, `general_terms_acceptances`, `get_handover_photos` and the parties' read of recorded item photos, signed-out surface cleaned (anon EXECUTE revoked from every function outside the allow-list, including Supabase's `rls_auto_enable`). |
| v2.3 | 6 Dec 2026 | `device_tokens`, `notification_preferences`, `notification_deliveries`, `register_device_token`, `remove_device_token`, `get_my_notification_preferences`, `set_my_notification_preferences`, `admin_delivery_status`, service functions for `deliver-notifications`, pg_cron and pg_net dispatcher. |
| v2.4 | 6 Dec 2026 | eSewa test mode: `payment_intents`, `booking_payments.source`/`intent_id`, `start_gateway_payment`, `get_gateway_payment`, `admin_list_gateway_payments`, service completion, setting `gateway_payments`, `GATEWAY_DISABLED`, `GATEWAY_MISMATCH`, `rental_private.borrower_total` and `payment_is_verified` (settlement accepts eSewa). |
| v2.5 | 6 Dec 2026 | Delivery fee in the formula and snapshot (`items.delivery_fee`, `bookings.delivery_fee`, 7-argument `calculate_money`, `lender_earning` includes it), delivery address RPCs and contact gate, auto-accept (`items.auto_accept`, `renter_standing_terms`, instant path, `payment_hold_minutes`, `release_payment_holds`), `ADDRESS_REQUIRED`, `ONLINE_PAYMENT_ONLY`. |
| v2.6 | 6 Dec 2026 | Avatars, legal name, `get_user_trust`, review moderation, booking chat with masking and reports, `RATE_LIMITED`. |
| v2.7 | 6 Dec 2026 | `rental_private.release_checks` shared by `admin_release_status` (same output) and `service_ops_status`; `service_bucket_objects`; Edge Functions `ops-check`, `backup-manifest`. |
| v2.8 | 6 Dec 2026 | `rental_agreements`, `get_rental_agreement`, `verify_rental_agreement`, `AGREEMENT_NOT_READY`, `AGREEMENT_IMMUTABLE`, audit action `print_agreement`. Additive. |
| v2.9 | 29 Dec 2026 | Second sign-in step for admins: `is_admin()` checks it, setting `admin_two_step_required`, `TWO_STEP_REQUIRED`, release check `admin_two_step`. No signature changed; an admin without an authenticator app notices nothing while the setting is off. |
| v2.10 | 29 Dec 2026 | Company details and privacy policy: eight text settings, terms audience `privacy`, `get_legal_info` (also signed out), release checks `privacy_policy` and `company_details`. Additive. |
| v2.11 | 29 Dec 2026 | Complaints: table `complaints`, setting `complaint_response_days`, `submit_complaint`, `list_my_complaints`, `admin_list_complaints`, `admin_update_complaint`, four notification events, alert `complaints_open`. Additive. |
| v2.12 | 29 Dec 2026 | Prohibited items: table `prohibited_items`, `PROHIBITED_ITEM` on publishing, `get_prohibited_items`, `admin_list_prohibited_items`, `admin_save_prohibited_item`, setting `prohibited_items_approved`, release check `prohibited_items`. An older app shows its general error for the new code. |
| v2.12.1 | 29 Dec 2026 | Wording only: Owner lends, Renter takes; section 1.1 explains the old words in the database. No function, column or value changed. |
| v2.13 | 29 Dec 2026 | Marketplace mode: tables `marketplace_config` and `admin_permissions`, two columns on `bookings`, `get_marketplace_config`, `admin_get_marketplace_config`, `admin_set_marketplace_mode`, terms audience `peer_to_peer`, release checks `marketplace_mode` and `peer_terms`; `create_booking_request` can answer `MODE_NOT_ACTIVE`. Managed Rental stays active, so nothing changes for users. Deploy the admin panel before publishing Peer-to-Peer terms: an older panel cannot read that audience. |
| v2.14 | 29 Dec 2026 | Peer-to-Peer conversations (section 5.6b): tables `conversations`, `user_blocks`, `peer_terms_acceptances`; `booking_messages.booking_id` may be null; `conversation_id` in messages, notifications, message reports and push data; event `conversation_message`; `USER_BLOCKED`. Nothing is reachable while Managed Rental is active. Deploy the admin panel with it: an older panel cannot read a report of a conversation message. |
| v2.15 | 29 Dec 2026 | Speed and long lists (section 1.3): `p_limit`, `p_after`, `p_newest` and `cursor` on twelve lists, `p_statuses` and `p_booking_id` on `list_renter_inbox`; new `get_my_earning_totals`, `admin_ledger_totals`. Booking requests take the settings and terms locks as shared. `admin_list_reports` answers with at most 500 rows (before: all), `list_my_earnings` with the newest 300 (before: any 300). Otherwise additive: older apps and panels keep working. The new app and panel need the migration first. |
| v2.16 | 30 Dec 2026 | `admin_delivery_status` also returns `stuck` (messages not sent for more than an hour); the daily check has the alert `delivery_stuck`; a message older than a day is not sent any more. No function or argument changed. |

## Appendix A. Generated function reference

<!-- BEGIN GENERATED RPC REFERENCE -->
Generated by `tools/sql_standalone/rpc_reference.py` from the 50 migrations in `supabase/migrations/`.
Do not edit this block by hand: rerun the tool after a migration. Trigger functions and the `btree_gist` extension
functions are left out. "Executable by" is the EXECUTE privilege; every function also checks the caller itself.

### A.1 Callable by the apps (115)

| Function | Arguments | Returns | Security definer | Executable by |
| --- | --- | --- | --- | --- |
| `accept_standing_renter_terms` | `p_terms_id uuid, p_app_version text` | `jsonb` | yes | authenticated, service_role |
| `admin_analytics` | `p_days integer` | `jsonb` | yes | authenticated, service_role |
| `admin_approve_order` | `p_booking_id uuid, p_approve boolean, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_delivery_status` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_get_case` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `admin_get_marketplace_config` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_hide_review` | `p_review_id uuid, p_hidden boolean, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_ledger_totals` | `p_status text` | `jsonb` | yes | authenticated, service_role |
| `admin_list_audit_log` | `p_action text, p_limit integer, p_before_id bigint` | `jsonb` | yes | authenticated, service_role |
| `admin_list_bookings` | `p_statuses text[], p_limit integer, p_after text, p_newest boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_list_cases` | `p_queue text, p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `admin_list_complaints` | `p_open boolean, p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `admin_list_gateway_payments` | `p_status text, p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `admin_list_ledger` | `p_status text, p_limit integer, p_after text, p_newest boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_list_message_reports` | `p_status text, p_limit integer, p_after text, p_newest boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_list_prohibited_items` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_list_reports` | `p_status text, p_limit integer, p_after text, p_newest boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_list_reviews` | `p_hidden_only boolean, p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `admin_list_users` | `p_search text, p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `admin_mark_ledger_paid` | `p_ledger_entry_id uuid, p_reference text, p_proof_path text` | `jsonb` | yes | authenticated, service_role |
| `admin_overview` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_publish_terms` | `p_audience text, p_body text` | `jsonb` | yes | authenticated, service_role |
| `admin_record_terms_review` | `p_terms_id uuid, p_note text` | `jsonb` | yes | authenticated, service_role |
| `admin_release_status` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_reset_handover_code` | `p_booking_id uuid, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_resolve_case` | `p_booking_id uuid, p_decision text, p_deduction_amount integer, p_note text` | `jsonb` | yes | authenticated, service_role |
| `admin_resolve_message_report` | `p_report_id uuid, p_outcome text, p_note text, p_hide_message boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_resolve_report` | `p_report_id uuid, p_outcome text, p_note text, p_pause_item boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_review_kyc` | `p_user_id uuid, p_decision text, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_run_jobs` | `-` | `jsonb` | yes | authenticated, service_role |
| `admin_save_prohibited_item` | `p_id uuid, p_name text, p_examples text, p_words text[], p_allowed text[], p_active boolean` | `jsonb` | yes | authenticated, service_role |
| `admin_set_legal_name` | `p_user_id uuid, p_legal_name text` | `jsonb` | yes | authenticated, service_role |
| `admin_set_marketplace_mode` | `p_mode text, p_expected_version bigint, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_set_user_status` | `p_user_id uuid, p_status text, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `admin_update_complaint` | `p_complaint_id uuid, p_status text, p_answer text` | `jsonb` | yes | authenticated, service_role |
| `admin_update_setting` | `p_key text, p_value jsonb` | `jsonb` | yes | authenticated, service_role |
| `admin_verify_payment` | `p_booking_id uuid, p_approve boolean, p_amount_received integer, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `can_read_handover_item_photo` | `p_name text` | `boolean` | yes | authenticated, service_role |
| `can_rent` | `-` | `boolean` | yes | authenticated, service_role |
| `cancel_booking` | `p_booking_id uuid, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `confirm_receipt` | `p_booking_id uuid, p_ok boolean, p_note text` | `jsonb` | yes | authenticated, service_role |
| `count_unread_messages` | `-` | `jsonb` | yes | authenticated, service_role |
| `count_unread_notifications` | `-` | `integer` | yes | authenticated, service_role |
| `create_booking_request` | `p_item_id uuid, p_start_date date, p_end_date date, p_idempotency_key uuid` | `jsonb` | yes | authenticated, service_role |
| `delete_item` | `p_item_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_active_terms` | `p_audience text` | `jsonb` | yes | authenticated, service_role |
| `get_app_status` | `-` | `jsonb` | yes | anon, authenticated, service_role |
| `get_auto_accept_status` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_blocked_dates` | `p_item_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_booking_contact` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_booking_delivery` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_booking_reviews` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_booking_settlement` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_gateway_payment` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_handover_check` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_handover_code` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_handover_photos` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_item_reviews` | `p_item_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_late_fee_preview` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_legal_info` | `-` | `jsonb` | yes | anon, authenticated, service_role |
| `get_marketplace_config` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_address` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_earning_totals` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_kyc_status` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_notification_preferences` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_phone_status` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_my_terms_acceptances` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_peer_terms` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_prohibited_items` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_public_settings` | `-` | `jsonb` | yes | authenticated, service_role |
| `get_rental_agreement` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_user_rating` | `p_user_id uuid` | `jsonb` | yes | authenticated, service_role |
| `get_user_trust` | `p_user_id uuid` | `jsonb` | yes | authenticated, service_role |
| `is_active_user` | `-` | `boolean` | yes | authenticated, service_role |
| `is_admin` | `-` | `boolean` | yes | authenticated, service_role |
| `item_is_public` | `p_item_id uuid` | `boolean` | yes | anon, authenticated, service_role |
| `item_photo_is_referenced` | `p_path text` | `boolean` | yes | authenticated, service_role |
| `list_booking_messages` | `p_booking_id uuid, p_before timestamp with time zone, p_limit integer` | `jsonb` | yes | authenticated, service_role |
| `list_conversation_messages` | `p_conversation_id uuid, p_before timestamp with time zone, p_limit integer` | `jsonb` | yes | authenticated, service_role |
| `list_my_blocks` | `-` | `jsonb` | yes | authenticated, service_role |
| `list_my_complaints` | `-` | `jsonb` | yes | authenticated, service_role |
| `list_my_conversations` | `p_before timestamp with time zone, p_limit integer` | `jsonb` | yes | authenticated, service_role |
| `list_my_earnings` | `p_limit integer, p_after text` | `jsonb` | yes | authenticated, service_role |
| `list_my_notifications` | `p_limit integer, p_before timestamp with time zone, p_after text` | `jsonb` | yes | authenticated, service_role |
| `list_renter_inbox` | `p_limit integer, p_after text, p_statuses text[], p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `mark_booking_messages_read` | `p_booking_id uuid` | `integer` | yes | authenticated, service_role |
| `mark_conversation_read` | `p_conversation_id uuid` | `integer` | yes | authenticated, service_role |
| `mark_notifications_read` | `p_ids uuid[]` | `integer` | yes | authenticated, service_role |
| `record_handover` | `p_booking_id uuid, p_code text, p_item_photo_paths text[], p_checklist jsonb, p_borrower_face_path text, p_borrower_id_photo_path text` | `jsonb` | yes | authenticated, service_role |
| `record_return` | `p_booking_id uuid, p_return_photo_paths text[], p_no_issues boolean, p_note text` | `jsonb` | yes | authenticated, service_role |
| `register_device_token` | `p_token text, p_platform text, p_app_version text` | `jsonb` | yes | authenticated, service_role |
| `remove_device_token` | `p_token text` | `jsonb` | yes | authenticated, service_role |
| `renter_decide_booking` | `p_booking_id uuid, p_accept boolean, p_terms_accepted boolean, p_terms_id uuid, p_reason text, p_app_version text` | `jsonb` | yes | authenticated, service_role |
| `report_booking_message` | `p_message_id uuid, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `report_damage` | `p_booking_id uuid, p_description text, p_photo_paths text[], p_claimed_amount integer` | `jsonb` | yes | authenticated, service_role |
| `request_account_deletion` | `-` | `jsonb` | yes | authenticated, service_role |
| `send_booking_message` | `p_booking_id uuid, p_body text, p_client_id uuid` | `jsonb` | yes | authenticated, service_role |
| `send_conversation_message` | `p_conversation_id uuid, p_body text, p_client_id uuid, p_terms_id uuid, p_app_version text` | `jsonb` | yes | authenticated, service_role |
| `set_auto_accept` | `p_item_id uuid, p_enabled boolean` | `jsonb` | yes | authenticated, service_role |
| `set_booking_delivery` | `p_booking_id uuid, p_address text, p_lat numeric, p_lng numeric, p_note text, p_save_as_default boolean` | `jsonb` | yes | authenticated, service_role |
| `set_my_address` | `p_address text, p_lat numeric, p_lng numeric, p_note text` | `jsonb` | yes | authenticated, service_role |
| `set_my_avatar` | `p_path text` | `jsonb` | yes | authenticated, service_role |
| `set_my_notification_preferences` | `p_push_enabled boolean, p_email_enabled boolean, p_muted_events text[]` | `jsonb` | yes | authenticated, service_role |
| `set_my_phone` | `p_phone text` | `jsonb` | yes | authenticated, service_role |
| `set_user_block` | `p_user_id uuid, p_blocked boolean` | `jsonb` | yes | authenticated, service_role |
| `settle_booking` | `p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `start_conversation` | `p_item_id uuid, p_body text, p_terms_id uuid, p_app_version text, p_client_id uuid` | `jsonb` | yes | authenticated, service_role |
| `start_gateway_payment` | `p_booking_id uuid, p_terms_accepted boolean, p_terms_id uuid, p_app_version text, p_idempotency_key uuid` | `jsonb` | yes | authenticated, service_role |
| `submit_complaint` | `p_category text, p_description text, p_booking_id uuid` | `jsonb` | yes | authenticated, service_role |
| `submit_kyc` | `p_id_path text, p_face_path text` | `jsonb` | yes | authenticated, service_role |
| `submit_payment_proof` | `p_booking_id uuid, p_terms_accepted boolean, p_terms_id uuid, p_proof_path text, p_reference text, p_channel text, p_app_version text, p_idempotency_key uuid` | `jsonb` | yes | authenticated, service_role |
| `submit_report` | `p_item_id uuid, p_user_id uuid, p_reason text` | `jsonb` | yes | authenticated, service_role |
| `submit_review` | `p_booking_id uuid, p_rating integer, p_comment text` | `jsonb` | yes | authenticated, service_role |
| `toggle_favourite` | `p_item_id uuid` | `jsonb` | yes | authenticated, service_role |
| `verify_rental_agreement` | `p_booking_id uuid, p_fingerprint text` | `jsonb` | yes | authenticated, service_role |

### A.2 Not callable by the apps (9)

Service-role functions (called by the Edge Functions with the service key) and owner-only helpers.

| Function | Arguments | Returns | Security definer | Executable by |
| --- | --- | --- | --- | --- |
| `check_evidence_paths` | `p_booking_id uuid, p_paths text[]` | `void` | yes | service_role |
| `service_bucket_objects` | `p_bucket text, p_after text, p_limit integer` | `jsonb` | yes | service_role |
| `service_claim_deliveries` | `p_limit integer` | `jsonb` | yes | service_role |
| `service_complete_gateway_payment` | `p_intent_id uuid, p_transaction_uuid text, p_gateway_status text, p_total_amount numeric, p_gateway_ref text` | `jsonb` | yes | service_role |
| `service_finish_deliveries` | `p_results jsonb` | `integer` | yes | service_role |
| `service_gateway_intent` | `p_intent_id uuid` | `jsonb` | yes | service_role |
| `service_identity_photos_due` | `p_limit integer` | `jsonb` | yes | service_role |
| `service_mark_identity_purged` | `p_handover_ids uuid[]` | `integer` | yes | service_role |
| `service_ops_status` | `-` | `jsonb` | yes | service_role |
<!-- END GENERATED RPC REFERENCE -->
