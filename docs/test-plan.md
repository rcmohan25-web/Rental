# Test plan and log

**Owner: Smaran.** Levels: unit, SQL (pgTAP), widget, security, integration, manual (see the plan, Section 14).
Definition of done: works on a physical device, handles loading/empty/error states, no analyzer warnings, tests pass, reviewed by the CODEOWNER, merged and listed in the demo script or test log.

## How to run

```
cd packages\rental_core && flutter test      # money rules (reads shared/fixtures/money_cases.json), widgets
cd packages\rental_data && flutter test      # models, fake repositories, Phase 2 fake flow
cd apps\mobile && flutter test               # auth, profile, listings, Explore, Item details, payment, next step, inbox
cd apps\admin_web && flutter test            # admin guard, ID queue, orders, payments, settings values, cases, ledger, users
flutter analyze
dart format --output=none --set-exit-if-changed apps packages
python -B supabase\tests\run_local_regression.py fresh   # SQL on the Supabase Docker stack (Srijan)
python3 -B tools/sql_standalone/run_standalone.py --seed  # SQL on plain PostgreSQL, no Docker (827 assertions)
```

## Test inventory

| Area | File | What it proves |
| --- | --- | --- |
| Money | `packages/rental_core/test/money_test.dart` | Every case in `money_cases.json` (14 breakdown cases, 6 late-fee cases). Worked example 3 days x NPR 3,500, declared 160,000: fee 10,500, deposit 32,000, commission 1,050, earning 9,450, Borrower pays 42,500. Minimum deposit: `deposit = max(20% of declared value, minimum)`. Half-up rounding, inclusive days, invalid input. |
| Money, SQL parity | `shared/fixtures/money_cases.json` and `supabase/tests/phase1_regression.test.sql` | The same minimum cases must give the same numbers in `rental_private.calculate_money` |
| Late fee (provisional) | `money_test.dart`, `money_cases.json` `lateFee` | NOT approved (grace, rounding, cap); documents the current assumption only. |
| Models | `packages/rental_data/test/models_test.dart`, `min_deposit_models_test.dart` | Schema-shaped rows readable, money with paise refused, rates round trip, settings rows, `blocksDates` equals the overlap constraint. |
| Fake repositories | `fake_repositories_test.dart`, `min_deposit_models_test.dart` | Pagination, filters, `create_booking_request` rules and error codes, minimum deposit snapshotted. Since Build 0.5 the booking fake runs on the shared `FakeBookingStore`. |
| **Phase 2 fake flow** (Build 0.5) | `packages/rental_data/test/borrower_payment_flow_test.dart` | Request, admin approve, payment proof, admin verify, handover code and contact unlock on one shared store; payment needs tick, reference and proof; a rejected payment returns to awaiting payment with its reason; the watch stream follows store changes. |
| Identity and listings (Mohan, Srijan) | `identity_fakes_test.dart`, `listing_fakes_test.dart` | Sign-up, ID submit, admin approve or reject, listing rules. |
| Terms checkbox | `packages/rental_core/test/terms_checkbox_test.dart` | Reports the tick, shows the honesty line, optional read link and error, disabled box ignores taps. |
| Explore screen | `apps/mobile/test/explore_screen_test.dart` | List shows items, category chip filters, empty state. |
| Item details | `item_details_screen_test.dart`, `item_details_live_mode_test.dart` | Price and deposit shown separately, booked dates, unknown item, no-item state; deposit uses the minimum; no send button when requests are switched off. |
| **Next step logic** (Build 0.5) | `apps/mobile/test/next_step_test.dart` | Every status has a next step, only awaiting payment offers Pay, a rejected payment explains why, an auto-declined request says the dates went elsewhere. |
| **Payment screen** (Build 0.5) | `apps/mobile/test/payment_screen_test.dart` | Submit stays disabled until reference, photo and the terms tick are done, then the booking becomes payment_submitted. |
| **Phase 2 SQL** (Build 0.5, Srijan) | `supabase/tests/phase2_regression.test.sql` | 74 assertions: retry key, accept and auto-decline, cancel, blocked dates, admin approve and decline, proof and channel, verify and reject, handover code (hash only, borrower only, reset), contact gate, read RPCs, audit. |
| **Phase 3 fake flow** (Build 0.6) | `packages/rental_data/test/phase3_fakes_test.dart` | Code with five tries, lock and admin reset; receipt (a concern needs a note); return; settle; refund and payout marking; damage case with a deduction of the whole deposit and the claim above it; late return needs a decision; overdue case; users search and suspension; database ledger kinds and numeric strings parsed. |
| **Borrower receipt and refund** (Build 0.6) | `apps/mobile/test/borrower_handover_test.dart` | Handed over asks to confirm receipt first; refund due, refunded (with reference) and "no refund" after a deduction; reporting a problem stores the note. |
| **Renter handover and earnings** (Build 0.6) | `apps/mobile/test/renter_handover_test.dart` | Record handover stays disabled until photos, checklist and code are there; a wrong code shows "4 tries left" and changes nothing; the right code hands over; earnings show on hold, due and paid. |
| **Admin cases, ledger, users** (Build 0.6) | `apps/admin_web/test/cases_ledger_users_test.dart` | The damage case shows ID and face photos and the Borrower concern and opens a dispute with a note; settling a smooth return makes earning and refund due; recording a payout needs a reference; suspending a user needs a reason. |
| **Phase 3 SQL** (Build 0.6, Srijan) | `supabase/tests/phase3_regression.test.sql` | 129 assertions: handover evidence before code, wrong code counted and kept, lock at five, admin reset, single-use code, receipt, return (note for an issue), damage, settle and idempotent re-settle, dispute, escalation after the legal period, deduction limits, claim above the deposit, late return, overdue job, non-return, payout marking, read RPCs, privileges, audit. |

