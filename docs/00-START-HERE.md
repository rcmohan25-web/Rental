# Start here

Rental 1.0.0 is built (Phases 0 to 5). Use this page to get running and to find the right document.

## 1. Set up your machine
Follow `docs/setup/machine-setup.md` (Flutter 3.47.3, Android Studio or a phone, Docker and the Supabase CLI for the
database). Then:
```bash
flutter pub get
cp env/dev.example.json env/dev.json     # URL and anon key of rental-dev
cd apps/mobile && flutter run --dart-define-from-file=../../env/dev.json
```

## 2. Read in this order
1. `README.md` and `CONTRIBUTING.md`: what the system does, its status and the team rules.
2. `docs/business-rules.md` and `docs/honesty-rules.md`: what the product promises.
3. `docs/architecture.md`, then `docs/api-contract.md` for the exact RPCs.
4. Your own folder in `docs/team/` (README, CONTRIBUTING, BUILD_LOG, EVIDENCE).

## 3. Common jobs
| Job | Where |
| --- | --- |
| Change a screen | the feature's `README.md` in `apps/*/lib/features/<feature>/` |
| Change the database | `supabase/README.md`, `docs/team/srijan/CONTRIBUTING.md` |
| Run every test | `docs/test-plan.md` |
| Prepare the demo or a release | `docs/release/README.md` |
| Set up a Supabase project from zero | `docs/release/release-runbook.md`, part 1 |

## Daily habits
10-minute check-in, rebase on `main` daily, PR reviews within 24 hours, test runs recorded in your `EVIDENCE.md`.
