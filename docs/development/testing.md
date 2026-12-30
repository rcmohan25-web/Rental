# Testing

| Level | Checks | Runs in |
| --- | --- | --- |
| Unit | Money, models, repository rules on in-memory data | `flutter test`, CI |
| Widget | Screens and what they allow | `flutter test`, CI |
| SQL | Every database rule, amount and permission, as real client roles | standalone runner and Supabase stack, CI |
| Live | The apps' data layer against a real Supabase: accounts and their e-mails, two-step sign-in, one booking from sign-up to payout, a switch of the marketplace mode, one Peer-to-Peer conversation | local stack (`tools/run_live_tests.sh`), CI |
| Load | Hundreds of people at once on 100,000 accounts, against [speed goals](../operations/load-test.md) | local stack (`tools/load_test.mjs`), by hand |
| Restore | The newest backup gives a working product again | `restore-test.yml`, weekly |
| Edge Functions | Signature and callback helpers of eSewa | `deno test`, by hand |
| Device | The app starts and every tab opens, on in-memory data | by hand |
| Manual | The whole flow on two phones and Chrome | [release test list](../operations/release-test-matrix.md) |

## Commands
```bash
dart format --output=none --set-exit-if-changed apps packages
flutter analyze
for d in packages/rental_core packages/rental_data apps/mobile apps/admin_web; do (cd "$d" && flutter test); done

# Database: plain PostgreSQL, no Docker (50 migrations, 1,466 assertions)
python3 -B tools/sql_standalone/run_standalone.py --install-shim --seed
# Database: the full Supabase stack with real pgTAP
python -B supabase/tests/run_local_regression.py fresh

# The apps' data layer on the local Supabase stack (Docker)
supabase start
bash tools/run_live_tests.sh

# The scripts in tools/
node --test tools/*.test.mjs tools/backup/*.test.mjs

deno test supabase/functions/_shared/esewa_test.ts
cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device id>
```

## Dart tests
Files are named after what they cover.

| Package | Files | Covers |
| --- | --- | --- |
| `rental_core` | `money_test` | Every case in `shared/fixtures/money_cases.json`: fee, deposit with the minimum, commission, delivery fee, late fee |
| | `backend_keys_test`, `startup_blocked_test` | A release refuses to start without usable keys |
| | `list_page_test` | A page of a long list, its "Show more", long tables |
| | `phone_test`, `terms_checkbox_test`, `theme_test`, `layout_widgets_test`, `rental_mark_test`, `retry_test`, `constants_and_widgets_test` | Phone rule, which failed reads are repeated, shared widgets, brand colours and contrast |
| `rental_data` | `models_test`, `min_deposit_models_test`, `owner_and_json_test` | Reading and writing database rows |
| | `fake_repositories_test`, `identity_fakes_test`, `listing_fakes_test` | Request, ID and listing rules |
| | `renter_payment_flow_test`, `handover_settlement_test`, `booking_lifecycle_test` | The booking from request to payout on one shared store |
| | `payments_delivery_chat_test`, `rental_agreement_test`, `handover_photos_test` | eSewa, delivery, auto-accept, chat, moderation, agreement, photos |
| | `engagement_and_admin_test`, `app_status_and_terms_test`, `push_settings_test` | Notifications, reviews, reports, admin reads, app version, accepted terms, push settings |
| | `table_changes_test` | A refused live connection shows no error, reads now and then, and connects later |
| | `prohibited_items_test`, `complaints_test`, `role_words_test`, `marketplace_test`, `conversations_test` | Prohibited items, complaints, old role words, marketplace mode, Peer-to-Peer |
| `mobile`, `admin_web`, `rental_core` | `accessibility_test` | Every screen from the router: touch size, names, contrast, text twice as large (app), 200% and 400% zoom (panel); shared states and colours. A new screen is checked by itself |
| `mobile` | `journeys_test` | New listing step by step, leaving the form, the tabs in both modes, search |
| | `account_access_test` | Forgot password, e-mail confirmation, change password and e-mail |
| | `auth_redirect_test`, `profile_kyc_test`, `app_start_test`, `branding_test` | Sign-in guard, profile and ID, start-up |
| | `explore_screen_test`, `item_details_screen_test`, `deposit_minimum_test`, `next_step_test`, `payment_screen_test`, `renter_handover_test` | The Renter's screens |
| | `owner_listings_test`, `owner_inbox_test`, `owner_handover_test` | The Owner's screens |
| | `marketplace_mode_test` | The whole app in both modes: listing, first message, terms, Messages, block, report, a mode that changes meanwhile |
| | `long_lists_test` | Old bookings, handovers, earnings and notifications stay in reach |
| | `notifications_back_test` | Every way into Notifications leads out again; which failed reads are repeated |
| | `esewa_and_chat_test`, `rental_agreement_test`, `notifications_reviews_account_test`, `app_status_and_terms_test`, `push_settings_test` | The other features |
| `admin_web` | `overview_test`, `overview_reports_audit_test`, `kyc_queue_test`, `orders_payments_test`, `cases_ledger_users_test`, `settings_values_test`, `release_checks_test`, `marketplace_test`, `esewa_and_moderation_test`, `agreements_and_login_test` | Each admin page |
| | `long_lists_test` | Order, next page, failed page, sums of the ledger, audit log to its first entry |
| | `two_step_test` | The second sign-in step: code, set-up, "Not now", no answer |

