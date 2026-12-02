# Data model

**Owner: Srijan.** Matches the migrations up to `20261127010200` (Build 0.5) and `docs/api-contract.md` v1.0 plus the pending v1.2 proposal. Column notes list only what is not obvious from the SQL.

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
    profiles ||--o{ idempotency_keys : "retry keys"
    profiles ||--o{ notifications : recipient
    profiles ||--o{ reports : reporter
    bookings ||--o{ reviews : "foundation only"
    profiles ||--o{ audit_log : actor
```

## Tables

| Table | Notes |
| --- | --- |
| `profiles` | `id` = auth user id. `role` (user, admin), `status` (active, suspended, deleted), `kyc_status` (none, pending, verified, rejected) are protected: clients cannot update them (column grants). `display_name` comes from sign-up metadata. |
| `profile_private` | Owner and admin only: `phone`, `area` (wire value such as `lalitpur`), `payout_details`. |
| `kyc_submissions` | Admin read only. One pending row per user. File paths live under `kyc/<user_id>/`. |
| `items` | `lender_id` is the Renter. `status` draft, active, paused. `deleted_at`: soft delete, set only by `delete_item`. Publishing runs the `validate_listing` trigger. |
| `item_pickup_details` | Exact address and instructions. Owner and admin only; the Borrower gets it through `get_booking_contact` after payment is verified. |
| `bookings` | 12 statuses, overlap constraint `prevent_double_booking`, immutable snapshot (rates, minimum deposit, agreed rate, declared value, fee, deposit, commission, earning). Clients have no write access; every change is an RPC. **Realtime** is on for this table (RLS still applies). |
| `booking_payments` | One row per submission. **`channel` (Build 0.5)**: esewa, khalti or bank. `status` submitted, verified, rejected; `reason` for rejections. One `submitted` row per booking at a time. Proof files live at `payment-proof/<borrower id>/<booking id>/`. |
| **`booking_handover_codes`** (Build 0.5) | `nonce`, `code_hash`, `attempts`, `locked_at`, `used_at`, `reset_count`. **No policy and no grant**: not even an admin can read it through the API. The six digits are derived on demand from a server secret (`rental_private.handover_code_secret`) and the nonce, so the plain code is never stored. Created by `admin_verify_payment`. |
| **`idempotency_keys`** (Build 0.5) | `(user_id, operation, key)` with the stored result. Used by `create_booking_request` so a retry returns the same booking. No client access. |
| `app_settings` | Admin-only table. Public read through `get_public_settings()`. Keys: commission_rate, deposit_rate, min_deposit_amount, late_fee_multiplier, return_grace_hours, legal_action_period_days, request_expiry_hours, min_declared_value, auto_approve_orders. |
| `terms_documents`, `booking_terms`, `terms_acceptances` | Three audiences, one active published version each; published text is immutable; acceptance rows are immutable. |
| `handover_records`, `damage_reports`, `receipt_confirmations`, `ledger_entries` | Evidence and money records, see `docs/api-contract.md` section 2. |
| `notifications`, `reports`, `reviews`, `audit_log` | Recipient-only notifications (realtime), user reports, private review foundation, append-through-RPC audit. |

## Views and functions

- View `public_items`: the public card (no address, phone or full name).
- `get_public_settings()`, `delete_item(...)` (Build 0.4).
- **Build 0.5:** `get_blocked_dates(item)`, `cancel_booking`, `get_booking_contact`, `get_active_terms`, `list_renter_inbox`, `admin_list_bookings`, `admin_verify_payment`, `get_handover_code`, `admin_reset_handover_code`; `create_booking_request` is now a public wrapper (retry key, open-ended block) around `rental_private.create_booking_request` (the Phase 1 function, moved unchanged).
- `rental_private.calculate_money(..., p_min_deposit)`: `deposit = max(round_half_up(declared x rate), minimum)`.
