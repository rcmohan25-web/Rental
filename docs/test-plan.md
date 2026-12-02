# Test plan and log

**Owner: Smaran.** Levels: unit, SQL (pgTAP), widget, security, integration, manual (see the plan, Section 14).
Definition of done: works on a physical device, handles loading/empty/error states, no analyzer warnings, tests pass, reviewed by the CODEOWNER, merged and listed in the demo script or test log.

## How to run

```
cd packages\rental_core && flutter test      # money rules (reads shared/fixtures/money_cases.json), widgets
cd packages\rental_data && flutter test      # models, fake repositories, Phase 2 fake flow
cd apps\mobile && flutter test               # auth, profile, listings, Explore, Item details, payment, next step, inbox
cd apps\admin_web && flutter test            # admin guard, ID queue, orders, payments, settings values
flutter analyze
dart format --output=none --set-exit-if-changed apps packages
python -B supabase\tests\run_local_regression.py fresh   # SQL, Srijan (Docker + local Supabase)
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

## Test log

| Date | Who | What | Result |
| --- | --- | --- | --- |
| 2026-11-25 | Smaran | Money logic and fixtures on the Dart SDK outside Flutter (15 cases, v0.3 rules) | 0 failures |
| 2026-11-26 | Smaran | `flutter test` in `apps/mobile` on Flutter 3.47.3: 5 passed, 3 failed (small test screen, fixed with a tall test surface) | fix to be re-run |
| 2026-11-27 | Build 0.4 author (Claude) | Money rules with minimum deposit through `money.dart` on the plain Dart SDK (34 checks) and through SQL `calculate_money` on PostgreSQL 16 | 0 failures, 0 mismatches |
| 2026-11-28 | Smaran | `flutter analyze` after merging Mohan's phase 1 PR | No issues found |
| 2026-11-30 | Build 0.5 author (Claude) | Phase 2 migrations and `phase2_regression.test.sql` on PostgreSQL 16 with pgTAP against a **reduced stub** of the earlier schema | 74 of 74 pass; the older suites and the real Phase 0 to 1 chain were **not** run |
| 2026-11-30 | Build 0.5 author (Claude) | Dart of the three zips | **not compiled, not formatted**: no Flutter or Dart SDK in that environment |
| | Smaran | `dart format .`, `flutter analyze`, `flutter test` after applying Build 0.5 | **to do** |
| | Srijan | `python -B supabase/tests/run_local_regression.py fresh` after the patch script (expect 101 + 85 + 40 + 74) | **to do** |
| | All | Phase 2 gate on two phones and Chrome (live) | **to do** |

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
