![Rental by Sapati](docs/assets/readme_banner.png)

# Rental by Sapati

**Rental** is an item rental marketplace for the Kathmandu Valley (Kathmandu, Lalitpur, Bhaktapur), run by **Sapati**. People
list things they own and other people rent them for a few days. Sapati checks identities and, in Managed Rental, holds the
deposit and settles each booking.

- **Android app** for Renters and Owners (`apps/mobile`).
- **Rental Admin**, a web panel for Sapati staff (`apps/admin_web`).
- **Supabase backend**: PostgreSQL functions, row level security, scheduled jobs and Edge Functions (`supabase`).

In the product an **Owner** lends an item and a **Renter** takes it. One account can do both. The code and database use
`lender_id` and `borrower_id`, and an old stored value `renter` there means the Owner
([contract, section 1.1](docs/api-contract.md#11-old-role-words-in-the-database)).

## Where the product stands
| | |
| --- | --- |
| Latest published release | `v1.0.0` (5 Dec 2026) |
| Next release | `1.1.0`: both marketplace modes, push and e-mail, eSewa test mode, delivery, chat, rental agreement, new look (`CHANGELOG.md`). Ready to be tested on phones |
| Ready for real customers | **Not yet.** eSewa runs in test mode, the QR images are placeholders, the terms are not legally reviewed and there is no production environment |
| What comes next | `docs/roadmap.md`; the full gate before opening to the public is `docs/launch-checklist.md` |

## Two marketplace modes
One mode is active for everyone, and an admin switches it in the panel. A switch changes only what begins afterwards.

| Mode | What happens |
| --- | --- |
| **Managed Rental** (active) | Sapati handles the request, payment, deposit, handover, settlement and disputes, as described below |
| **Peer-to-Peer** | The Renter writes to the Owner in the app and they agree everything themselves. Sapati handles no money |

Peer-to-Peer stays off until version 1.1.0 is on people's phones and a lawyer has approved its terms
([admin guide](docs/admin-guide.md#switching-the-marketplace-mode)).

## How a Managed Rental works
1. Everyone uploads an ID; an admin checks it before any booking reaches payment.
2. The Renter requests dates. The Owner accepts, or the listing accepts automatically.
3. The Renter pays the rental fee, the refundable deposit and the Owner's delivery fee in one payment.
4. The Owner delivers the item, checks the Renter's original ID and types the Renter's six-digit handover code.
5. The item comes back, Sapati settles the booking, pays the Owner and refunds the deposit.

Prices, commission, deposits and late fees: `docs/business-rules.md`. What the system does by itself and what a person does:
`docs/honesty-rules.md` and `docs/limitations.md`.

## Quick start
```bash
git clone https://github.com/rcmohan25-web/Rental.git && cd Rental
flutter pub get                            # Flutter 3.47.3, see docs/development/setup.md
cd apps/mobile && flutter run              # runs on in-memory data, no keys needed
```
The admin panel runs the same way from `apps/admin_web` with `flutter run -d chrome` (admin@sapati.test / admin12345, a
login that exists only in the in-memory data). To use a real backend, fill in `env/dev.json` as described in
`docs/development/setup.md`.

## Repository layout
```
apps/mobile/            Android app
apps/admin_web/         admin panel (Flutter Web, Cloudflare Pages)
packages/rental_core/   theme, widgets, money rules, formatters, constants
packages/rental_data/   models, repository interfaces, in-memory and Supabase implementations, PDF documents
supabase/               migrations, seed, SQL tests, Edge Functions
shared/fixtures/        money cases shared by the Dart and SQL tests
tools/  scripts/        release check, SQL test runner, demo users, brand tools, platform bootstrap
env/                    example configuration (real env files are git-ignored)
docs/                   product, architecture, development and operations documents
```

## Common commands
| Task | Command |
| --- | --- |
| Format and analyze | `dart format .` then `flutter analyze` |
| Dart tests | `flutter test` in each of the two packages and two apps |
| SQL tests, no Docker | `python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed` |
| SQL tests on the Supabase stack | `python -B supabase/tests/run_local_regression.py fresh` |
| Release preflight | `bash tools/release_check.sh` |
| Release | `docs/operations/release-runbook.md` |

## Documentation
Start at `docs/README.md`. To change something, read `CONTRIBUTING.md` first.

## Credits and licence
Originally built by Mohan Rokaya, Smaran Aryal and Srijan Bisural. Licence: `LICENSE`.
