# Contributing: Srijan

Team rules: root `CONTRIBUTING.md`.

## Folders you own (CODEOWNERS `@SRIJAN191`)
`supabase/` (only one person writes migrations per build), `packages/rental_data/lib/repositories/supabase/`,
`apps/mobile/lib/features/{renter_listings,renter_inbox,renter_handover_return,renter_earnings}`,
`docs/data-model.md`, `docs/security.md`, `docs/state-machine.md`; with Smaran: models, repository interfaces and the contract.

## Migrations
- One file per change: `YYYYMMDDHHMMSS_area_description.sql`, timestamps after the last one (`20261217020000`).
- Never edit a merged migration; write a new one.
- Every new function: `SECURITY DEFINER`, `SET search_path = ''`, `REVOKE ... FROM PUBLIC, anon`, explicit grant to
  `authenticated`, caller and state checks first, `audit_log` for admin actions, a symbolic error code.
- Add or extend a pgTAP suite in `supabase/tests/` and its expected count in `run_local_regression.py` and
  `tools/sql_standalone/run_standalone.py`.
- Regenerate Appendix A of `docs/api-contract.md` with `tools/sql_standalone/rpc_reference.py`.
- Others ask for backend changes with an issue labelled `backend-request`.

## Before every PR
```bash
python3 -B tools/sql_standalone/run_standalone.py --seed       # plain PostgreSQL, fast
python -B supabase/tests/run_local_regression.py fresh         # Supabase Docker stack, reference run
dart format . && flutter analyze
(cd packages/rental_data && flutter test) && (cd apps/mobile && flutter test)
```

## Secrets
The service-role key is never in the apps, the repo or GitHub app secrets; only in Edge Function secrets and Mohan's
password manager. Real `env/*.json` files stay local.
