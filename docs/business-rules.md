# Business rules

What Rental promises and how it calculates. `docs/api-contract.md` turns each rule into exact fields and functions. A rule
changes only on the owner's decision; update this file, the contract and the terms together.

## 1. Principles

| # | Question | Decision |
| --- | --- | --- |
| 1 | How is Rental built and run? | Flutter apps on Supabase, with an admin panel for Sapati staff. |
| 2 | Commission, deposit, late fee, legal period | All are **admin-set values** in `app_settings`. The deposit is a **percentage of the declared value** (`deposit_rate`) with a **fixed minimum** (`min_deposit_amount`). |
| 3 | Does the Owner pay a fee? | **No.** Sapati earns `commission_rate` of the rental fee. |
| 4 | Payment channels and account | **eSewa, Khalti or bank transfer**, one **static QR** each, always to the **Sapati company account**. |
| 5 | ID before the first request? | **Yes, for everyone.** Submit, an admin verifies or declines, the request moves ahead once both parties are verified. |
| 6 | Who reviews the terms wording? | **Sapati's legal team.** |

## 2. Approved values

| Setting | Value | Approved |
| --- | --- | --- |
| `deposit_rate` | 20% (`0.2000`) | 24 Nov 2026 |
| `commission_rate` | 10% (`0.1000`) | 24 Nov 2026 |
| `late_fee_multiplier` | 1.5 | 24 Nov 2026; applied since 3 Dec 2026 |
| `id_photo_retention_days` | 30 | 3 Dec 2026 |
| Reminder timing | pay within 12 hours of approval; request expiry warning 6 hours before | 3 Dec 2026 |

Every other setting is set by an admin (dev and demo values in `supabase/seed/seed.sql`). Changes apply to new requests only.

## 3. Money

```
days = end - start + 1 (inclusive, Kathmandu dates)      rental_fee = days x daily_price
deposit    = max( round_half_up(declared_value x deposit_rate), min_deposit_amount )
commission = round_half_up(rental_fee x commission_rate)
renter_earning = rental_fee - commission + delivery_fee   borrower_pays = rental_fee + deposit + delivery_fee
```
The Owner sets a delivery fee per listing (0 to NPR 100,000); the Renter pays
it; the Owner keeps all of it (no commission). It is snapshotted with the request.

Example: 3 days at NPR 3,500 (fee 10,500), declared value 160,000 (deposit 32,000), commission 1,050, the Owner earns
9,450 and the Renter pays **42,500**. With an illustrative minimum of NPR 1,000, an item declared at 2,000 has a deposit
of 1,000 (20% would be 400). `min_deposit_amount` may not exceed `min_declared_value` (`admin_update_setting` refuses).
The formula lives only in `packages/rental_core/lib/money/money.dart` and the SQL calculator, checked on shared fixtures.

## 4. Payments

**eSewa only** as a gateway, in **test mode** (no real money). An eSewa payment of the
exact total verifies the booking without an admin; the server asks eSewa's status API, never trusts the app. Khalti and
bank keep the QR with proof and the admin check. No cash. Payouts and refunds stay manual; an eSewa payment that
arrives for a booking that cannot take it is marked "refund due" for a manual refund.

The Renter scans the static QR, pays `fee + deposit`, picks the channel, uploads the screenshot and reference, and ticks
the renter terms. An admin compares the amount with the snapshot and verifies or rejects with a reason. QR images are
in `apps/mobile/assets/payment_qr/`. Every payment screen shows `HonestyTexts.manualPayment`.

## 5. ID rule

An ID must be **submitted** before a Renter's first request, before an Owner publishes a listing or accepts a request
(`KYC_REQUIRED`). An admin verifies or declines it; a declined user sees the reason and may resubmit. A booking reaches
payment **only when both parties are verified**. At handover the Owner compares the Renter's original ID and
photographs it; the terms state that misusing another person's ID is punishable by law (wording reviewed by Sapati legal).

## 6. Privacy

Phone numbers, the Renter's delivery address and pin, and the verified legal name stay hidden until the payment is
verified (server-gated). Chat is open from the request on; until payment verification phone numbers, e-mail addresses
and links are masked. The handover code has
six digits, is shown only to the Renter and locks after five wrong tries.

## 7. Settlement

| Outcome | How it is decided | Money |
| --- | --- | --- |
| Smooth | Returned by the deadline, no issues, no concern, no damage report. Admin clicks **Settle**. | Owner earning = snapshot; full deposit refund. Both **due**. |
| Late | Returned after the deadline. `settle_booking` applies the late-return rule (section 8). | Fee moves from the refund to the Owner earning. |
| Damage or concern | Admin opens a dispute, compares pickup and return evidence, closes **with or without a deduction**. | Deduction 1 to the deposit, to the Owner. Above the deposit is `recoverable_amount`, recorded only. |
| Non-return | The overdue job sets `disputed` after the end date + grace; earning on hold. After `legal_action_period_days` the admin may **escalate** (offline legal process) and close with a deduction. | `recoverable_amount` = declared value minus the deduction, recorded only. |

- Sapati's commission is always the snapshot amount; deductions never change it.
- Every decision needs a note and is audited; the parties see the decision and amount, never the note.
- Payouts and refunds are paid **outside the app**; the admin records the reference (and optionally a screenshot) and the payee is notified.

