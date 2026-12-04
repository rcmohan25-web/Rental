# Srijan Bisural: database, security, Supabase repositories, Renter experience

## Role
Owns `supabase/` (single writer of migrations), the Supabase repository implementations, the SQL and security tests,
the Renter side of the mobile app and the data model, security and state machine docs. Wrote the schema, the 19
hardening migrations and the Phase 1 and 2 backend. From Build 0.6 Mohan built the Phase 3 to 5 backend and the
Renter handover, return and earnings screens with access to Srijan's Supabase project; Srijan reviews and owns them.

## Your files

| Area | Files |
| --- | --- |
| Schema and rules | `supabase/migrations/` (Phases 0 to 2 written by you; 3 to 5 by Mohan, reviewed by you), `supabase/seed/`, `supabase/config.toml` |
| Tests | `supabase/tests/` (phase0, corrections, legacy, phase1, phase2 by you; phase3, phase4, phase5_release, security by Mohan), `run_local_regression.py`, `check_concurrent_overlap.py`, `approved_money_cases.json` |
| Edge Functions | `supabase/functions/` (by Mohan, owned by you) |
| Data layer | `packages/rental_data/lib/repositories/supabase/` (every Supabase repository, `supabase_helpers.dart` error mapping) |
| Renter app | `apps/mobile/lib/features/renter_listings/`, `renter_inbox/`, `renter_handover_return/`, `renter_earnings/` |
| Docs | `docs/data-model.md`, `docs/security.md`, `docs/state-machine.md`, `supabase/README.md`, contract (with Smaran) |

## Two-minute walk-through

1. **Rules in the database.** Each status change is one `SECURITY DEFINER` function with an empty `search_path`: it
   checks the caller (`auth.uid()`), account and ID status, the booking state, then changes the row. Clients have no
   update grant on `bookings`.
2. **Double booking.** The `prevent_double_booking` exclusion constraint (`btree_gist`, date ranges) makes two accepted
   bookings of one item on overlapping dates impossible, even under concurrent clicks (`check_concurrent_overlap.py`).
3. **Snapshot.** `create_booking_request` copies the rates, minimum deposit, late settings, price, declared value, every
   computed amount and the three terms versions into the booking; later changes never touch it.
4. **Handover code.** Derived with HMAC from a secret (in Vault) and a nonce; only a hash is stored; the Borrower reads
   it, the Renter types it; wrong attempts are returned (so the counter is kept) and five lock it.
5. **Row level security.** Every table has RLS; private buckets are admin-readable only (and the uploader for payment
   proofs); phone and exact address come only from `get_booking_contact` after verification.

## Questions and answers

- *Why RPCs instead of table updates from the app?* One place for each rule, atomic, audited, impossible to skip from a
  modified app. The security suite proves direct writes fail.
- *How is security tested?* `security_regression.test.sql` runs 74 attacks as `anon` and `authenticated` with real JWT
  claims: self-promotion, reading others' data, skipping terms, guessing codes, admin functions as a user.
- *How are errors shown?* Functions raise a symbolic code (`DATES_TAKEN`); `supabase_helpers.dart` maps it to
  `AppException(code)`; each screen has friendly text.
- *What if a merged migration is wrong?* Never edit it; add a new one (as `20261217020000_phase5_vault_move_fix.sql` did).
  Every PR runs all migrations from scratch (plain PostgreSQL job and Supabase stack job).
