# Standalone SQL checks (no Docker)

Runs every migration in `supabase/migrations/` and every pgTAP suite in `supabase/tests/` on a plain PostgreSQL 15+
server. It checks the SQL where the Supabase CLI stack is not available (a laptop without Docker, the fast CI job in `.github/workflows/db-ci.yml`).

| File | What it is |
| --- | --- |
| `supabase_standin.sql` | Minimal stand-in for the Supabase service schemas: roles `anon`, `authenticated`, `service_role`; `auth.users`, `auth.uid()`, `auth.jwt()`; `storage.buckets`, `storage.objects` (RLS on) and `storage.foldername()`; `extensions` with pgcrypto and uuid-ossp; the `supabase_realtime` publication. Never used in a deployment. |
| `pgtap_shim.sql` | A pgTAP-compatible shim with only the functions the suites use (`plan`, `no_plan`, `ok`, `is`, `isnt`, `matches`, `lives_ok`, `throws_ok`, `has_fk`, `finish`) and the same TAP output. Installed as an extension named `pgtap` only when real pgTAP is missing. |
| `rpc_reference.py` | Rewrites Appendix A of `docs/api-contract.md` from a database kept with `--keep`: `python3 -B tools/sql_standalone/rpc_reference.py rental_standalone_<timestamp>`. |
| `check_requests.py` | Called by `run_standalone.py`: requests for different listings do not wait for each other, a change of settings or a suspension waits for a request in progress, and of 8 people who ask for the same days one gets the item. |
| `speed_check.py`, `speed_seed.sql` | Fills a database of the runner with 100,000 accounts, 50,000 listings, 200,000 bookings and 500,000 notifications (`--seed`, `--scale 10` for ten times as many) and times every list. Results: [ADR-005](../../docs/adr/ADR-005-scalability-strategy.md). |
| `check_mode_switch.py` | Called by `run_standalone.py` after the suites: several connections request, begin conversations and switch the marketplace mode at once, which one pgTAP session cannot show. |
| `run_standalone.py` | Creates a new database `rental_standalone_<timestamp>`, applies the stand-in, then each migration in its own transaction, then the suites (the shared money fixtures are appended to the corrections suite exactly as `supabase/tests/run_local_regression.py` does), checks the TAP output and the expected counts, and drops the database again. |

```bash
# PostgreSQL superuser connection through the usual variables
export PGHOST=localhost PGUSER=postgres PGPASSWORD=...
python3 -B tools/sql_standalone/run_standalone.py --install-shim   # first time on a scratch server
python3 -B tools/sql_standalone/run_standalone.py                  # later runs
python3 -B tools/sql_standalone/run_standalone.py --seed --keep    # also apply seed.sql and keep the database
```

Expected: 49 migrations, 101 + 85 + 40 + 74 + 129 + 153 + 69 + 74 + 54 + 48 + 49 + 69 + 64 + 16 + 25 + 26 + 34 + 47 + 45 + 70 + 118 + 67 =
**1,457 assertions, 0 failures**.

**What this does not check:** pg_cron, Supabase Vault (simulated inside `release_readiness.test.sql`), Storage HTTP,
Realtime, Auth and the Edge Functions. The reference run stays `supabase/tests/run_local_regression.py fresh` on the
Supabase Docker stack with real pgTAP.
