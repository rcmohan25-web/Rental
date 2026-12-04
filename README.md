![Rental by Sapati](docs/assets/readme_banner.png)

# Rental by Sapati

**Rental** is a peer-to-peer item rental app for the Kathmandu Valley (Kathmandu, Lalitpur, Bhaktapur), owned and operated by **Sapati** (sapati.com).
Flutter-only frontend, Supabase backend, built for robustness at near-zero running cost.

- **Renter** = the person who lends the item. **Borrower** = the person who takes it. (Code and DB: `lender_id`, `borrower_id`.)
- Android app for Borrowers and Renters, Flutter Web admin panel (**Rental Admin**) for Sapati staff.
- Payments are manual in this prototype: the Borrower scans Sapati's static QR (eSewa, Khalti or bank) and uploads proof. See `docs/honesty-rules.md`.
- Sapati earns a commission from the rental fee. The Renter pays no fee. The security deposit is a percentage of the declared value with an admin-set minimum. See `docs/business-rules.md`.

The full plan is in `docs/reference/Rental_by_Sapati_Final_Implementation_Plan.docx`. Decisions made with the supervisor after the plan are in `docs/business-rules.md` and win over the plan.

## Status
**Phase 5 (release) is Build 0.8**, delivered as one zip by Mohan: Rental **1.0.0**. Release pipeline (signed and
obfuscated APKs, admin web zip and checksums on a draft GitHub release from a `v*` tag; admin deploy on the same tag),
release signing and brand icons, the handover code secret moved to Supabase Vault, minimum app version and service
notice, "Terms you accepted" with PDF, an About screen, the admin **Release checks** (a go-live checklist computed by the
database, legal review of the terms), a security suite with the plan's whole attack list (74 assertions as real client
roles), a standalone SQL runner (725 assertions on plain PostgreSQL, also a fast CI job), a whole-lifecycle test, an
on-device smoke test, a demo scenario seed, and the release pack for the demo and the report in `docs/release/`.
See `docs/BUILD_LOG.md` and `docs/builds/build-0.8-mohan.md`.

Phases 0 to 3 are merged (Build 0.6: handover with evidence and the six-digit code, receipt, return, damage, disputes, settlement, payout ledger, Users, earnings, refund status).
**Phase 4 (automation and hardening) is Build 0.7**, delivered as one zip by Mohan: scheduled jobs with pg_cron (request expiry, overdue, reminders, escalation notice) and "Run checks now", the in-app notification centre with a live bell, ratings and reviews, reports of listings and people with an admin Reports screen, saved listings, the admin overview, analytics and audit log, payout screenshots, account deletion (soft delete with the `delete-user` Edge Function), retention of handover ID photos (`purge-identity-photos` Edge Function and a daily GitHub Action), an offline bar in the app, the late-fee rule approved by the supervisor on 3 Dec 2026 (applied automatically at settlement), and 153 new SQL assertions. See `docs/BUILD_LOG.md` and `docs/builds/build-0.7-mohan.md`.

## Quick start
```bash
git clone <repo-url> && cd Rental
flutter pub get
cp env/dev.example.json env/dev.json     # fill in values (ask Srijan)
cd apps/mobile && flutter run --dart-define-from-file=../../env/dev.json
```
Use Flutter 3.47.3 (see `docs/setup/machine-setup.md`). New here? Read `docs/00-START-HERE.md`, then your own instruction file.
Without the env file both apps run on in-memory fakes (one shared fake booking "database" per app), so the whole
request-to-payment flow can be tried offline, and the admin panel starts with one demo case per Phase 3 queue.

## Repository layout
```
apps/
  mobile/        Android app (Borrower + Renter)
  admin_web/     Flutter Web admin panel
packages/
  rental_core/   theme, shared widgets, formatters, constants, money.dart, terms_checkbox
  rental_data/   models, repositories (abstract, supabase/, fake/, phase2/ barrels per owner)
supabase/        migrations, Edge Function, seed, pgTAP tests   (Srijan only)
shared/          fixtures shared by Dart and SQL tests
docs/            setup guides, business rules, contract, data model, security, state machine, tests, evidence
scripts/ tools/  bootstrap, GitHub setup and helper scripts
env/             example config (real *.json files are git-ignored)
.github/         CODEOWNERS, rulesets, PR and issue templates, workflows
```

## Who owns what
| Person | Owns |
| --- | --- |
| **Mohan** (lead) | repo setup, CI, `rental_core` theme and widgets, mobile `auth` and `profile_kyc`, admin web (shell, users, ID queue, terms manager, settings, orders, payments, settlement, disputes), releases |
| **Smaran** | borrower features (`explore`, `item_details`, `borrower_bookings`, `notifications`, `reviews`), `money.dart`, `terms_checkbox`, admin analytics and audit log, test plan and QA |
| **Srijan** | `supabase/` (migrations, RLS, RPCs, jobs, Edge Function, seed), Supabase repositories, renter features (`renter_*`), pgTAP and security tests |

## Common commands
| Task | Command |
| --- | --- |
| Install dependencies | `flutter pub get` (repo root) |
| Format | `dart format .` |
| Analyze | `flutter analyze` |
| Test a package | `cd packages/rental_core && flutter test` |
| Run mobile | `cd apps/mobile && flutter run --dart-define-from-file=../../env/dev.json` |
| Run admin | `cd apps/admin_web && flutter run -d chrome --dart-define-from-file=../../env/dev.json` |
| SQL regression | `python -B supabase/tests/run_local_regression.py fresh` (expects 101, 85, 40, 74, 129, 153, 69, 74) |
| SQL without Docker | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` (725 assertions) |
| Release preflight | `bash tools/release_check.sh` |
| Release | tag `v1.0.0` and push it (`docs/release/release-runbook.md`) |
| Deploy Edge Functions | `supabase functions deploy delete-user` and `supabase functions deploy purge-identity-photos` (see their READMEs) |
| Release APK (local) | `cd apps/mobile && flutter build apk --release --dart-define-from-file=../../env/demo.json` (signed only with `android/key.properties`) |
| Build admin | `cd apps/admin_web && flutter build web --release --dart-define-from-file=../../env/demo.json` |
| Create labels and issues | `node scripts/setup_github.mjs --mohan <u> --smaran <u> --srijan <u>` |

## Build phases
0 Skeleton and contracts, 1 Identity and listing, 2 Request to payment, 3 Handover, return and settlement, 4 Automation and hardening (Build 0.7), 5 Release (Build 0.8, version 1.0.0).

## Documentation map
| Need | Read |
| --- | --- |
| How it fits together | `docs/architecture.md` (diagrams), `docs/data-model.md`, `docs/state-machine.md`, `docs/security.md` |
| Exact API | `docs/api-contract.md` (v2.0, rules and errors), `docs/rpc-reference.md` (generated signatures and grants) |
| Release, demo, report | `docs/release/` (runbook, demo script, rehearsal, test log, limitations, release notes, user guide, code explanations) |
| Tests | `docs/test-plan.md`, `docs/evidence/` |

## Rules in one minute
One owner per folder, `main` is protected, squash merge, keep PRs under about 400 lines, run `dart format .` before every push, never commit secrets.
Details: `CONTRIBUTING.md`.
