# Data model

Matches the 50 migrations and `docs/api-contract.md` v2.16. Column notes list only what is not obvious from the SQL.

```mermaid
erDiagram
    profiles ||--o| profile_private : "owner only"
    profiles ||--o{ kyc_submissions : submits
    profiles ||--o{ items : "lender_id"
    items ||--o| item_pickup_details : "private address"
    items ||--o{ bookings : "item_id"
    profiles ||--o{ bookings : "borrower_id, lender_id"
    bookings ||--o{ booking_terms : "3 snapshotted versions"
    terms_documents ||--o{ booking_terms : ""
    bookings ||--o{ terms_acceptances : ""
    bookings ||--o{ booking_payments : "channel, proof, status"
    bookings ||--o| booking_handover_codes : "hash only, no client access"
    bookings ||--o{ handover_records : "pickup, return"
    bookings ||--o{ damage_reports : ""
    bookings ||--o| receipt_confirmations : ""
    bookings ||--o{ ledger_entries : "2 per settled booking"
    bookings ||--o| booking_cases : "dispute, escalation, decision"
    profiles ||--o{ idempotency_keys : "retry keys"
    profiles ||--o{ notifications : recipient
    profiles ||--o{ reports : reporter
    items ||--o{ conversations : "Peer-to-Peer"
    conversations ||--o{ booking_messages : ""
    bookings ||--o{ booking_messages : ""
    bookings ||--o{ reviews : "foundation only"
    profiles ||--o{ audit_log : actor
```

## Tables