## Where results are recorded

- Dated test runs: each member's `docs/team/<member>/EVIDENCE.md` (the old log of this file moved there in Build 0.9).
- Release manual matrix and automated summary: `docs/release/test-log.md`.

## Manual checklist, Explore and Item details (fake data, then live)

- [✓] Explore loads with a spinner, then shows 12 items; scrolling to the bottom shows no duplicates.
- [✓] Search narrows the list after a short pause; clearing it restores the list.
- [✓] Category chips, filter sheet (area, price, sort) and "Reset" work; the badge on the filter button shows the count.
- [✓] No match shows "No items found" and "Clear filters" works.
- [✓] Item details shows price per day and the refundable deposit separately.
- [✓] Minimum deposit shows when 20% of the value is lower.
- [✓] Choosing dates that overlap "Already booked" shows the error and clears the selection (fake mode).
- [✓] Choosing 3 free days of the camera shows NPR 10,500 + NPR 32,000, total NPR 42,500.
- [✓] ID gate: signed in without an ID, tapping "Send rental request" shows "Submit your ID first".
- [✓] Tapping "Send rental request" twice quickly creates one request (fake mode).
- [✓] Text scale 130% and a small phone: no overflow.

## Manual checklist, Phase 2 (Build 0.5)

Fake mode (one phone, no keys):
- [ ] Send a request for a Prasanta item (item-1, 2, 3 or 8...). Bookings shows it as "Requested" with "Waiting for the Renter".
- [ ] Listings > inbox icon > the request appears; Accept needs the renter terms tick; after Accept the booking becomes "Accepted, waiting for Sapati".
- [ ] A second request for overlapping dates on the same item is declined when the first is accepted ("Another request for these dates was accepted first").
- [ ] Cancelling a pending request works; cancelling again is refused.

Live mode (two phones and Chrome, keys set, seed and demo seed loaded):
- [ ] Request through payment_verified: request (Borrower), accept with terms tick (Renter), approve order (admin, or auto when both IDs are checked and auto approve is on), pay with QR, proof and borrower terms tick (Borrower), verify payment (admin), handover code visible only to the Borrower.
- [ ] Before verification the Borrower sees no phone number and no exact address; after it, both appear. The Renter's inbox never shows a phone number.
- [ ] Wrong amount at verification shows the amount message; reject with a reason returns the booking to awaiting payment and the Borrower sees the reason and can pay again.
- [ ] Change commission in Platform settings after a request exists: the old booking keeps its numbers, a new request uses the new rate.
- [ ] Publish new borrower terms: an existing booking still shows its old version, a new request snapshots the new one.
- [ ] Double tap on "Send rental request" and on "Submit payment proof" creates one request and one proof.
- [ ] Slow network and airplane mode on the payment screen show an error, not a crash.

## Manual checklist, Phase 3 (Build 0.6, live)

