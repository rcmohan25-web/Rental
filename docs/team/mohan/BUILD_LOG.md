# Mohan's build log

Team overview: `docs/BUILD_LOG.md`. Each build was delivered as a zip, copied over the repository on a feature branch,
formatted, analyzed and tested on Mohan's machine, then merged as a squash PR.

| Build | PR | Branch | What Mohan delivered |
| --- | --- | --- | --- |
| 0.1 | direct | `main` | Monorepo skeleton, CI (5 workflows), CODEOWNERS, templates, `rental_core` theme and widgets, placeholder screens, routers, admin shell, setup guides, bootstrap scripts. Fixed after the first CI: stray root files, AGP 9.1.1. |
| 0.2 | #19 | - | Supervisor decisions, `SettingKeys`, `PaymentChannel`, honesty texts, admin web branding, Android launch splash, payment QR folder, ruleset file, Dependabot, `setup_github.mjs`. Merged Srijan's backend branch (#18). |
| 0.3 | direct | `main` | API contract v1.0 freeze, business rules, state machine. |
| 0.4 | #29 | `feature/phase1-identity` | Auth and sign-up with the optional ID step, profile and Verify identity, `ensureIdSubmitted`, bottom navigation, photo selector with compression, admin sign-in and role guard, ID queue, identity interfaces and fakes, `RentalBackend` seam, INTERNET permission. |
| 0.5 | #32 | `feature/phase2-admin` | Admin Orders, Payments, Terms manager, Platform settings; admin repositories and fakes; `FakeBookingStore`; `BookingStatusDisplay`; per-owner `phase2/` barrels; `AppEnv.appVersion`. |
| 0.6 | #38 | `feature/phase3-admin` | Admin Disputes (queues, case page, decisions, code reset), Settlement and ledger, Users; the Phase 3 data seam for all three actors; `ledger_kind.dart`; honesty texts for legal and claims; settlement rules. Fix: reason dialogs own and dispose their controllers. |
| 0.6 (Srijan's part) | #41 | `feature/phase3-backend` | Built for Srijan: migrations `20261203010000` and `010100`, `phase3_regression.test.sql` (129), Supabase repositories for Phase 3, final `backend.dart`, Renter handover, return, damage and earnings screens. |
| 0.7 | #42 | `feature/phase4` | Whole phase: four migrations (jobs and notifications, reviews, reports and favourites, admin reads, deletion and retention, approved late fee), `phase4_regression.test.sql` (153), Edge Functions `delete-user` and `purge-identity-photos`, `retention.yml`, admin Overview, Reports, Analytics, Audit log, payout screenshot, retention setting; mobile notification centre and bell, ratings, reports, saved listings, delete account, offline bar; nine repositories with fakes and Supabase implementations. Update 2: late-return rule, test fixes. |
| 0.8 | #43 | `feature/phase5-release` | Whole phase: migration `20261217010000`, `phase5_release.test.sql` (69), `security_regression.test.sql` (74), `tools/sql_standalone/`, Vault for the code secret, app status, accepted terms with PDF, About, Release checks, release signing, `release.yml`, `deploy-admin.yml` on tags, backup workflow, demo users tool, demo scenario seed, release pack. Update 1: brand pack (icons, animated splash, onboarding, admin logo and hero, `RentalMark`). |
| 0.8 follow-up | direct | `main` | `20261217020000_phase5_vault_move_fix.sql`, `tools/cleanup_incomplete_data.sql`, `config.toml` seed path, CI: reset without seed for pgTAP, NDK cache and retry. |
| 0.9 | #44 | `docs/build-0.9-documentation` | Documentation consolidation (see the team log): one contract, one build log, per-member docs, business rules restored, obsolete files removed, generator writes the contract appendix. |
| 1.1 | #45 | `build-1.1` | Whole build, directly in the local repository: migration `20261220010000_build11_reliability.sql` and `build11_reliability.test.sql` (54), signed-out surface fix, required mobile number (sign-up, `set_my_phone`, `PHONE_REQUIRED` gate, admin setting), payment retry key, general-terms acceptance, handover item photos for both parties, contract v2.2, UI mockups for approval. Built Srijan's and Smaran's parts too (listed in their logs). |
| 1.2 | open | `build-1.2` | Whole build in the local repository: migration `20261222010000_build12_push_and_email.sql`, `build12_push_email.test.sql` (48), Edge Function `deliver-notifications`, push setup and controller (`shared/push/`), sign-out hook, admin Overview delivery card, release workflow Firebase values, setup guide, contract v2.3. Built Srijan's and Smaran's parts too. |

## How each build was checked
- SQL: every build since 0.6 was run from scratch on PostgreSQL 16 in the build environment (see `EVIDENCE.md`).
- Dart: from Build 0.7, `dart format`, `flutter analyze` and all tests passed on Mohan's machine before the PR; CI
  ("Analyze and test", "Database CI") on every PR.
- Not yet recorded: the Supabase Docker stack run of all suites, the Edge Functions on the dev project, a published
  `v1.0.0` release (see `EVIDENCE.md`, "To do").