| Table | Notes |
| --- | --- |
| `profiles` | `id` = auth user id. `role` (user, admin), `status` (active, suspended, deleted), `kyc_status` (none, pending, verified, rejected) are protected: clients cannot update them (column grants). `display_name` comes from sign-up metadata. |
| `profile_private` | Owner and admin only: `phone`, `area` (wire value such as `lalitpur`), `payout_details`. |
| `kyc_submissions` | Admin read only. One pending row per user. File paths live under `kyc/<user_id>/`. |
| `items` | `lender_id` is the Owner. `status` draft, active, paused. `deleted_at`: soft delete, set only by `delete_item`. Publishing runs the `validate_listing` trigger. |
| `item_pickup_details` | Exact address and instructions. Owner and admin only; the Renter gets it through `get_booking_contact` after payment is verified. |
| `bookings` | 12 statuses, overlap constraint `prevent_double_booking`, immutable snapshot (rates, minimum deposit, agreed rate, declared value, fee, deposit, commission, earning). Clients have no write access; every change is an RPC. **Realtime** is on for this table (RLS still applies). |
| `booking_payments` | One row per submission. **`channel`**: esewa, khalti or bank. `status` submitted, verified, rejected; `reason` for rejections. One `submitted` row per booking at a time. Proof files live at `payment-proof/<renter id>/<booking id>/`. |
| **`booking_handover_codes`** | `nonce`, `code_hash`, `attempts`, `locked_at`, `used_at`, `reset_count`. **No policy and no grant**: not even an admin can read it through the API. The six digits are derived on demand from a server secret (`rental_private.handover_code_secret`) and the nonce, so the plain code is never stored. Created by `admin_verify_payment`. |
| **`idempotency_keys`** | `(user_id, operation, key)` with the stored result. Used by `create_booking_request` so a retry returns the same booking. No client access. |
| `app_settings` | Admin-only table. Public read through `get_public_settings()`. Keys: commission_rate, deposit_rate, min_deposit_amount, late_fee_multiplier, return_grace_hours, legal_action_period_days, request_expiry_hours, min_declared_value, auto_approve_orders. |
| `terms_documents`, `booking_terms`, `terms_acceptances` | Three audiences, one active published version each; published text is immutable; acceptance rows are immutable. |
| `handover_records` | `stage` pickup or return. Pickup: 1 to 5 item photos, a non-empty `checklist`, the Renter face and original-ID photos (two different files). Return: 1 to 5 photos, `no_issues`, a `note` when there is an issue. Written only by `record_handover` and `record_return`. Admin read only. Files at `handover/<owner id>/<booking id>/`. |
| `damage_reports` | Owner claim after the return: description, 1 to 5 photos, `claimed_amount`, `status` open, escalated or resolved, **`escalated_at`**. One open (or escalated) report per booking. Admin read only. |
| `receipt_confirmations` | One per booking: `condition_ok`, `note` (required when not OK). Readable by the booking parties. |
| **`booking_cases`** | One row per booking that needed an admin: `opened_*` (dispute), `escalated_*` (legal process), `decision` (no_deduction or deduct), `deduction_amount`, `recoverable_amount` (what is above the deposit, recorded for offline recovery), `resolution_note`, `resolved_by`, `resolved_at`. **Admin read only**; the parties see only the decision and the amount through `get_booking_settlement`. |
| `ledger_entries` | Two rows per completed booking: `lender_earning` (Owner) and `deposit_refund` (Renter). `status` due or paid (a 0 amount is written as paid with reference `NOTHING_DUE`). `reference`, `paid_at` and **`proof_path`** are set by `admin_mark_ledger_paid`. Owner and admin read. The Dart model calls `lender_earning` `renter_earning`: read it with `ledgerTypeFromDb`. |
| `rental_agreements` | One frozen agreement per booking (`content`, SHA-256 `fingerprint`, `issued_at`), written on the first `get_rental_agreement` from `payment_verified` on; no client grants; update and delete raise `AGREEMENT_IMMUTABLE`. |
| `notifications`, `reports`, `reviews`, `audit_log` | Recipient-only notifications (realtime), user reports, private review foundation, append-through-RPC audit. |
| `reviews` | Adds `rating` (1 to 5), `reviewer_role` (`borrower` or `renter`, the old words: contract section 1.1); `comment` optional (1 to 500). One per party per completed booking, written only by `submit_review`. |
| `reports` | Adds `status` (open, dismissed, actioned), `resolution_note`, `resolved_by`, `resolved_at`. Triggers: no duplicate open report from the same person on the same target; admins notified. |
| `complaints` | Complaint to Sapati: `number` (`C-2027-00001`, from a sequence, unique), `user_id`, optional `booking_id`, `category`, `description` (10 to 2000), `status` (received, in_review, resolved, rejected), `created_at`, `due_at` (from `complaint_response_days` at that moment), `answer`, `closed_at`, `closed_by`. Closed rows have an answer, open ones have none. No client grants: only the four complaint functions. |
| `prohibited_items` | What cannot be listed: `name` (unique), `examples`, `words` and `allowed` (plain lower-case phrases), `active`, `updated_at`, `updated_by`. Rows are switched off, never deleted. The trigger `items_check_prohibited` on `items` reads it. No client grants. |
| `marketplace_config` | Exactly one row (`id` = 1): `active_mode`, `version` (+1 per switch), `updated_at`, `updated_by`. Changed only by `admin_set_marketplace_mode`. No client grants. |
| `admin_permissions` | `(user_id, permission)` primary key, `granted_at`. Written in SQL only. No client grants. |
| `bookings.marketplace_mode`, `marketplace_config_version` | Stamped by a trigger from `marketplace_config` on insert; a change raises `SNAPSHOT_IMMUTABLE`. Bookings from before Phase 2 are `managed_rental`, version 1. |
| `conversations` | Peer-to-Peer. Unique `(item_id, renter_id)`; `(item_id, owner_id)` references the listing's owner. Mode, version and people never change (`SNAPSHOT_IMMUTABLE`). `last_message_at` sorts the list. `closed_at` is set when one account is deleted. |
| `booking_messages.conversation_id` | A message has a booking **or** a conversation (check constraint). The table name stays because installed apps listen to it. |
| `user_blocks` | `(blocker_id, blocked_id)`. Removed when either account is deleted. No client grants. |
| `peer_terms_acceptances` | `(user_id, terms_document_id)`, `accepted_at`, `app_version`. No update, no delete, also after an account deletion. |
| `favourites` | `(user_id, item_id)` primary key, `created_at`. Own rows readable; written only by `toggle_favourite`. |
| `profiles.deleted_at`, `handover_records.identity_purged_at` | Account deletion time; time the handover ID and face photos were deleted by the retention job. The `profiles -> auth.users` foreign key is dropped. |
| `terms_documents.reviewed_by`, `reviewed_at`, `review_note` | Legal sign-off of a published version, written only by `admin_record_terms_review` (active version only; never changes the text). Both or neither set. |
| `app_settings` keys `min_app_version` (text `1.2.3`), `service_notice` (text, at most 280 characters, empty = none) | Read by everyone, also signed out, through `get_app_status()`. |
| `app_settings` company keys (`company_*`, `support_email`, `support_phone`), `terms_documents` with audience `privacy` | Company details and privacy policy, read by everyone, also signed out, through `get_legal_info()`. The policy is never in `booking_terms`. |
| handover code secret | In Supabase Vault (`vault.decrypted_secrets`, name `rental_handover_code_secret`) when Vault exists; the migration copies the existing secret, checks it and empties `rental_private.handover_code_secret`. Without Vault (plain PostgreSQL) the table keeps it. Read only through `rental_private.handover_secret()`. |
| `rental_private.job_runs` | One row per scheduled job run: job, start, end, rows changed, error, who triggered it (null = pg_cron). Pruned after 30 days. |

