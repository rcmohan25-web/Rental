# Build 0.8 SQL run (4 December 2026, build environment)

Environment: PostgreSQL 16.15 (Ubuntu), the stand-in for the Supabase service schemas and the pgTAP shim of
`tools/sql_standalone/` (committed in this build, so anyone can repeat the run without Docker). A fresh database, all
**33** files of `supabase/migrations/` applied in order, each in its own transaction (the Phase 4 migration printed
"pg_cron is not available", the Phase 5 migration "Supabase Vault is not available here", both expected), then every
suite through `psql`, with the TAP output checked for failures, numbering, the plan line and the expected count.
`seed/seed.sql` applied afterwards without errors.

Command: `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed`

```
33 migrations applied
phase0_regression.test.sql: 101 assertions, OK
corrections_regression.test.sql: 85 assertions, OK
phase1_regression.test.sql: 40 assertions, OK
phase2_regression.test.sql: 74 assertions, OK
phase3_regression.test.sql: 129 assertions, OK
phase4_regression.test.sql: 153 assertions, OK
phase5_release.test.sql: 69 assertions, OK
security_regression.test.sql: 74 assertions, OK
seed.sql applied
TOTAL 725 assertions, 0 failures
```

| Suite | Assertions | Failures |
| --- | --- | --- |
| phase0_regression | 101 | 0 |
| corrections_regression (79 + 6 shared money cases) | 85 | 0 |
| phase1_regression | 40 | 0 |
| phase2_regression | 74 | 0 |
| phase3_regression | 129 | 0 |
| phase4_regression | 153 | 0 |
| **phase5_release (new)** | **69** | 0 |
| **security_regression (new)** | **74** | 0 |
| **Total** | **725** | **0** |

The earlier suites passing after the Phase 5 migration shows the code-secret change (plpgsql functions reading
`rental_private.handover_secret()`) and the new `validate_setting` changed no earlier behaviour: every handover code,
verifier and setting assertion of Phases 2 to 4 is unchanged.

Also checked on the same kind of database: `seed.sql`, `demo_seed.sql` and `demo_scenario.sql` with the five demo
accounts: six bookings at awaiting_payment, payment_submitted, payment_verified, returned, returned with a damage report
and completed (rated); a second run of the scenario changed nothing. `admin_release_status()` as the demo admin: 8 OK,
3 warnings (terms not reviewed, no pg_cron, no Vault: expected outside Supabase). `docs/rpc-reference.md` was
generated from this database (61 functions callable by the apps, 3 service-only).

Not run here: the Supabase Docker stack with real pgTAP, pg_cron, Vault, Storage HTTP, Realtime, the Edge Functions.

## Run on the local Supabase stack (to do, Mohan or Srijan)
```
python -B supabase/tests/run_local_regression.py fresh
```
Expected: 101, 85, 40, 74, 129, 153, 69, 74. Paste the output below.
