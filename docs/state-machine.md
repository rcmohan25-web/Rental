# Order status machine (API contract, section 4)

Every transition is an RPC or a scheduled job that checks caller role and current status; the app never writes status directly.
The contract (`docs/api-contract.md`) is the source of truth. If this file and the contract differ, the contract wins.

## Diagram

```mermaid
stateDiagram-v2
    [*] --> requested: create_booking_request (Renter, ID submitted, snapshot)
    requested --> declined: Owner declines, or overlap auto-decline
    requested --> expired: job, request_expiry_hours
    requested --> cancelled: Renter
    requested --> renter_accepted: Owner accepts + owner terms tick
    renter_accepted --> awaiting_payment: auto-approval or admin (both IDs verified)
    renter_accepted --> cancelled: admin declines, or Renter
    awaiting_payment --> cancelled: Renter
    awaiting_payment --> payment_submitted: proof + renter terms tick
    payment_submitted --> awaiting_payment: admin rejects (reason)
    payment_submitted --> payment_verified: admin verifies exact amount (code, contacts unlock)
    payment_verified --> handed_over: Owner, evidence + correct code
    handed_over --> returned: Owner records the return
    handed_over --> disputed: job, overdue after grace (or admin)
    returned --> completed: settle_booking (late fee if late)
    returned --> disputed: admin opens a dispute
    disputed --> completed: admin decides (no deduction or deduct)
    declined --> [*]
    expired --> [*]
    cancelled --> [*]
    completed --> [*]
```

`confirm_receipt` and `report_damage` keep the status (they add records the admin sees); escalation is a timestamp on
the case, not a state.

| # | From | Trigger | To | Caller and guards |
| --- | --- | --- | --- | --- |
| 1 | new | `create_booking_request` | requested | Renter; ID submitted; item active; dates free; rates and terms snapshotted |
| 2 | requested | `renter_decide_booking` (decline) | declined | Owner |
| 3 | requested | scheduled expiry | expired | System after `request_expiry_hours` |
| 4 | requested / renter_accepted / awaiting_payment | `cancel_booking` | cancelled | Renter, before payment is submitted |
| 5 | requested | `renter_decide_booking` (accept) | renter_accepted | Owner ID submitted; owner terms ticked; dates free; overlapping pending requests auto-declined |
| 6 | renter_accepted | auto-approval or `admin_approve_order` (approve) | awaiting_payment | Both IDs verified; neither user suspended |
| 7 | renter_accepted | `admin_approve_order` (decline) | cancelled | Admin with reason |
| 8 | awaiting_payment | `submit_payment_proof` | payment_submitted | Renter; renter terms ticked; proof, reference and channel |
| 9 | payment_submitted | `admin_verify_payment` (approve) | payment_verified | Admin; amount equals fee + deposit; handover code prepared; contact details unlock |
| 10 | payment_submitted | `admin_verify_payment` (reject) | awaiting_payment | Admin with reason; Renter may resubmit |
| 11 | payment_verified | `record_handover` | handed_over | Owner; evidence first (1 to 5 item photos, checklist, Renter face and ID photo), then the correct unused code; a wrong code is counted (returned, not raised), five lock it |
| 12 | handed_over | `confirm_receipt` | handed_over | Renter confirms or flags a concern |
| 13 | handed_over | `record_return` | returned | Owner; return photos; no-issues flag, a note when there is an issue. On an overdue `disputed` booking without a return it records the return and the booking stays `disputed` |
| 14 | handed_over | scheduled job, or `admin_resolve_case` (`open_dispute`) | disputed | System (or an admin) after the end date + `return_grace_hours` with no return; sets the overdue flag. Scheduled hourly with pg_cron (`rental-flag-overdue`), or "Run checks now" in the admin overview; admins are notified |
| 15 | returned | `report_damage` | returned | Owner files an open damage report |
| 16 | returned | `admin_resolve_case` (`open_dispute`) | disputed | Admin |
| 17 | returned | `settle_booking` | completed | Admin; no open case; two ledger entries. A late return (approved 3 Dec 2026) gets the late fee: taken from the deposit (capped) and added to the Owner earning |
| 18 | returned / disputed | `admin_resolve_case` (`no_deduction`, `deduct`) | completed | Admin with a note; deduction 1 to the deposit, moved from the refund to the Owner earning; writes the two ledger rows. A booking without a return can be closed only after escalation |
| 19 | disputed | `admin_resolve_case` (`escalate`) | disputed (case escalated) | Admin with a note, from the due date + `legal_action_period_days`; open damage reports become escalated |

Overdue is a derived flag set by a scheduled job (or by an admin opening the case), not a status. Escalated is a timestamp on the case (`booking_cases.escalated_at`), not a status. A late return without other issues is settled by `settle_booking` with the approved late fee; a late return with damage or a concern is still decided with `admin_resolve_case`.

## Marketplace mode

The active mode is checked once, when a booking begins. In Peer-to-Peer `create_booking_request` answers `MODE_NOT_ACTIVE`.
Every step after that ignores the active mode, so a booking always finishes under the rules it began with.
`supabase/tests/marketplace_modes.test.sql` takes one booking through the whole diagram with a switch after every step.

## Scheduled jobs

| Job | Schedule (pg_cron) | What it changes |
| --- | --- | --- |
| `expire_requests` | every 15 minutes | `requested` past `expires_at` becomes `expired` (transition 2, system) |
| `flag_overdue` | hourly at :05 | `handed_over` past end date + `return_grace_hours` becomes `disputed` with `is_overdue` (transition 14); admins notified |
| `send_reminders` | hourly at :20 | No status change. Notifications: return tomorrow or today, pickup day, pay now (approved 12 hours ago), request expiring (6 hours left). Once per user, booking and event |
| `escalation_due` | daily 09:00 Kathmandu | No status change. Admins are told once that an overdue case passed `legal_action_period_days`; escalating (transition 19) stays an admin decision |

Every run is logged in `rental_private.job_runs` and shown on the admin overview. "Run checks now" (`admin_run_jobs`) runs the four in this order and is audited.

## Online payment and instant booking

- `awaiting_payment` or `payment_submitted` to `payment_verified` also by **eSewa** (`service_complete_gateway_payment`,
  test mode): exact snapshot total, both IDs verified, both ticks present. A submitted QR proof is closed.
- **Instant booking:** `create_booking_request` on an auto-accept listing goes from new straight to `awaiting_payment`
  (`instant`, owner acceptance from the standing tick) when both IDs are verified and eSewa is on; otherwise the normal
  `requested` path. Job `release_payment_holds` (every 5 minutes) moves an unpaid instant booking to `cancelled` with
  `decline_reason = payment_hold_expired` once `payment_hold_until` has passed and no eSewa attempt is open.
- Job `expire_payment_intents` (every 5 minutes) marks abandoned eSewa attempts expired; a late `COMPLETE` for a booking
  that is no longer payable becomes `refund_due` (no status change).
