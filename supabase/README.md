# supabase/

The database, its tests and the Edge Functions. Contract: `docs/api-contract.md`.

```
supabase/
  config.toml                    supabase init (seed path: seed/seed.sql)
  migrations/                    50 files, YYYYMMDDHHMMSS_area_description.sql, never edited after merge
  functions/                     Edge Functions, each with a README: delete-user, purge-identity-photos,
                                 deliver-notifications, esewa, ops-check, backup-manifest
  functions/_shared/             helpers shared by the functions
  seed/seed.sql                  dev and demo settings and prototype terms
  seed/demo_seed.sql             demo listings for the five demo accounts
  seed/demo_scenario.sql         six demo bookings, one per stage (safe to run twice)
  tests/                         pgTAP suites, runners and the shared money cases
```

## Migration history

| Stage | Migrations | What they add |
| --- | --- | --- |
| Core schema | `20261123123544` to `20261124011800` (21) | core tables, double-booking exclusion constraint, `updated_at` triggers, client privileges, roles and KYC, private profiles, audit, settings validation, money snapshots and calculator, terms relations, listing details, accept and approve, payment records, evidence, storage policies, ledger and smooth settlement, account status, notifications, reports and reviews foundation, integrity fixes |
| Catalogue | `20261126010000`, `010100` | public items view, soft delete and `delete_item`, `get_public_settings`, minimum deposit and its snapshot |
| Request to payment | `20261127010000` to `010200` | payment channel, `admin_verify_payment`, handover code, idempotent request, auto-decline, order decline, cancel, blocked dates, contact gate, inbox and admin reads, realtime |
| Handover to settlement | `20261203010000`, `010100` | `record_handover` (returned code errors, lock at five), return and damage rules, `booking_cases`, `admin_resolve_case`, ledger payouts, case, settlement, earnings and users reads |
| Jobs and engagement | `20261210010000` to `010300` | pg_cron jobs and job log, notification centre, reviews, reports, favourites, overview, analytics, audit reads, account deletion, retention, approved late fee |
| Release | `20261217010000`, `20261217020000` | Vault for the code secret (and the fix for the `vault.create_secret` signature), app status, accepted terms, terms review, release checks |
| Phone and retry safety | `20261220010000` | required phone, retry key on payment proof, general terms record, handover photos for both parties |
| Push and e-mail | `20261222010000` | device tokens, preferences, delivery queue |
| eSewa | `20261224010000` | payment attempts, server-side completion |
| Auto-accept and delivery | `20261226010000` | delivery fee and address, standing terms, payment hold |
| Trust and chat | `20261228010000` | profile photos, legal name, moderation, booking chat |
| Operations | `20261230010000` | operations status, bucket manifest |
| Rental agreement | `20270102010000` | frozen agreements with a fingerprint |
| Two-step sign-in | `20270105010000` | `is_admin()` asks for the second step, the setting that requires it, a release check |
| Legal and trust | `20270106010000` to `20270108010000` | company details and privacy policy, complaints, prohibited items |
| Marketplace modes | `20270109010000`, `20270110010000` | the mode with its version, permission and history; Peer-to-Peer conversations, terms and blocks |
| Speed | `20270111010000`, `20270112010000` | indexes, shared locks, long lists page by page |
| Stuck messages | `20270113010000` | an alert when push and e-mail are not sent; old messages are given up |

Behaviour notes that are easy to miss: a wrong handover code is **returned**, not raised; `settle_booking` applies the
late fee; without pg_cron the jobs run only through `admin_run_jobs`; without Vault the secret stays in `rental_private`.

## Tests

| Suite | Assertions | | Suite | Assertions |
| --- | --- | --- | --- | --- |
| `core_schema` | 101 | | `phone_and_retry_safety` | 54 |
| `integrity_rules` | 85 | | `push_and_email` | 57 |
| `catalogue_and_settings` | 40 | | `esewa_gateway` | 49 |
| `request_to_payment` | 74 | | `auto_accept_and_delivery` | 69 |
| `handover_to_settlement` | 129 | | `trust_and_chat` | 64 |
| `jobs_and_engagement` | 153 | | `operations` | 16 |
| `release_readiness` | 69 | | `rental_agreement` | 25 |
| `security` | 74 | | `admin_two_step` | 26 |
| `legal_info` | 34 | | `complaints` | 47 |
| `prohibited_items` | 45 | | `marketplace_modes` | 70 |
| `conversations` | 118 | | `speed_and_lists` | 67 |
| | | | `legacy_upgrade` (legacy mode only) | 10 |

| Where | Command | Expected |
| --- | --- | --- |
| Supabase Docker stack (reference, real pgTAP) | `python -B supabase/tests/run_local_regression.py fresh` | the counts above |
| Plain PostgreSQL, no Docker | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 1,466 assertions, 0 failures |
| Concurrency | `python -B supabase/tests/check_concurrent_overlap.py <database>` | one accept wins, one idempotent settlement |
| CI | `.github/workflows/db-ci.yml` on every PR touching `supabase/` | both jobs green |

## Deploy (dev first, then demo; production: `docs/operations/production-setup.md`)
`supabase link --project-ref <ref>` then `supabase db push`; Edge Functions and secrets as in their READMEs; the
whole procedure from an empty project is `docs/operations/release-runbook.md` part 1. Clean test data with
`tools/cleanup_incomplete_data.sql` (dry run by default).

The service-role key exists only in Edge Function secrets and the company password manager. After a migration, regenerate Appendix A of the contract
(`tools/sql_standalone/rpc_reference.py`).
