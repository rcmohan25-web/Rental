# Mohan's evidence

Recorded test runs for the parts Mohan built (including the Phase 3 backend built for Srijan and Phases 4 and 5).
Add a dated row for every new run; keep screenshots and logs out of git if they show real people.

## SQL, all migrations from scratch

| Date | Build | Environment | Command | Result |
| --- | --- | --- | --- | --- |
| 3 Dec 2026 | 0.6 | PostgreSQL 16.15, pgTAP 1.3, local stand-in for Supabase `auth`, `storage`, `extensions` | each suite through `psql`, checked with `check_tap()` | 28 migrations; phase0 101, corrections 85 (79 + 6 money cases), phase1 40, phase2 74, phase3 129 = **423, 0 failures** |
| 3 Dec 2026 | 0.7 update 2 | PostgreSQL 16.15, stand-in, pgTAP-compatible shim | same | 32 migrations; + phase4 153 = **582, 0 failures**; `seed.sql` applied |
| 4 Dec 2026 | 0.8 | PostgreSQL 16.15, `tools/sql_standalone` stand-in and shim | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 33 migrations; + phase5_release 69, security_regression 74 = **725, 0 failures**; seed, demo seed and demo scenario applied twice; `admin_release_status`: 8 OK, 3 expected warnings outside Supabase |

| 5 Dec 2026 | 1.1 | PostgreSQL 16.15, `tools/sql_standalone` stand-in and shim | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 35 migrations; + build11_reliability 54 = **779, 0 failures**; seed applied; contract Appendix A regenerated (65 callable, 3 internal) |
| 5 Dec 2026 | 1.1 | Mohan's MacBook | `bash tools/release_check.sh` (Flutter steps) | format 0 changed, analyze no issues, tests 71 + 118 + 48 + 24 passed (reported by Mohan) |
| 6 Dec 2026 | 1.2 | PostgreSQL 16, `tools/sql_standalone` stand-in and shim | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 36 migrations; + build12_push_email 48 = **827, 0 failures**; contract Appendix A regenerated (70 callable, 5 internal) |
| 6 Dec 2026 | 1.3 to 1.6 | PostgreSQL 16, `tools/sql_standalone` stand-in and shim | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 40 migrations; + build13_esewa_gateway 49, build14_auto_accept_delivery 69, build15_trust_chat 64, build16_operations 16 = **1,025, 0 failures**; seed applied; Appendix A regenerated (92 callable, 9 internal) |
| 6 Dec 2026 | 1.3 to 1.6 | Deno 2.9.6 (build environment) | `deno test supabase/functions/_shared/esewa_test.ts`; `deno check` of `esewa`, `ops-check`, `backup-manifest`, `delete-user` (supabase-js from npm) | 7 passed; type check clean |

Output of the Build 1.1 run:

```
35 migrations applied
phase0_regression.test.sql: 101 assertions, OK
corrections_regression.test.sql: 85 assertions, OK
phase1_regression.test.sql: 40 assertions, OK
phase2_regression.test.sql: 74 assertions, OK
phase3_regression.test.sql: 129 assertions, OK
phase4_regression.test.sql: 153 assertions, OK
phase5_release.test.sql: 69 assertions, OK
security_regression.test.sql: 74 assertions, OK
build11_reliability.test.sql: 54 assertions, OK
seed.sql applied
TOTAL 779 assertions, 0 failures
```

Output of the Build 0.8 run:

```
33 migrations applied
phase0_regression.test.sql: 101 assertions, OK
corrections_regression.test.sql: 85 assertions, OK
phase1_regression.test.sql: 40 assertions, OK
phase2_regression.test.sql: 74 assertions, OK
phase3_regression.test.sql: 129 assertions, OK
phase4_regression.test.sql: 153 assertions, OK
phase5_release.test.sql: 69 assertions, OK
security_regression.test.sql: 74 assertions, OK
seed.sql applied
TOTAL 725 assertions, 0 failures
```

Earlier suites passing after each later migration shows no earlier behaviour changed, except the two assertions that
expected `LATE_RULE_NOT_APPROVED`, updated when the supervisor approved the late rule (3 Dec 2026).

## Dart

| Date | Build | Where | Result |
| --- | --- | --- | --- |
| 3 Dec 2026 | 0.6 | build environment | every changed file parses (tree-sitter); not compiled there |
| 3 Dec 2026 | 0.7 update 2 | Mohan's machine, Flutter 3.47.3 | `dart format --set-exit-if-changed` clean (280 files), `flutter analyze` no issues, tests pass in `rental_core`, `rental_data`, mobile and admin |
| 4 Dec 2026 | 0.8 | build environment | every Dart file parses; no APK or web build there |
| 5 Dec 2026 | 1.1 | build environment | **not compiled or analyzed** (no Flutter SDK, download host blocked); to run on Mohan's machine before the PR |
| 6 Dec 2026 | 1.2 | build environment | **not compiled or analyzed**, Edge Function not type-checked (no Flutter or Deno); to run on Mohan's machine |
| 6 Dec 2026 | 1.3 to 1.6 | build environment | every Dart file parses (tree-sitter, 356 files); **not compiled, analyzed or tested** (no Flutter SDK); new packages need `flutter pub get` |
| 6 Dec 2026 | 1.7 | PostgreSQL 16, `tools/sql_standalone` stand-in and shim | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` | 41 migrations; + build17_rental_agreement 25 = **1,050 assertions, 0 failures**; seed applied; Appendix A regenerated (94 callable, 9 internal). Dart not compiled here. |

## To do (record here when done)

| Check | Command or place | Result |
| --- | --- | --- |
| All suites on the Supabase Docker stack (real pgTAP) | `python -B supabase/tests/run_local_regression.py fresh` (expect 101, 85, 40, 74, 129, 153, 69, 74, 54, 48, 49, 69, 64, 16) | |
| Builds 1.3 to 1.6 Dart | `flutter pub get`, `dart format .`, `flutter analyze`, tests in the four packages | |
| eSewa test payment on dev | `docs/setup/builds-1.3-1.6.md` part 3: booking reaches `payment_verified` without an admin | |
| Daily operations check | Actions > "Daily operations check" > Run workflow: summary shows dev and demo | |
| Vault move on the dev and demo projects | `supabase db push`; Project Settings > Vault shows `rental_handover_code_secret` | |
| Edge Functions on the dev project | delete a test account; run "Retention job" from Actions (`{"ok":true,...}`) | |
| Release | tag `v1.0.0`; `signatures.txt` says `CN=Sapati`; APK installed on two phones | |
| Admin panel deployed | Cloudflare Pages shows version 1.0.0+1; Release checks without a red line | |
| Restore test | `docs/release/backup-and-restore.md`, "Restore test record" | |
| Demo video | link: | |
