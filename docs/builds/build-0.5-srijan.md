# Build 0.5, Srijan (Phase 2: payment and handover-code backend, Supabase repositories, renter inbox)

**Merge order: THIRD, after Mohan's and Smaran's zips** (it replaces `backend.dart` and the `renter_ops.dart` placeholder, and implements their interfaces).
Branch: `feature/phase2-backend`. Label the PR `phase-2`. The SQL can also go as its own PR first (`feature/phase2-sql`); it does not need the Dart zips.

## What this build delivers
**Database (additive)**
- `20261127010000`: payment channel, `admin_verify_payment`, handover code (table, secret, derivation, `get_handover_code`, `admin_reset_handover_code`).
- `20261127010100`: idempotent `create_booking_request` wrapper, `renter_decide_booking` with item-first locking and auto-decline of overlapping requests, `admin_approve_order` decline path, `cancel_booking`, `get_blocked_dates`, realtime for `bookings`.
- `20261127010200`: `get_booking_contact`, `get_active_terms`, `list_renter_inbox`, `admin_list_bookings`.
- `supabase/tests/phase2_regression.test.sql` (74 assertions) and `apply_build_0_5_patches.py` (run once: adds the suite to the runner and adapts three lines of older tests, see below).

**Dart data layer** (`packages/rental_data`)
- Supabase repositories: bookings (with realtime), Borrower payments (proof upload to `payment-proof/<user>/<booking>/`), Renter bookings, admin orders, admin payments (signed proof URLs), admin settings, admin terms; the barrel.
- `RenterBookingRepository` interface and `FakeRenterBookingRepository` (on Mohan's shared store).
- `backend.dart` final: every Phase 2 factory is live when keys are set, fakes otherwise.

**Mobile** (`renter_inbox`): inbox with one card per request (Borrower first name only, what the Renter earns), Accept with the ID gate and the renter terms tick sheet, Decline with an optional reason.

**Docs:** `docs/data-model.md`, `docs/security.md`, `supabase/PHASE2_STATUS.md`, `docs/proposals/contract-v1.2-phase2.md` (the `contract-change` PR text), renter_inbox README.
**Tests (Dart):** `renter_and_json_test.dart` (fake Renter rules, JSON shapes of the new RPC results), `renter_inbox_test.dart`.

## Changes to existing behaviour (read before merging)
1. `submit_payment_proof` gains `p_channel` (contract order). The patch script adds `'esewa'` to the two calls in `phase0_regression.test.sql`.
2. `admin_approve_order(..., FALSE, reason)` now cancels the order. The patch script replaces the one test that expected the old refusal.
3. In `check_concurrent_overlap.py` the losing concurrent accept now fails with INVALID_STATE (its request was auto-declined first); the patch accepts both codes.

## Checked here, and what was not
- **Run:** the three migrations and `phase2_regression.test.sql` on PostgreSQL 16 + pgTAP against a **reduced stub** of the earlier schema: 74 of 74 pass. The patch script was run twice on copies of the exact lines it changes (patches, then reports "already patched").
- **Not run:** the full migration chain, the older suites after the patch, `check_concurrent_overlap.py`, anything against a real Supabase project (storage upload, signed URLs, realtime, the PostgREST error message for `RAISE EXCEPTION`), and all Dart (no Flutter SDK). Run `python -B supabase/tests/run_local_regression.py fresh` (expect 101 + 85 + 40 + 74, 0 failures) and `flutter analyze` / `flutter test`, then tell me the result.

## Done when (Srijan's gate)
Migrations apply from scratch, the runner is green, and with `env/dev.json` the full path works: request (Borrower), accept with tick (Renter), approve (admin, or auto), pay with proof and tick (Borrower), verify (admin), handover code visible to the Borrower only. Put the runner log in `docs/evidence/`.