| `payment_intents`; `booking_payments.source`, `intent_id` | One row per eSewa attempt (`transaction_uuid`, `amount` = snapshot total, `status`, `gateway_ref`). A completed attempt adds a verified `booking_payments` row with `source = gateway` and the path `gateway/esewa/<transaction>` (no file). No client access to intents. |
| `items.delivery_fee`, `items.auto_accept`; `bookings.delivery_fee`, `instant`, `payment_hold_until` | The delivery fee is part of the snapshot (immutable) and of `lender_earning` (check constraint `booking_snapshot_values` updated). `auto_accept` has no column grant (RPC only). |
| `booking_delivery`, `profile_private.address_*`, `renter_standing_terms` | Delivery address and pin per booking (Nepal bounding box), the Renter's default address, the Owner's standing tick per owner-terms version. No client access. |
| `profiles.avatar_path`, `profile_private.legal_name`, `reviews.hidden_*` | Profile photo in the public `avatars` bucket; verified legal name (admin only); review moderation. |
| `booking_messages`, `booking_message_originals`, `message_reports` | Chat (RLS: parties and admins, realtime), unmasked originals (admins only), reports of messages. |

## Views and functions

- View `public_items`: the public card (no address, phone or full name).
- `get_public_settings()`, `delete_item(...)`.
- `get_blocked_dates(item)`, `cancel_booking`, `get_booking_contact`, `get_active_terms`, `list_renter_inbox`, `admin_list_bookings`, `admin_verify_payment`, `get_handover_code`, `admin_reset_handover_code`; `create_booking_request` is now a public wrapper (retry key, open-ended block) around `rental_private.create_booking_request` (the first version, moved unchanged).
- `rental_private.calculate_money(..., p_min_deposit)`: `deposit = max(round_half_up(declared x rate), minimum)`.
- `get_app_status` (anon and signed in), `get_my_terms_acceptances`, `admin_record_terms_review`, `admin_release_status`; `rental_private.handover_secret()`, `rental_private.anon_allowed_functions()`. The exact list of every function with its arguments and grants: `docs/api-contract.md`, Appendix A (generated).
- `admin_run_jobs`, `list_my_notifications`, `mark_notifications_read`, `count_unread_notifications`, `submit_review`, `get_booking_reviews`, `get_item_reviews`, `get_user_rating`, `submit_report`, `admin_list_reports`, `admin_resolve_report`, `submit_complaint`, `list_my_complaints`, `admin_list_complaints`, `admin_update_complaint`, `toggle_favourite`, `admin_overview`, `admin_analytics`, `admin_list_audit_log`, `request_account_deletion`, `service_identity_photos_due`, `service_mark_identity_purged` (service role). Jobs in `rental_private`: `run_job`, `run_all_jobs`, `send_reminders`, `flag_escalation_due`, `flag_overdue_bookings` (now notifies admins). New setting key `id_photo_retention_days`.
- `rental_private.borrower_total(b)` (fee + deposit + delivery fee, used by every exact-amount
  check), `rental_private.payment_is_verified(b)` (manual or eSewa), 7-argument `calculate_money`, `mask_contact`,
  `release_checks`, `ops_alerts`, `stuck_deliveries`, `prohibited_match(title)`; jobs `expire_payment_intents` and `release_payment_holds`. All RPCs: contract
  sections 5.3 to 5.7 and Appendix A.

## Indexes for lists and search

A list is fast when an index has its order. Each list below ends with `id`, so rows with the same time keep one order from page
to page ([api-contract.md](api-contract.md), section 1.3).

| List | Index |
| --- | --- |
| Explore: newest, by price, one category | `items_newest`, `items_price`, `items_category_newest` |
| Search in titles, names and phone numbers | `items_title_words`, `profiles_name_words`, `profile_private_phone_part` (pg_trgm) |
| Bookings of a Renter, of an Owner, by status | `bookings_borrower_newest`, `bookings_lender_newest`, `bookings_status_newest` |
| Bookings of one listing (its ratings) | `bookings_item` |
| Running and closed cases | `bookings_running`, `bookings_completed`, `complaints_closed` |
| Payments, earnings and payouts | `booking_payments_booking`, `booking_payments_submitted_by`, `payment_intents_status_newest`, `ledger_user_newest`, `ledger_status_date` |
| Users, IDs, reviews, reports, audit log | `profiles_newest`, `kyc_waiting`, `reviews_newest`, `reviews_reviewer`, `reports_*`, `message_reports_status_newest`, `audit_log_action` |

A new list needs its own index in the same migration. Time it with `tools/sql_standalone/speed_check.py`.
