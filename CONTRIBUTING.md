# Contributing

Team-wide rules. Each member's own folders, branch names and checks are in `docs/team/<member>/CONTRIBUTING.md`.

1. **One owner per folder.** `.github/CODEOWNERS` maps paths to owners. Do not edit another person's folder; open an
   issue or comment on their PR. If a build must touch it, list those files in the PR description.
2. **Branches:** `feature/<phase>-<area>` for code, `docs/<topic>` for documentation. `main` is protected and always runnable.
3. **PRs:** squash merge, one Code Owner review, CI green ("Analyze and test"; for `supabase/` changes also "Migrations and suites on plain PostgreSQL" and "Migrations, lint and pgTAP"), under about 400 lines
   where possible. Rebase on `main` daily. Review others' PRs within 24 hours.
4. **Contract first:** `docs/api-contract.md` (the only contract) and `packages/rental_data/lib/models/` change only in a
   PR labelled `contract-change` with all three approvals, a version bump and a change-log row.
5. **Fakes and Supabase together:** every repository interface has a fake and a Supabase implementation; screens use
   the interface.
6. **Migrations:** one writer per build, one file per change `YYYYMMDDHHMMSS_area_description.sql`, never edited after
   merge, always with a pgTAP test. Ask for backend work with an issue labelled `backend-request`.
7. **Thin central files:** routers only aggregate each feature's `routes.dart`; per-owner barrels in `rental_data`.
8. **No generated code in git:** hand-written models; no `freezed` or `build_runner` output; no `__pycache__`.
9. **Secrets:** only the anon key in apps (`--dart-define-from-file`). Never commit `env/*.json`, keystores,
   `key.properties` or the service-role key.
10. **Honesty rules** (`docs/honesty-rules.md`) apply to every screen, the demo and the report.
11. **Documentation is part of done:** update the feature or package `README.md`, add an entry to `docs/BUILD_LOG.md`
    and your `docs/team/<member>/BUILD_LOG.md`, and record test runs in your `EVIDENCE.md`.
    Do not add new status, manifest or proposal files; extend the existing ones.
12. **Definition of done:** works on a physical device, loading, empty and error states handled, no analyzer warnings,
    tests pass, reviewed, merged, listed in the test log or demo script.
