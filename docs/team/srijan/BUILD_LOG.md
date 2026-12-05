# Srijan's build log

Team overview: `docs/BUILD_LOG.md`.

| Build | PR | Branch | What Srijan delivered |
| --- | --- | --- | --- |
| 0.2 | #18 | `srijan/backend` | Initial schema (`20261123123544`: profiles, items, bookings with the exclusion constraint, settings, terms), `updated_at` triggers, 19 hardening migrations (privileges, roles and KYC, private profiles, audit, settings validation, snapshots, terms relations, listing details, decisions, payments, evidence, storage, ledger, account status, notifications, financial integrity, terms integrity, KYC corrections, settlement integrity); suites phase0 (101), corrections (85), legacy (10); `check_concurrent_overlap.py`; contract v0.2 reconciled with Smaran's v0.1. |
| 0.4 | #30 | `feature/phase1-data-listings` | Migrations `20261126010000` (public items view, soft delete, `delete_item`, public settings, minimum deposit setting) and `010100` (minimum deposit snapshot, 6-argument calculator); seeds `seed.sql` and `demo_seed.sql`; `phase1_regression.test.sql` (40); Supabase repositories (auth, profile, KYC, admin KYC, items with keyset pagination, settings, listings) and error mapping; final `RentalBackend`; Renter listings screens. |
| 0.5 | #37 | `feature/phase2-backend` | Migrations `20261127010000` to `010200` (payment channel, `admin_verify_payment`, handover code, idempotent request, `renter_decide_booking` with auto-decline, order decline, `cancel_booking`, `get_blocked_dates`, contact gate, reads, realtime); `phase2_regression.test.sql` (74); Supabase repositories for bookings, payments, Renter bookings and the admin; final Phase 2 `backend.dart`; Renter inbox with the renter terms tick. |
| 0.6 | #41 | `feature/phase3-backend` | Built by Mohan for Srijan (see Mohan's log): handover, cases, ledger and reads migrations, `phase3_regression.test.sql` (129), Phase 3 Supabase repositories, Renter handover, return, damage and earnings. Srijan reviews and owns it. |
| 0.7, 0.8 | review of #42, #43 | | Review of the Phase 4 and 5 migrations, suites, Edge Functions and Supabase repositories built by Mohan. |
| 1.1 | #45 | `build-1.1` | Built by Mohan in Srijan's folders: migration `20261220010000_build11_reliability.sql`, `build11_reliability.test.sql` (54), runner counts, demo seed phones, payment retry key in the Supabase repository, `HandoverPhotosRepository` (interface, fake, Supabase), handover photos on the Renter handover list, `PHONE_REQUIRED` texts for listings and the inbox. Srijan reviews as CODEOWNER. |
| 1.2 | review | `build-1.2` | Built by Mohan in Srijan's folders: migration `20261222010000_build12_push_and_email.sql`, `build12_push_email.test.sql` (48), runner counts, Edge Function `deliver-notifications`, `PushRepository` (interface, fake, Supabase). Srijan reviews as CODEOWNER. |

## Open (Phase 5 gate)
Run `python -B supabase/tests/run_local_regression.py fresh` on the Docker stack and record it in your `EVIDENCE.md`;
check the Vault notice on the dev project; rehearse your parts of the demo; approve contract v2.1.
