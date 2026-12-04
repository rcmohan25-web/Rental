# Srijan: database, security, Supabase repositories, Renter experience

## Your files

| Area | Files |
| --- | --- |
| Schema and rules | `supabase/migrations/` (Phase 0 to 3 written by you; Phase 4 and 5 by Mohan, reviewed by you), `supabase/seed/` |
| Tests | `supabase/tests/phase0` to `phase3_regression.test.sql`, `run_local_regression.py`; review `phase4`, `phase5_release` and `security_regression` |
| Data layer | `packages/rental_data/lib/repositories/supabase/` (every Supabase repository), `supabase_helpers.dart` (error mapping) |
| Renter app | `apps/mobile/lib/features/renter_listings/`, `renter_inbox/` (accept with the renter terms tick), `renter_handover_return/` (ID check, evidence, code, return, damage), `renter_earnings/` |
| Docs | `docs/data-model.md`, `docs/security.md`, `docs/state-machine.md`, contract proposals |

## Two-minute walk-through

1. **Rules in the database.** Each status change is one `SECURITY DEFINER` function with an empty `search_path`: it
   checks the caller (`auth.uid()`), their account and ID status, the booking state, then changes the row. Clients have
   no update grant on `bookings` at all.
2. **Double booking.** The `prevent_double_booking` exclusion constraint (`btree_gist`, date ranges) makes two accepted
   bookings of one item on overlapping dates impossible, even if two admins click at the same moment.
3. **Snapshot.** `create_booking_request` copies the rates, the minimum deposit, the price, the declared value, every
   computed amount and the three terms versions into the booking; later changes never touch it.
4. **Handover code.** Derived with HMAC from a secret (now in Vault) and a nonce; only a hash is stored; the Borrower
   reads it, the Renter types it; wrong attempts are counted in a returned result (not an exception, so the counter is
   kept), five lock it.
5. **Row level security.** Every table has RLS; private buckets are readable only by admins (and the uploader for
   payment proofs); phone and exact address come only from `get_booking_contact` after verification.

## Questions and answers

- *Why RPCs instead of letting the app update tables?* One place for each rule, atomic, audited, impossible to skip from
  a modified app. The security suite proves the direct writes fail.
- *How do you test the security?* `security_regression.test.sql` runs 74 attacks as `anon` and `authenticated` with real
  JWT claims: self-promotion, reading others' data, skipping terms, guessing codes, admin functions as a user.
- *How are errors shown to users?* Functions raise a symbolic code (`DATES_TAKEN`); `supabase_helpers.dart` maps it to
  `AppException(code)`; each screen has friendly text for its codes.
- *What happens if a migration is wrong after merge?* Never edit it; write a new one. Migrations are checked from
  scratch on every PR (plain PostgreSQL job and the Supabase stack job).
