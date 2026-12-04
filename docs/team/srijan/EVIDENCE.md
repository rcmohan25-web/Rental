# Srijan's evidence

Recorded SQL runs for the backend Srijan wrote, and the runs still owed for the parts he owns.

## 25 Nov 2026, local Supabase Docker PostgreSQL (isolated test databases, none reset)

| Command | Result |
| --- | --- |
| `python -B supabase/tests/run_local_regression.py fresh` | phase0 101, corrections 85; **0 failures** (database `rental_test_20261124185410_45653e`) |
| `python -B supabase/tests/run_local_regression.py legacy` | legacy_after_corrections 10; **0 failures** (populated legacy rows preserved and guarded) |
| `python -B supabase/tests/check_concurrent_overlap.py rental_test_20261124185410_45653e` | pass: concurrent accepts gave one accepted and one overlap-rejected booking; concurrent settlement gave one settlement, one idempotent retry, exactly two ledger rows and one audit row |

## 30 Nov 2026, Build 0.5 build environment
Phase 2 migrations and `phase2_regression.test.sql` on PostgreSQL 16 with pgTAP against a reduced stub of the earlier
schema: 74 of 74 pass (the full chain was not run there).

## 2 Dec 2026, Windows machine (committed with PR #37)

```
python -B supabase/tests/run_local_regression.py fresh
suite=phase0_regression.test.sql assertions=101 failures=0
suite=corrections_regression.test.sql assertions=85 failures=0
suite=phase1_regression.test.sql assertions=40 failures=0
suite=phase2_regression.test.sql assertions=74 failures=0
Isolated test database retained; no database was reset or deleted.
```

The Phase 3 to 5 suites were run in the build environment (725 assertions, 0 failures; see `docs/team/mohan/EVIDENCE.md`).

## To do (record here when done)

| Check | Command | Result |
| --- | --- | --- |
| All 8 suites on the Docker stack | `supabase db reset`, then `python -B supabase/tests/run_local_regression.py fresh` (expect 101, 85, 40, 74, 129, 153, 69, 74) | |
| Concurrency after Phase 2 | `python -B supabase/tests/check_concurrent_overlap.py <database>` | |
| Vault on the dev project | `supabase db push`; the notice "Handover code secret moved to Vault."; Project Settings > Vault | |
| Storage and signed URLs live | upload a payment proof and open it as the Renter (must fail) | |
| Renter tests | `cd apps/mobile && flutter test test/renter_*` | |
