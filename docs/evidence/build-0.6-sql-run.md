# Build 0.6 SQL run (3 December 2026, build environment)

Environment: PostgreSQL 16.15 (Ubuntu), pgTAP from the Ubuntu package, a local stand-in for the Supabase
`auth` (users, `auth.uid()` from `request.jwt.claims`), `storage` (buckets, objects with RLS, `foldername`) and
`extensions` (pgcrypto, uuid-ossp) schemas, roles `anon`, `authenticated`, `service_role`. Fresh database, all 28
files of `supabase/migrations/` applied in order, each in its own transaction. Then each suite through `psql`, and
the output checked with `check_tap()` from `supabase/tests/run_local_regression.py` (plan line and numbering).

| Suite | Assertions | Failures |
| --- | --- | --- |
| phase0_regression.test.sql | 101 | 0 |
| corrections_regression.test.sql | 79 (the runner adds the 6 shared money cases: 85) | 0 |
| phase1_regression.test.sql | 40 | 0 |
| phase2_regression.test.sql | 74 | 0 |
| phase3_regression.test.sql | 129 | 0 |
| **Total** | **423** | **0** |

This is not the Supabase Docker stack. Srijan: run `python -B supabase/tests/run_local_regression.py fresh` on the
real local stack and paste its output below.

## Srijan's run on the local Supabase stack
(to do)
