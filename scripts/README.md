# scripts/

One-time setup scripts (owner: Mohan). Both were run in Phase 0; keep them for setting up a fresh fork or machine.

- `bootstrap.sh` (macOS, Linux, Git Bash) and `bootstrap.ps1` (Windows): create the Android and web platform folders
  with `flutter create`, restore the files Flutter would overwrite, set the app label "Rental" and the web title
  "Rental Admin", run `flutter pub get` and `dart format`. Safe to re-run.
- `setup_github.mjs` (Node + GitHub CLI): creates the labels (`task`, `bug`, `backend-request`,
  `phase-0` to `phase-5`) and the Phase 0 and 1 issues. Safe to re-run (`--dry-run` to preview).
