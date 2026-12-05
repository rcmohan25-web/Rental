# Build log

The one team build log: one short entry per build. What each member delivered, how it was installed and what was
checked is in that member's own log (`docs/team/<member>/BUILD_LOG.md`); test runs are in `docs/team/<member>/EVIDENCE.md`.
Builds were delivered as zips (one per member from Build 0.4 to 0.6, one Mohan zip from Build 0.7) and merged as PRs.

| Build | Phase | Date | Delivered by | PRs |
| --- | --- | --- | --- | --- |
| 0.1 | 0 Skeleton | 21 to 23 Nov 2026 | Mohan | direct commits |
| 0.2 | 0 Completion | 25 Nov | Mohan; Srijan's first 21 migrations; Smaran's money library | #18, #19, #26 |
| 0.3 | 0 Contract freeze | 26 Nov | Mohan (contract v1.0, business rules) | direct commit |
| 0.4 | 1 Identity and listing | 27 to 28 Nov | Mohan, Smaran, Srijan | #29, #31, #30 |
| 0.5 | 2 Request to payment | 1 to 3 Dec | Mohan, Smaran, Srijan (zips) | #32, #34, #37 |
| 0.6 | 3 Handover, return, settlement | 3 Dec | Mohan, Smaran, Srijan (zips; Srijan's part built by Mohan) | #38, #39, #40, #41 |
| 0.7 | 4 Automation and hardening | 3 to 4 Dec | Mohan (whole phase) | #42 |
| 0.8 | 5 Release 1.0.0 + brand pack | 4 to 5 Dec | Mohan (whole phase) | #43 and follow-up commits |
| 0.9 | Documentation consolidation | 5 Dec | Mohan | #44 |
| 1.1 | 6 Reliability and contract gaps | 5 Dec | Mohan (all parts, directly in the local repository) | #45 |
| 1.2 | 7 Push and e-mail | 6 Dec | Mohan (all parts, directly in the local repository) | #46 |
| 1.3 to 1.6 | 8 eSewa test mode, auto-accept and delivery, 10 trust and chat, 9 operations | 6 Dec | Mohan (all parts, directly in the local repository) | branch `build-1.3-1.7` |
| 1.7 | UI refresh and rental agreement | 6 Dec | Mohan (all parts, directly in the local repository) | branch `build-1.3-1.7` |

## Build 0.1, Phase 0 skeleton
Monorepo from plan section 9 (Dart workspace, `apps/mobile`, `apps/admin_web`, `packages/rental_core`, `packages/rental_data`,
`supabase/`), CI workflows, CODEOWNERS, PR and issue templates, brand theme and shared widgets, placeholder screens for
every feature, setup guides and bootstrap scripts. Fixed after the first CI run: stray root Flutter files, Android Gradle plugin 9.1.1.

## Build 0.2, Phase 0 completion
Supervisor decisions recorded (`docs/business-rules.md`); `SettingKeys`, `PaymentChannel`, honesty texts; admin web
branding and Android launch splash; payment QR folder; ruleset file, Dependabot, `scripts/setup_github.mjs`.
In parallel: Srijan's initial schema and 19 hardening migrations with the Phase 0 and corrections SQL suites; Smaran's
`money.dart`, fixtures, models, fakes, Explore and Item details.

## Build 0.3, API contract v1.0 freeze
Contract v1.0 frozen (changes need a `contract-change` PR and three approvals); state machine; 20% deposit example.

## Build 0.4, Phase 1: identity and listing
Mohan: sign-up with the optional ID step, profile and Verify identity, ID gate, admin sign-in and ID queue, `RentalBackend`
seam. Srijan: Supabase repositories, public items view, soft delete, public settings, minimum deposit snapshot, listings
screens, seeds, Phase 1 suite (40). Smaran: minimum deposit in `money.dart`, settings and booking model change, live
Explore and Item details, `TermsCheckbox`, test plan. **Gate:** sign up, submit ID, list an item, see it in Explore.

## Build 0.5, Phase 2: request to payment
Mohan: admin Orders, Payments, Terms manager, Platform settings, shared `FakeBookingStore`. Smaran: live requests, My
bookings, booking detail, payment screen with QR, proof and the borrower terms tick, handover code and contact cards.
Srijan: payment, handover code and booking-flow migrations, Phase 2 suite (74), Supabase repositories, Renter inbox with
the renter terms tick. **Gate:** request to `payment_verified` on two phones and Chrome.

## Build 0.6, Phase 3: handover, return and settlement
Mohan: admin Disputes, Settlement and ledger, Users, the Phase 3 data seam and fakes for all actors. Smaran: receipt
confirmation and deposit refund status. Srijan's part (built by Mohan with access to Srijan's Supabase project):
`record_handover`, cases, ledger and read migrations, Phase 3 suite (129), Supabase repositories, Renter handover,
return, damage and earnings screens. SQL: 28 migrations, 423 assertions, 0 failures. **Gate:** full lifecycle with one damage case.

