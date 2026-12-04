# shell

**Owner: Mohan.** Side navigation, layout, sign-in and the admin role guard.

- `presentation/admin_shell.dart`: AppBar titled "Rental Admin" with a sign-out button, side nav (drawer on narrow screens).
- `presentation/admin_side_nav.dart`: navigation entries (Overview to Release checks), the brand logo on top and the app version at the bottom. Add a new admin screen here and in its feature's `routes.dart`.
- `presentation/admin_login_screen.dart`: `/login` (brand hero on wide screens). Shows "This account is not a Sapati admin." when a normal user signs in.
- `application/admin_guard.dart`: `AdminGate.redirect`. Not signed in goes to `/login`. A signed-in account whose profile is not an active admin is signed out and sent to `/login?denied=1`. The result is cached per user id. The database enforces the same rule on every admin read and RPC.
- `application/admin_providers.dart`: the repositories the panel uses (Build 0.6 adds cases, ledger and users) and the auth refresh listenable.
- `application/admin_error_messages.dart`: `adminErrorText(error, overrides: {...})`, one admin-safe text per contract code (Build 0.6 adds the Phase 3 codes and per-screen overrides).
- `presentation/ask_reason_dialog.dart`: one required reason (declines, rejections, suspensions, code resets, payout references).
- `presentation/case_decision_dialog.dart` (Build 0.6): `askCaseDecision`, a required note and, for a deduction, an amount from 1 to the deposit.
- `presentation/evidence_photo.dart` (Build 0.6): `EvidencePhoto` and `EvidenceStrip`, private photos by signed URL, tap to enlarge.

Without SUPABASE_URL and SUPABASE_ANON_KEY the panel runs on fakes: admin@sapati.test / admin12345.
