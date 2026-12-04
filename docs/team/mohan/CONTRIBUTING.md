# Contributing: Mohan

Team rules: root `CONTRIBUTING.md`. This file adds what applies to Mohan's folders and duties.

## Folders you own (CODEOWNERS `@rcmohan25-web`)
`.github/`, `.vscode/`, root config and docs, `scripts/`, `tools/`, `env/`, `apps/mobile` shared files (`main.dart`,
`app.dart`, `router/`, `config/`, `shared/`, `android/`), mobile `auth` and `profile_kyc`, `apps/admin_web` (except
`analytics` and `audit_log`), `packages/rental_core` (except `money/` and `terms_checkbox.dart`), `docs/` (default).

## Branches and PRs
- `feature/<phase>-<area>` (for example `feature/phase5-release`), `docs/<topic>` for documentation.
- Labels: the phase (`phase-0` to `phase-5`), `contract-change` when `docs/api-contract.md` or `rental_data/lib/models` changes.
- When a PR touches another owner's folder, list those files in the PR description and request their review.

## Before every PR
```bash
flutter pub get
dart format .
flutter analyze
(cd packages/rental_core && flutter test) && (cd packages/rental_data && flutter test)
(cd apps/mobile && flutter test) && (cd apps/admin_web && flutter test)
python3 -B tools/sql_standalone/run_standalone.py --seed     # when supabase/ changed
bash tools/release_check.sh                                  # before a release tag
```

## Duties as lead
- Keep `main` protected and CI green; merge with squash only.
- Keep `docs/BUILD_LOG.md`, and your `BUILD_LOG.md` current after every build.
- Releases follow `docs/release/release-runbook.md`; never share an APK signed with the debug key.
- The service-role key lives only in your password manager and Supabase Edge Function secrets.
- Review Smaran's and Srijan's PRs within 24 hours.