## Build 0.7, Phase 4: automation and hardening
One Mohan zip for the whole phase: pg_cron jobs (expiry, overdue, reminders, escalation notice) with "Run checks now";
notification centre and bell; ratings; reports with an admin screen; saved listings; admin Overview, Analytics, Audit log;
payout screenshots; account deletion (`delete-user`); retention of handover ID photos (`purge-identity-photos`,
`retention.yml`); offline bar. Update 2 (3 Dec): supervisor approved the late-return rule (migration `20261210010300`),
reminder timing, 30-day retention and deletion rules; test fixes. SQL: 32 migrations, 582 assertions, 0 failures.
Dart (Flutter 3.47.3, recorded in the Build 0.7 manifest after the test fixes): format clean, `flutter analyze` no issues, all four packages' tests passed.

## Build 0.8, Phase 5: release 1.0.0
One Mohan zip: handover code secret in Supabase Vault, `get_app_status` (minimum version, service notice), accepted terms
with PDF, legal review of terms, admin Release checks, security suite (74 attacks as real client roles), standalone SQL
runner (725 assertions, also a fast CI job), release pipeline (signed obfuscated APKs, admin zip, checksums, draft release),
demo scenario seed, release pack in `docs/release/`. Update 1 (4 Dec): Sapati brand pack applied (icons, animated
splash, welcome and onboarding, admin logo and hero).
Follow-up commits on `main` (4 to 5 Dec): migration `20261217020000_phase5_vault_move_fix.sql` (the first Vault move looked
for the wrong `vault.create_secret` signature and skipped the move on Supabase); `tools/cleanup_incomplete_data.sql`;
`config.toml` seed path; CI resets the database without the seed for pgTAP and caches and retries the Android NDK install.

## Build 0.9, documentation consolidation (5 Dec 2026)
No app or database behaviour change. Done directly in the local repository on branch `docs/build-0.9-documentation`.
- **One API contract** (`docs/api-contract.md` v2.1): proposals v1.1 to v1.4 and the generated RPC reference merged in;
  `tools/sql_standalone/rpc_reference.py` now rewrites its Appendix A.
- **One build log** (this file) plus one log per member; the 12 per-build manifests in `docs/builds/` removed.
- **Per-member documentation** in `docs/team/<member>/`: README (role, files, how to explain the code), BUILD_LOG,
  EVIDENCE (test runs moved from `docs/evidence/` and the test-plan log), CONTRIBUTING.
- `docs/business-rules.md` restored (its Phase 0 to 3 content was lost in Build 0.7).
- Removed: superseded status files (`supabase/IMPLEMENTATION_STATUS.md`, `PHASE2` to `PHASE5_STATUS.md`, folded into
  `supabase/README.md`), one-off patch scripts, the duplicate start-here, finished setup guides, `docs/branding.md`
  (merged into `docs/brand/README.md`), the Phase 0 Dart mapping (merged into the contract), the empty
  `status_transitions.json`, tracked `__pycache__` files, 26 `.gitkeep` files in folders that have content, an always-true
  placeholder test and the unused `PlaceholderView` widget.
- Every README refreshed to the 1.0.0 state.

## Build 1.2, Phase 7: push notifications and e-mail (plan v4.1)
Branch `build-1.2`. Migration `20261222010000_build12_push_and_email.sql`, suite `build12_push_email.test.sql` (48),
Edge Function `deliver-notifications`, setup guide `docs/setup/push-and-email.md`.
- **Database:** `device_tokens` (RPCs `register_device_token`, `remove_device_token`; a token moves to the user signed
  in on the phone; none kept after account deletion), `notification_preferences` (`get_my_notification_preferences`,
  `set_my_notification_preferences`), outbox `notification_deliveries` filled by a trigger on `notifications`,
  `service_claim_deliveries` and `service_finish_deliveries` (service role), `admin_delivery_status`, pg_cron job
  `rental-deliver-notifications` every minute calling the function through pg_net with Vault secrets.
- **Edge Function:** Firebase Cloud Messaging HTTP v1 (service-account token signed in the function) and Gmail SMTP on
  port 465 (Edge Functions may not use 25 or 587); 3 tries, invalid tokens removed.
