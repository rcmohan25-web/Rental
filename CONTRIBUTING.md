# Contributing

Rental is developed as one product. Any change may touch any folder; what matters is that it is small, tested and
documented.

## Workflow
1. **Pick the work** from `docs/roadmap.md` or an issue. Give a milestone's work one branch per change, not one per person.
2. **Branch** from `main`: `feature/<topic>`, `fix/<topic>` or `docs/<topic>`. `main` is protected and always releasable.
3. **Open a pull request** with the template. Keep it under about 400 lines when you can. CI must be green: "Analyze and
   test", and for `supabase/` changes also the two database jobs.
4. **Squash merge.** Update `CHANGELOG.md` under "Unreleased" in the same pull request.

`.github/CODEOWNERS` names the maintainer for review. While there is only one maintainer, GitHub cannot approve that
person's own pull request, so they merge with the administrator bypass after CI is green.

## Code rules
- **The database decides.** Every status change, amount and permission is a PostgreSQL function or constraint. The apps
  only show and ask.
- **One contract.** `docs/api-contract.md` describes every function, table and error code. A pull request that changes it
  gets the label `contract-change`, a version bump and a change-log row.
- **Two implementations.** Every repository interface has an in-memory and a Supabase implementation with the same rules.
  Screens use the interface through `RentalBackend`, never Supabase directly.
- **Feature folders.** A feature lives in `lib/features/<feature>/` with its own `routes.dart` and `README.md`. The router
  only collects the routes.
- **Name things after what they do**, never after a build, a phase or a person.
- **Money** is calculated in `packages/rental_core/lib/money/money.dart` and in SQL, both tested on
  `shared/fixtures/money_cases.json`. Add a case there first.
- Every screen handles loading, empty and error states. No generated code in git.

## Migrations
- One file per change: `YYYYMMDDHHMMSS_area_description.sql`, always with a test in `supabase/tests/`.
- Never edit, rename or delete a migration after it is merged. Supabase records them by name, so an edit breaks every
  existing project. Older files still carry build and phase numbers in their names for that reason. Undo a mistake with a
  new migration.
- Write them so the published app keeps working: add first, remove in a later release.
- Apply to development first, then demo, then production.
- After adding or changing a function, regenerate Appendix A of the contract (`tools/sql_standalone/README.md`).

## Security and privacy
- The apps contain only the publishable (anon) key. The service-role key exists only in Edge Function secrets and the
  company password manager.
- Never commit `env/*.json`, keystores, `key.properties` or backups. Never use real people's IDs, faces or phone numbers in
  tests, screenshots or issues.
- Texts must follow `docs/honesty-rules.md`: the app never claims something the system does not do.
- Report a security problem privately to the maintainer, not in a public issue.

## Definition of done
- Works on a physical Android phone, or in Chrome for the admin panel.
- `dart format .` and `flutter analyze` are clean and the tests pass.
- New behaviour has a test. New database rules have an SQL test, including who is **not** allowed.
- The feature README, the changelog and, when it applies, the contract are up to date.