## 8. Late returns

| Part | Rule |
| --- | --- |
| Deadline | End of the end date in Kathmandu + `return_grace_hours` (24). Back by then: not late. |
| Late days | Every started 24 hours after the deadline is one day (10 hours = 1; 24 h 1 min = 2). |
| Fee | late days x agreed daily price x `late_fee_multiplier` (1.5), half up to whole NPR. |
| Cap | Never more than the deposit; the excess is `recoverable_amount`, never charged. |
| Where it goes | From the deposit refund to the Owner earning. |
| Snapshot | Multiplier and grace are copied into each new booking. |
| Who | `settle_booking` (admin clicks Settle), recorded as a `deduct` decision with a note. A late return with damage or a concern still goes to Disputes. |

Same numbers in Dart (`Money.lateDays`, `Money.lateFee`), SQL (`rental_private.late_fee`) and the fixtures.

## 9. Account deletion

Refused while a booking is in progress (accepted to returned), a case is open, or a payout or refund is due or on hold.
Otherwise the profile is anonymised ("Deleted user"), private data and ID files are erased, listings are soft-deleted;
bookings, ledger and audit rows are kept. Admins cannot delete themselves.

## 10. Release rules

| Rule | Decision |
| --- | --- |
| Minimum app version | `min_app_version`; older apps show a red "please update" bar but keep working. Seeded `1.0.0`. |
| Service notice | `service_notice` (≤ 280 characters, empty = none), a blue bar for every user. |
| Legal review | Sapati legal approves each published terms version; an admin records it in Release checks. Users still see "Prototype terms, not legal advice". |
| Accepted terms | Users can re-read, share as PDF and print the exact versions they accepted. |
| Release channel | Signed APKs on the GitHub release page; admin panel on Cloudflare Pages. Google Play is on the roadmap. |

## 11. Open points

Escalation stays a manual admin decision; ratings are final once sent; e-mail confirmation is off today and comes on in milestone 2.0 of the
roadmap. Rules for cancelling after payment do not exist yet (milestone 2.2).

## 12. Delivery, auto-accept, chat, trust and operations

| Topic | Rule |
| --- | --- |
| Delivery | The Owner delivers to the Renter's address and collects it there. Pick-up by the Renter is removed for now. A delivery address is needed before paying (`delivery_address_required`, on). |
| Auto-accept | Per listing with "apply to all". The Owner ticks the owner terms once per version (standing tick). Instant bookings skip the admin approval (both IDs verified), are paid with eSewa only, and wait **30 minutes** (`payment_hold_minutes`) before the dates are released. |
| Chat | From the request on; contact details masked until payment is verified; reports go to admins. |
| Prohibited items | A title with a word from the list cannot be published. An admin keeps the list; it is a draft until the setting `prohibited_items_approved` is on. Listings that were public before a change stay public. |
| Complaints | Anyone with an account, also a suspended one, can send one and gets a number and a deadline (`complaint_response_days`, 15 until a lawyer confirms it). At most 5 open at once. An admin answers in writing; a closed complaint stays closed. Money and damage of a booking stay with Disputes. |
| Trust | "ID verified" means checked by an admin; the legal name is the name on the checked ID, entered by an admin. Badges: ID verified, phone added, 5+ rentals, top rated (4.5 from 3+ reviews). |
| Operations | Free tiers during development: daily operations check with an issue as the alert, weekly encrypted bucket backup, Sentry free tier without personal data, an enforced content security policy on the admin panel. |

## 13. Marketplace modes

| Mode | What Sapati does |
| --- | --- |
| **Managed Rental** (active) | Everything above: request, payment, deposit, handover, return, settlement, disputes |
| **Peer-to-Peer** (built, not switched on) | Shows listings and lets the two people talk. No payment, deposit, commission or handover code |

- One mode is active for everyone. An admin with the permission switches it, always with a reason, and every switch is recorded.
- A switch changes only what can begin. Running bookings finish as Managed Rental, with their deposit and settlement.
- Peer-to-Peer cannot be switched on before its own terms are published.
- **Before the first message** in Peer-to-Peer a person needs an ID and a phone number (the same rules as for a request) and
  accepts the Peer-to-Peer terms, once per version. Only a Renter can begin; an Owner cannot write to strangers.
- **Protection:** 10 new conversations a day, 20 messages a minute, blocking, and reports of a message, a listing or a person.
  A block also stops new rental requests between the two, but not the chat of a running booking.
- No star ratings from Peer-to-Peer: nothing proves that a rental took place.

Cases that are easy to get wrong:

| Case | What happens |
| --- | --- |
| Switch to Peer-to-Peer with requests waiting | They can still be accepted, declined, paid and settled |
| Switch back to Managed Rental | Open conversations go on; new ones cannot begin |
| Auto-accept, delivery fee, deposit | Kept on the listing, hidden in Peer-to-Peer, used again after a switch back |
| Declared value | Needed to publish in both modes, so a switch never leaves a listing without it |
| Listing paused or deleted | Its conversations stay usable; no new one begins |
| Person suspended | Cannot begin or send; others can still read |
| The mode changes while a listing is open | Nothing is sent. The app says so and shows what is possible now |
| App older than 1.1.0 in Peer-to-Peer | Browses normally, but a request ends in a general error. So raise the minimum app version before the first switch |