- **E-mail decision:** no domain, so Gmail with an app password (Resend only delivers to its own account address
  without a verified domain). Sign-in e-mails use the same Gmail account as Supabase custom SMTP.
- **App:** Firebase started from `--dart-define` values (no Gradle plugin, no `google-services.json` in git),
  permission after sign-in, token registered and removed on sign-out, banner when a push arrives in the app, tapping a
  push opens the same screen as the bell; Push and e-mail settings screen (Profile, and the notifications screen).
- **Admin:** Overview card "Push and e-mail" (set up or not, counts for 24 hours, newest errors).
- Contract v2.3; release workflow passes the four Firebase values; limitations updated.
**Checks:** standalone runner, 36 migrations, 10 suites, **827 assertions, 0 failures**. Dart and the Edge Function not
compiled in the build environment: run `dart format .`, `flutter analyze` and the tests; deploy the function to dev and
send a test push (setup guide part 6).

## Builds 1.3 to 1.6 (plan v4.1): eSewa test mode, auto-accept and delivery, trust and chat, operations
Built together directly in the local repository on branch `build-1.3-1.7` (with Build 1.7, one PR). Four
migrations and four suites:
- **1.3 eSewa in TEST MODE** (`20261224010000_build13_esewa_gateway.sql`, suite 49): `payment_intents`,
  `start_gateway_payment` (amount from the snapshot, retry key: a double tap creates one payment),
  `service_complete_gateway_payment` called by the new Edge Function `esewa` after eSewa's server-side status check
  (moves the booking to `payment_verified` like `admin_verify_payment`; forged callbacks refused with
  `GATEWAY_MISMATCH`, replays harmless, wrong amounts and late payments become `refund_due` for a manual refund),
  settlement accepts eSewa payments (`rental_private.payment_is_verified`), job `expire_payment_intents`, setting
  `gateway_payments`. App: "Pay with eSewa" card and checkout in a web view; admin: read-only "eSewa payments" page.
  QR channels with proof and the admin check unchanged. Every eSewa screen says "Test mode: no real money".
- **1.4 Auto-accept and delivery** (`20261226010000_build14_auto_accept_delivery.sql`, suite 69): Renter-set delivery
  fee in the money formula and snapshot (Dart and SQL, new `delivery` fixtures; the Renter keeps all of it), Borrower
  delivery address with a map pin (profile default, per-booking copy), the contact gate extended to it, OpenStreetMap
  pin picker and "See on Google Maps", pick-up address retired from the listing form; auto-accept per listing with
  "apply to all", standing renter-terms tick per version, instant path to `awaiting_payment`, online payment only,
  30-minute hold (`payment_hold_minutes`) released by the job `release_payment_holds`; `ADDRESS_REQUIRED`
  (setting `delivery_address_required`), `ONLINE_PAYMENT_ONLY`.
- **1.5 Trust and chat** (`20261228010000_build15_trust_chat.sql`, suite 64): profile photos (bucket `avatars`),
  admin-set verified legal name (shown to the other party from `payment_verified`), trust summary and badges, review
  moderation, booking chat with realtime (RLS: parties and admins), contact masking until payment, report a message,
  one push per unread conversation; admin "Moderation" page and "Legal name" on Users.
- **1.6 Operations on free tiers** (`20261230010000_build16_operations.sql`, suite 16): Release checks shared with a
  service-only `service_ops_status` (job-failure and other alerts), Edge Functions `ops-check` and `backup-manifest`,
  workflows `ops-check.yml` (daily, opens an issue on a fail) and `backup-buckets.yml` (weekly, GPG-encrypted),
  Sentry free tier in both apps (off without `SENTRY_DSN`, no personal data), CSP in report-only mode for the admin
  panel (inline script moved to `web/loading.js`), Play App Bundle in `release.yml`, data-safety notes.
- Contract v2.4 to v2.7 (all three approve in the PR). Older suites: one line each turns `delivery_address_required` off
  (their bookings predate delivery); two Phase 4 job counts became "at least four".
**Checks:** standalone runner, 40 migrations, 14 suites, **1,025 assertions, 0 failures**, seed applied; Appendix A
regenerated (92 callable, 9 internal); Edge Functions type-checked with Deno 2.9 and `deno test` of the eSewa helpers
(7 passed); every Dart file parses. Dart **not compiled, analyzed or tested** in the build environment (no Flutter
SDK): run `flutter pub get`, `dart format .`, `flutter analyze` and the tests before the PR.