- [ ] Admin verifies a payment; the Borrower sees the code; the Renter opens Listings > Handovers and returns > Hand over.
- [ ] Record handover stays disabled until 1+ item photos, the face photo, the ID photo, all five checklist lines and six digits.
- [ ] A wrong code shows the tries left; after five the Renter sees "Handover code locked" and the admin sees "Handover code locked" in Disputes > Handover and codes; Reset gives the Borrower a new code.
- [ ] The right code moves the booking to Handed over on both phones; the Borrower then sees "Confirm receipt".
- [ ] "Report a problem" needs a note and shows up in the admin case as a Borrower concern.
- [ ] The Renter records the return: "There is an issue" needs a note, then offers Report damage (photos, amount).
- [ ] A smooth on-time return appears in Settlement > Ready to settle; Settle makes earning and refund due; Record payout needs a reference; the Borrower sees "Deposit refunded" with the reference; the Renter sees Paid in Earnings.
- [ ] A late return is refused by Settle and decided in Disputes (no deduction or an amount).
- [ ] Damage case: Open dispute, compare photos, Close with a deduction of the whole deposit; the claim above the deposit shows as "Claim to recover offline"; the Borrower sees "No refund due" and the deducted amount, never the admin note.
- [ ] Users: search, suspend with a reason; the suspended user cannot send a request; Reactivate.

## Automated, Build 0.7 (Phase 4)

- `supabase/tests/phase4_regression.test.sql` (153 assertions, including the shared late-fee fixtures): jobs (expiry, reminders and their idempotency, overdue, escalation due), notification centre, reviews, reports, favourites, overview, analytics, audit log, account deletion, retention, privileges.
- `packages/rental_data/test/phase4_test.dart`: JSON of every Phase 4 RPC shape and the rules of every Phase 4 fake.
- `apps/admin_web/test/phase4_admin_test.dart`: overview and "Run checks now", report decision with pausing, analytics, audit log, payout with screenshot.
- `apps/mobile/test/phase4_mobile_test.dart`: notification text and routes, notification centre "Mark all read", rating a completed booking, reporting a listing, account deletion confirmation and refusal.

## Manual checklist, Phase 4 (Build 0.7, live)

- [ ] Admin overview shows "Runs automatically (pg_cron)" on Supabase and the last run of each check within the hour.
- [ ] Make a request and wait past `request_expiry_hours` (or set it to 1 for the test): the request becomes Expired on both phones and both get a notification.
- [ ] A handed-over booking ending tomorrow: both phones get "Return due tomorrow" once (Run checks now twice: still one).
- [ ] The bell shows the unread count and updates live when a status changes; Mark all read clears it.
- [ ] Complete a booking: the Borrower rates the Renter and the Renter rates the Borrower (Earnings > Rate the Borrower); a second rating is refused; the item shows the average and the first name.
- [ ] Report a listing from item details; the admin sees it in Reports, actions it with "Pause the listing"; the listing leaves Explore; the reporter gets "Report reviewed"; the owner sees nothing about who reported.
- [ ] Save a listing with the heart; it appears in Profile > Saved listings; pause it as the Renter: it disappears.
- [ ] Delete account with a booking in progress: refused with the reason. Without one (and no payout due): signed out; the admin sees "Deleted user" in Users; the ID photos are gone from the `kyc` bucket; the auth user is gone.
- [ ] Settle a smooth booking, set the ledger `created_at` back (SQL editor, test project only) or wait the retention period, run the Retention job workflow: the face and ID photos are deleted from the `handover` bucket; the admin case page shows them as not loadable; the overview lists the purge run.
- [ ] Record a payout with a screenshot: the file is in `payment-proof/<admin>/payouts/`.
- [ ] Late return (approved rule): a booking returned 10 hours after end date + grace appears in Settle flagged late; Settle moves one day's fee (daily price x 1.5, at most the deposit) from the Borrower refund to the Renter earning; the Borrower sees the deducted amount.
- [ ] Airplane mode on a tab screen: the orange "You are offline" bar appears within about 15 seconds and disappears when back online.

## Automated, Build 0.8 (Phase 5, release)

