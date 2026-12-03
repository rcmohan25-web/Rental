# Build 0.7 SQL run (3 December 2026, build environment)

Environment: PostgreSQL 16.15 (Ubuntu), a local stand-in for the Supabase `auth` (users, `auth.uid()`, `auth.jwt()` from
`request.jwt.claims`), `storage` (buckets, objects with RLS, `foldername`) and `extensions` (pgcrypto, uuid-ossp) schemas,
roles `anon`, `authenticated`, `service_role`. **pgTAP itself could not be installed here**, so the suites ran on a small
pgTAP-compatible shim (`plan`, `no_plan`, `ok`, `is`, `isnt`, `matches`, `lives_ok`, `throws_ok`, `has_fk`, `finish`, same
TAP output). Fresh database, all **32** files of `supabase/migrations/` applied in order, each in its own transaction (the
Phase 4 migration printed the expected "pg_cron is not available" notice). Then each suite through `psql`, and the output
checked for the plan line, numbering and failures. `seed/seed.sql` was applied afterwards without errors (the new key
`id_photo_retention_days` = 30 passes the validator).

| Suite | Assertions | Failures |
| --- | --- | --- |
| phase0_regression.test.sql | 101 | 0 |
| corrections_regression.test.sql | 85 (79 plus the 6 shared money cases) | 0 |
| phase1_regression.test.sql | 40 | 0 |
| phase2_regression.test.sql | 74 | 0 |
| phase3_regression.test.sql | 129 | 0 |
| **phase4_regression.test.sql (new)** | **153** | 0 |
| **Total** | **582** | **0** |

The earlier suites passing after the Phase 4 migrations shows they changed no Phase 0 to 3 behaviour (including the replaced
`flag_overdue_bookings`, which now also notifies admins), except the late rule approved on 3 Dec 2026: the two assertions
that expected `LATE_RULE_NOT_APPROVED` (phase0 #86, phase3 section C) were updated to the approved behaviour.

Not run here: the Supabase Docker stack with real pgTAP, pg_cron, the Edge Functions (no Deno), Storage HTTP, Realtime.

## Run on the local Supabase stack (to do, Mohan or Srijan)
```
python -B supabase/tests/run_local_regression.py fresh
```
Expected: 101, 85, 40, 74, 129, 153. Paste the output below.