## Build 1.1, Phase 6: reliability and contract gaps (plan v4.1)
Worked directly in the local repository on branch `build-1.1` (no zips from now on). One migration,
`20261220010000_build11_reliability.sql`, and the suite `build11_reliability.test.sql` (54):
- **Release checks "Signed-out access is minimal" fixed.** On rental-dev and rental-demo the only extra function was
  `public.rls_auto_enable()`, an event-trigger function Supabase adds to new projects, executable by `anon`. The
  migration revokes EXECUTE from `PUBLIC` and `anon` on every public function outside the allow-list, and from app users
  on every trigger function.
- **Mobile number required.** Sign-up form field (Nepali mobile, `NepaliPhone` in `rental_core`, same rule as
  `rental_private.normalize_phone`), kept by `handle_new_user`; `set_my_phone`, `get_my_phone_status`; one account per
  number; setting `phone_required` (on); `PHONE_REQUIRED` on a new request, an accept and publishing; the app gate asks
  for the number in a dialog (`ensureIdSubmitted` now also checks the phone).
- **Retry key on `submit_payment_proof`** (`p_idempotency_key`): a double tap creates one payment.
- **General-terms acceptance** recorded with every tick (`general_terms_acceptances`).
- **Handover:** the item photos of pickup and return are now shown to both parties (`get_handover_photos`, storage
  policy for recorded item photos only); face and ID photos stay admin-only. Upload progress and retry already existed.
- Contract v2.2; admin setting "Mobile number required"; demo seeds give the demo users numbers.
- UI refresh mockups (mobile and admin, including the new admin sign-in) published for approval before restyling.
**Checks:** standalone SQL runner, 35 migrations, 9 suites, **779 assertions, 0 failures**. Dart not compiled in the
build environment (no Flutter SDK): run `dart format .`, `flutter analyze` and the package tests before the PR.

## Next
See `docs/release/limitations-and-future-work.md` (roadmap). Open release tasks: the
Phase 5 gate (test log matrix on two phones and Chrome, two timed rehearsals, backup recording, restore test, `v1.0.0`
published with a Sapati-signed APK, admin panel deployed, Release checks without a red line).

## Build 1.7 (plan v4.1): UI refresh and rental agreement
Built in the local repository on the same branch `build-1.3-1.7` as Builds 1.3 to 1.6 (one PR, at Mohan's request).
- **Rental agreement** (`20270102010000_build17_rental_agreement.sql`, suite `build17_rental_agreement` 25):
  `rental_agreements` (frozen content and SHA-256 fingerprint, no updates or deletes), `get_rental_agreement`
  (Borrower, Renter, admin; from `payment_verified`; both names with the verified legal name, phones, item, dates, every
  snapshot amount, delivery address, accepted terms; admin opening audited as `print_agreement`),
  `verify_rental_agreement` (check a printed fingerprint), `AGREEMENT_NOT_READY`. One PDF builder for both apps
  (`packages/rental_data/lib/documents/agreement_pdf.dart`): header, parties, rental, money, terms, notes, **signature
  lines for the Renter and the Borrower**, fingerprint on every page. Mobile: "Rental agreement (PDF)" on the booking
  (Borrower detail, Renter inbox and handover screens), print, share, check a printed copy. Admin: new
  "Rental agreements" page (open by booking id, print, check).
- **UI refresh** (mockups approved 5 Dec 2026): theme tokens and shared widgets first in `rental_core` (Plus Jakarta
  Sans bundled under the OFL, rounder corners, borderless cards with a soft shadow, `GradientHeader`, `SoftCard`,
  `SectionTitle`, `FloatingNavBar`, `BottomFormPanel`), then the screens: floating navy bottom bar, Explore with the
  navy gradient header and the search inside it, Log in and Create account with the form at the bottom of a navy
  screen, new admin login without the photo (gradient panel with the drawn R), admin side navigation with a pink pill
  on the selected page. Every other screen picks up the new theme (font, cards, chips, dialogs, sheets). Admin
  Overview already had no greeting.
- Contract v2.8 (additive).
**Checks:** standalone runner, 41 migrations, 15 suites, **1,050 assertions, 0 failures**, seed applied; Appendix A
regenerated (94 callable, 9 internal). New Dart tests: `rental_core/test/refresh_widgets_test.dart`,
`rental_data/test/build17_test.dart`, `apps/mobile/test/build17_mobile_test.dart`,
`apps/admin_web/test/build17_admin_test.dart`. Dart **not compiled, analyzed or tested** in the build environment (no
Flutter SDK): run `flutter pub get`, `dart format .`, `flutter analyze` and the tests before the PR.