| Area | File | What it proves |
| --- | --- | --- |
| Release SQL | `supabase/tests/phase5_release.test.sql` (69) | Privileges of the new functions; the handover secret from the table, from a stand-in Vault (same codes and verifiers), Vault winning, Vault alone, none (`CODE_SECRET_MISSING`); `min_app_version` and `service_notice` validation, audit and `get_app_status` (anon); "My accepted terms" for each party, filter, outsider and signed-out refusals, archived text kept after a new version; legal review rules and audit; the go-live checklist and that each check detects a planted fault |
| Security | `supabase/tests/security_regression.test.sql` (74) | The plan's whole section 14 security list, run as the real `anon` and `authenticated` roles (see `docs/security.md`, "Security test suite") |
| Standalone SQL runner | `tools/sql_standalone/run_standalone.py` | All 36 migrations from scratch and all 10 suites on plain PostgreSQL: 827 assertions |
| Release data layer | `packages/rental_data/test/phase5_release_test.dart` | Version comparison, `needsUpdate`, JSON of the three new RPCs, fake release rules, terms history per role, the shared fake status |
| Whole lifecycle | `packages/rental_data/test/release_lifecycle_test.dart` | Request to payout on one store through the repository calls of the three apps: both ticks, approval, wrong amount refused, code, handover evidence, receipt, return, settlement with two ledger lines, payouts recorded, both ratings, accepted terms, notifications |
| Mobile | `apps/mobile/test/phase5_mobile_test.dart` | Update bar for an old build, notice bar, a failing status call shows nothing; accepted terms list and empty state; `pdfSafe`; the PDF starts with `%PDF-`; About |
| Admin | `apps/admin_web/test/phase5_admin_test.dart` | Release checks summary and lines; recording a legal review; minimum version validated and saved |
| Integration (device) | `apps/mobile/integration_test/app_smoke_test.dart` | The real app on a phone in fake mode: log in, Explore, item, every tab, About, Terms you accepted |

```
cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device id>
python3 -B tools/sql_standalone/run_standalone.py --seed        # plain PostgreSQL, no Docker
```

## Manual checklist, release (Build 0.8)

The full release matrix (35 rows, two phones and Chrome) is `docs/release/test-log.md`; it replaces the per-phase
lists above for the final pass.

## Automated, Builds 1.3 to 1.6

| Where | What |
| --- | --- |
| `supabase/tests/build13_esewa_gateway.test.sql` (49) | intent amount from the snapshot, double tap = one intent, forged / pending / wrong-amount / replayed callbacks, verification without an admin, QR proof closed, admin list, expiry job |
| `supabase/tests/build14_auto_accept_delivery.test.sql` (69) | delivery money cases (mirror of the `delivery` fixtures), snapshot immutability, auto-accept switch and standing tick, instant path, online only, address gate for the Renter, ADDRESS_REQUIRED, admin total with delivery, 30-minute hold |
| `supabase/tests/build15_trust_chat.test.sql` (64) | avatars, legal name, trust badges, masking, chat RLS (strangers, anon), retries, reports and moderation, plain text after payment, review hiding |
| `supabase/tests/build16_operations.test.sql` (16) | release checks unchanged, service status only for the service role, job-failure alert, no personal data, bucket manifest |
| `supabase/functions/_shared/esewa_test.ts` (7, `deno test`) | HMAC against an independent implementation, form fields, forged callbacks, status parsing |
| `packages/rental_core/test/money_test.dart` | `delivery` fixtures |
| `packages/rental_data/test/build13_16_test.dart` | fakes and JSON for eSewa, delivery, auto-accept, chat, moderation, trust |
| `apps/mobile/test/build13_16_mobile_test.dart`, `apps/admin_web/test/build13_16_admin_test.dart` | eSewa form page, chat masking, eSewa list, moderation, new settings |
| `supabase/tests/build17_rental_agreement.test.sql` (25) | not ready before payment, both parties and the admin see the same frozen agreement, legal name and totals, fingerprint check, later changes do not alter it, no direct table access, strangers and signed-out refused, admin print audited |
| `packages/rental_data/test/build17_test.dart` | agreement JSON, fake rules (not ready, frozen, verify), the PDF builds, character mapping |
| `packages/rental_core/test/refresh_widgets_test.dart` | refreshed theme keeps the brand and the button contrast rule, floating bar labels and taps, bottom form panel |
| `apps/mobile/test/build17_mobile_test.dart`, `apps/admin_web/test/build17_admin_test.dart` | agreement screen (not ready, both parties, PDF actions), admin agreements page, admin login without photo |

## Manual checklist, Builds 1.3 to 1.6 (live, two phones and Chrome)

1. eSewa test payment verifies a booking without an admin; a double tap creates one attempt (admin list).
2. Cancel on the eSewa page: the booking stays "awaiting payment"; "Check payment status" says cancelled.
3. Renter turns auto-accept on; a request goes straight to "Pay now"; unpaid for 30 minutes it is cancelled.
4. Borrower pins an address; the Renter sees it only after payment, with "See on Google Maps".
5. Chat: a phone number is masked before payment and shown after; a stranger's link to `/chat/<id>` shows an error.
6. Report a message; the admin hides it; both phones show "Removed by Sapati".
7. Daily operations check run from Actions; bucket backup artifact downloads and decrypts.
8. Build 1.7: the agreement PDF prints from the phone and the admin panel with both signature lines; the fingerprint
   check says "It matches"; the screens match the approved mockups (font, floating bar, Explore header, bottom forms,
   admin login).
