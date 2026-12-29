# scripts/

`bootstrap.sh` (macOS, Linux, Git Bash) and `bootstrap.ps1` (Windows) create the Android and web platform folders with
`flutter create`, restore the files Flutter would overwrite, set the app label "Rental" and the web title "Rental Admin",
and run `flutter pub get` and `dart format`. The folders are already committed; use these only to recreate them, for
example after a large Flutter upgrade. Safe to re-run.
