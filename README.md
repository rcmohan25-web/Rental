![Rental by Sapati](docs/assets/readme_banner.png)

# Rental by Sapati

**Rental** is a peer-to-peer item rental app for the Kathmandu Valley (Kathmandu, Lalitpur, Bhaktapur), owned and
operated by **Sapati** (sapati.com). Flutter-only frontend, Supabase backend, built for robustness at near-zero cost.

- **Renter** lends the item, **Borrower** takes it (code and database: `lender_id`, `borrower_id`). One account does both.
- Android app for Borrowers and Renters; Flutter Web admin panel (**Rental Admin**) for Sapati staff.
- Payments: eSewa online in **test mode** (no real money; verified by the server, no admin) or Sapati's static QR
  (eSewa, Khalti or bank) with proof checked by an admin. Payouts and refunds are paid outside the app and recorded.
  See `docs/honesty-rules.md`.
- The Renter delivers the item to the Borrower's pinned address and collects it there; the Renter's delivery fee is
  added to what the Borrower pays and kept in full by the Renter.
- Sapati earns a commission from the rental fee; the Renter pays no fee; the deposit is a percentage of the declared
  value with an admin-set minimum (`docs/business-rules.md`).

## Status: version 1.0.0 (Phase 5, release)
All five phases of the implementation plan are built and merged (Builds 0.1 to 0.8); Build 0.9 consolidated the
documentation. Highlights: ID gate and admin ID queue; listings and Explore; request, accept and payment with terms
ticks and snapshots; six-digit handover code with evidence; returns, damage, disputes and settlement with the approved
late fee; payout ledger; scheduled jobs and reminders; notifications; ratings and reports; account deletion and
retention; accepted terms as PDF; admin overview, analytics, audit log and Release checks; signed release pipeline;
brand icons and animated splash. Builds 1.1 to 1.6 (plan v4.1) add: required phone, push and e-mail, eSewa test
mode, delivery with an OpenStreetMap pin and "See on Google Maps", Renter auto-accept (instant booking), booking chat
with contact masking, profile photos, trust badges, review moderation, daily operations check, encrypted bucket backup,
Sentry, CSP (report-only) and the Play App Bundle. Build 1.7 adds the rental agreement PDF (both names, money,
accepted terms, signature lines and a fingerprint check) and the approved UI refresh (Plus Jakarta Sans, navy gradient
headers, soft cards, floating bottom bar, bottom-anchored sign-up, new admin login). 41 migrations, **1,050 SQL
assertions, 0 failures**. Setup of the new parts: `docs/setup/builds-1.3-1.6.md` (covers 1.3 to 1.7).

Remaining before submission (the Phase 5 gate): device test matrix, rehearsals, recording, restore test, publishing
`v1.0.0`. Details and the roadmap: `docs/BUILD_LOG.md`, `docs/release/limitations-and-future-work.md`.

## Quick start
```bash
git clone https://github.com/rcmohan25-web/Rental.git && cd Rental
flutter pub get                                   # Flutter 3.47.3, see docs/setup/machine-setup.md
cp env/dev.example.json env/dev.json              # fill in the Supabase URL and anon key (ask Srijan)
cd apps/mobile && flutter run --dart-define-from-file=../../env/dev.json
```
Without the env file both apps run on in-memory fakes, so the whole lifecycle can be tried offline
(admin panel: admin@sapati.test / admin12345). New here? Read `docs/00-START-HERE.md`.

## Repository layout
```
apps/mobile/        Android app (Borrower + Renter)
apps/admin_web/     Flutter Web admin panel
packages/rental_core/  theme, widgets, money.dart, formatters, constants
packages/rental_data/  models, repository interfaces, fakes, Supabase implementations
supabase/           migrations, seed, pgTAP tests, Edge Functions
shared/fixtures/    money cases shared by the Dart and SQL tests
tools/  scripts/    release check, standalone SQL runner, demo users, brand tools; one-time setup scripts
docs/               contract, rules, architecture, tests, release pack, brand, team docs
env/                example config (real env/*.json is git-ignored)
.github/            CODEOWNERS, ruleset, templates, 9 workflows
```

## Team
| Member | Owns | Docs |
| --- | --- | --- |
| **Mohan** (lead) | repo, CI, release, theme, identity, admin panel; built Phases 4 and 5 | `docs/team/mohan/` |
| **Smaran** | Borrower features, money library, notifications, reviews, analytics, audit log, QA | `docs/team/smaran/` |
| **Srijan** | database, security, Supabase repositories, Renter features | `docs/team/srijan/` |

## Common commands
| Task | Command |
| --- | --- |
| Install | `flutter pub get` (repo root) |
| Format and analyze | `dart format .` then `flutter analyze` |
| Dart tests | `flutter test` in `packages/rental_core`, `packages/rental_data`, `apps/mobile`, `apps/admin_web` |
| Device smoke test | `cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device>` |
| Run admin | `cd apps/admin_web && flutter run -d chrome --dart-define-from-file=../../env/dev.json` |
| SQL without Docker | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` (827 assertions) |
| SQL on the Supabase stack | `python -B supabase/tests/run_local_regression.py fresh` (101, 85, 40, 74, 129, 153, 69, 74) |
| Regenerate the contract appendix | `python3 -B tools/sql_standalone/rpc_reference.py <database>` |
| Release preflight | `bash tools/release_check.sh` |
| Release | tag `v1.0.0` and push it (`docs/release/release-runbook.md`) |
| Deploy Edge Functions | `supabase functions deploy delete-user` and `purge-identity-photos` |

## Documentation map
| Need | Read |
| --- | --- |
| Start | `docs/00-START-HERE.md` |
| API (RPCs, tables, errors) | `docs/api-contract.md` (the only contract) |
| Rules | `docs/business-rules.md`, `docs/honesty-rules.md` |
| Design | `docs/architecture.md`, `docs/data-model.md`, `docs/state-machine.md`, `docs/security.md` |
| Tests | `docs/test-plan.md`, `docs/release/test-log.md`, `docs/team/*/EVIDENCE.md` |
| History | `docs/BUILD_LOG.md`, `docs/team/*/BUILD_LOG.md` |
| Release, demo, report | `docs/release/` |
| Brand | `docs/brand/README.md` |

## Rules in one minute
One owner per folder, `main` is protected, squash merge, PRs under about 400 lines, `dart format .` before every push,
never commit secrets. Details: `CONTRIBUTING.md` and `docs/team/<member>/CONTRIBUTING.md`.
