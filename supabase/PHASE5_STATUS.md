# Phase 5 status (Build 0.8, release)

One migration, `20261217010000_phase5_release.sql`, written by Mohan. Additive: no earlier migration is edited, no
existing function changes its arguments, results or error codes, and every earlier suite still passes unchanged.

## What it adds

| # | Item | Details |
| --- | --- | --- |
| 1 | Handover code secret in Supabase Vault | `rental_private.handover_secret()` reads `vault.decrypted_secrets` (`rental_handover_code_secret`) and falls back to `rental_private.handover_code_secret` only where Vault does not exist. `derive_handover_code` and `handover_code_hash` keep their signatures and now call it (plpgsql). A `DO` block copies the existing secret into Vault with `vault.create_secret`, reads it back, compares, and only then empties the plain table; without Vault it prints a notice and changes nothing. Codes issued before the migration stay valid. |
| 2 | Release settings | `validate_setting` accepts `min_app_version` (JSON string `"1.2.3"`) and `service_notice` (JSON string, at most 280 characters, trimmed, `""` = none); every earlier rule is kept exactly. `get_app_status()` returns both (null when unset) and is the only new function granted to `anon`. |
| 3 | My accepted terms | `get_my_terms_acceptances(p_booking_id uuid default null)`: the caller's own acceptances with the full text of the accepted version, the booking's item and dates, the app version; `NOT_ALLOWED` for a booking the caller is not a party of. |
| 4 | Legal review | `terms_documents.reviewed_by`, `reviewed_at`, `review_note` (check: both or neither); `admin_record_terms_review(p_terms_id, p_note)` for the active published version only, audited (`record_terms_review`). The `guard_terms_document` trigger still forbids any text change. |
| 5 | Go-live checklist | `admin_release_status()` (admin): settings, active terms, legal review, admins, buckets, RLS, `search_path` of definer functions, signed-out surface (allow-list `rental_private.anon_allowed_functions()`), pg_cron schedules and the last successful job, Vault, minimum version; plus the active terms and the app status. |

## On Supabase (deploy)

1. `supabase db push` (or paste the file in the SQL editor). Expect the notice `Handover code secret moved to Vault.`
2. Project Settings > Vault shows `rental_handover_code_secret`.
3. `seed.sql` adds `min_app_version` = `"1.0.0"` and `service_notice` = `""` (or set them in the admin **Release checks**).
4. Admin panel > Release checks: no red line.

If the Vault block printed "Vault holds a different handover secret", someone created that name before: the plain copy
is kept and Vault wins; reset open handover codes (admin Disputes) or remove the Vault secret and run the block again.

## Tests

- `tests/phase5_release.test.sql` (69): everything above, including a stand-in `vault.decrypted_secrets` inside the
  test transaction (same codes and verifiers with the same secret, Vault wins, Vault alone, `CODE_SECRET_MISSING`), and
  that each release check detects a planted fault.
- `tests/security_regression.test.sql` (74): the plan's security list as real client roles (see `docs/security.md`).
- Both run in `run_local_regression.py` (Docker) and `tools/sql_standalone/run_standalone.py` (plain PostgreSQL).

## Seed

`seed/demo_scenario.sql`: after `seed.sql` and `demo_seed.sql`, six bookings by `borrower@sapati.test`, one per stage
(awaiting payment, payment submitted, payment verified, returned, returned with damage, completed and rated), created
through the real RPCs. Safe to run twice. Checked on the standalone database.
