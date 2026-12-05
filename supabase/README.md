# supabase/

**Owner: Srijan.** Phase 3 to 5 migrations, suites and Edge Functions were written by Mohan (with access to Srijan's
Supabase project) and reviewed by Srijan. One person writes migrations per build. Contract: `docs/api-contract.md`.

```
supabase/
  config.toml                    supabase init (seed path: seed/seed.sql)
  migrations/                    34 files, YYYYMMDDHHMMSS_area_description.sql, never edited after merge
  functions/delete-user/         Edge Function: account deletion (see its README)
  functions/purge-identity-photos/  Edge Function: retention of handover ID photos (daily GitHub Action)
  functions/_shared/             helpers shared by the functions
  seed/seed.sql                  dev and demo settings and prototype terms
  seed/demo_seed.sql             demo listings for the five demo accounts
  seed/demo_scenario.sql         six demo bookings, one per stage (safe to run twice)
  tests/                         pgTAP suites, runners and the shared money cases
```

## Migration history

| Phase (build) | Migrations | What they add |
| --- | --- | --- |
| 0 (0.2, Srijan) | `20261123123544` to `20261124011800` (21) | core tables, double-booking exclusion constraint, `updated_at` triggers, client privileges, roles and KYC, private profiles, audit, settings validation, money snapshots and calculator, terms relations, listing details, accept and approve, payment records, evidence, storage policies, ledger and smooth settlement, account status, notifications, reports and reviews foundation, integrity fixes |
| 1 (0.4, Srijan) | `20261126010000`, `010100` | public items view, soft delete and `delete_item`, `get_public_settings`, minimum deposit and its snapshot |
| 2 (0.5, Srijan) | `20261127010000` to `010200` | payment channel, `admin_verify_payment`, handover code, idempotent request, auto-decline, order decline, cancel, blocked dates, contact gate, inbox and admin reads, realtime |
| 3 (0.6, Mohan for Srijan) | `20261203010000`, `010100` | `record_handover` (returned code errors, lock at five), return and damage rules, `booking_cases`, `admin_resolve_case`, ledger payouts, case, settlement, earnings and users reads |
| 4 (0.7, Mohan) | `20261210010000` to `010300` | pg_cron jobs and job log, notification centre, reviews, reports, favourites, overview, analytics, audit reads, account deletion, retention, approved late fee |
| 5 (0.8, Mohan) | `20261217010000`, `20261217020000` | Vault for the code secret (and the fix for the `vault.create_secret` signature), app status, accepted terms, terms review, release checks |

Behaviour notes that are easy to miss: a wrong handover code is **returned**, not raised; `settle_booking` applies the
late fee; without pg_cron the jobs run only through `admin_run_jobs`; without Vault the secret stays in `rental_private`.

## Tests

| Suite | Assertions |
| --- | --- |
| `phase0_regression` | 101 |
| `corrections_regression` (79 + 6 shared money cases from `approved_money_cases.json`) | 85 |
| `phase1_regression` | 40 |
| `phase2_regression` | 74 |
| `phase3_regression` | 129 |
| `phase4_regression` | 153 |
| `phase5_release` | 69 |
| `security_regression` (74 attacks as real client roles) | 74 |
| `legacy_after_corrections` (legacy mode only) | 10 |

| Where | Command | Expected |
| --- | --- | --- |
| Supabase Docker stack (reference, real pgTAP) | `python -B supabase/tests/run_local_regression.py fresh` | 101, 85, 40, 74, 129, 153, 69, 74 |
| Plain PostgreSQL, no Docker | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 1,050 assertions, 0 failures |
| Concurrency | `python -B supabase/tests/check_concurrent_overlap.py <database>` | one accept wins, one idempotent settlement |
| CI | `.github/workflows/db-ci.yml` on every PR touching `supabase/` | both jobs green |

Results are recorded in `docs/team/srijan/EVIDENCE.md` and `docs/team/mohan/EVIDENCE.md`.

## Deploy (dev first, then demo)
`supabase link --project-ref <ref>` then `supabase db push`; Edge Functions and secrets as in their READMEs; the
whole procedure from an empty project is `docs/release/release-runbook.md` part 1. Clean test data with
`tools/cleanup_incomplete_data.sql` (dry run by default).

Others ask for changes with an issue labelled `backend-request`. The service-role key exists only in Edge Function
secrets and Mohan's password manager. After a migration, regenerate Appendix A of the contract
(`tools/sql_standalone/rpc_reference.py`).