## SQL suites
In `supabase/tests/`; each runs in a transaction that is rolled back. The number of assertions is in `supabase/README.md`.

| Suite | Covers |
| --- | --- |
| `core_schema`, `integrity_rules` | Tables, constraints, privileges, snapshots, shared money cases |
| `catalogue_and_settings` | Listings, deletion, public settings, minimum deposit |
| `request_to_payment` | Requests, acceptance, payment proof, handover code, contact rules |
| `handover_to_settlement` | Evidence, wrong codes and lock, returns, damage, disputes, late fee, payouts |
| `jobs_and_engagement` | Scheduled jobs, notifications, reviews, reports, account deletion, photo removal |
| `release_readiness` | App version, notice, accepted terms, legal review, Release checks |
| `security` | 74 attacks run as signed-out and signed-in clients (`docs/security.md`) |
| `phone_and_retry_safety`, `push_and_email` | Required phone, retry keys, delivery queue |
| `esewa_gateway`, `auto_accept_and_delivery` | Forged, repeated and wrong payments; delivery fee, address and payment window |
| `trust_and_chat`, `operations`, `rental_agreement` | Photos, names, chat masking, operations status, frozen agreements |
| `speed_and_lists` | Every long list page by page without a gap or a repeat, access rules per person, indexes |
| `marketplace_modes`, `conversations` | Mode switches and what they refuse; Peer-to-Peer messages, terms, blocks, limits, privacy |
| `legacy_upgrade` | Upgrading a database with old data (legacy mode of the Supabase runner only) |

## What the tests do not cover
- The live tests cover the main paths only. Every other rule is tested in two halves: the Dart tests use in-memory data and
  the SQL tests use no app.
- pg_cron, Vault, Storage and Realtime are simulated in the standalone runner.
- eSewa's own pages, Firebase and Gmail are checked by hand.

## Speed
`python3 -B tools/sql_standalone/run_standalone.py --keep`, then `python3 -B tools/sql_standalone/speed_check.py <database> --seed`
fills that database with 100,000 accounts and prints the time of every list. Compare before and after a change of a list, an
access rule or an index. Many people at once: [load-test.md](../operations/load-test.md). Results so far: [ADR-005](../adr/ADR-005-scalability-strategy.md).

## Adding tests
Work on the marketplace modes needs a test for each of these: every function as signed-out, stranger, other party, suspended, admin
without and with the permission; a booking that goes on while the mode is switched; requests during a switch; the published app's
calls after a migration; and each screen in both modes, with a mode that changes while it is open.

A new rule gets an SQL test that shows who may **and who may not** use it. A money rule gets a case in the shared fixture
file first. Update the expected count in the runners when a suite grows.
