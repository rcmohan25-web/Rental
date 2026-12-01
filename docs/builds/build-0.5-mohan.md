# Build 0.5, Mohan (Phase 2: admin order, payment, terms and settings screens, shared fake store)

**Merge order: FIRST.** Smaran's and Srijan's Build 0.5 zips depend on files in this one.
Branch: `feature/phase2-admin`. Label the PR `phase-2`. It touches `packages/rental_data` (CODEOWNERS Smaran and Srijan must review).

## What this build delivers
- **Admin web (Mohan's folders):**
  - `orders`: status filters, both ID statuses per order, approve (blocked until both IDs are checked) or decline with a reason.
  - `payments`: proof image (signed URL), expected amount, amount received box, verify or reject with a reason. Verifying creates the handover code on the server.
  - `terms_manager`: three audiences, active version, publish a new version, history. Wording marked prototype, not legal advice.
  - `settings`: commission, deposit rate, minimum deposit, minimum declared value, late multiplier, grace, legal period, expiry, auto approve. Rates are typed as percent and stored as fractions. Banner "Applies to new requests from now on".
  - `shell`: repository providers for the four new repositories, `adminErrorText`, reason dialog.
- **Data seam (stub, Srijan replaces it):** interfaces `AdminOrderRepository`, `AdminPaymentRepository`, `AdminSettingsRepository`, `AdminTermsRepository`; fakes for all four; **`FakeBookingStore`**, the one in-memory booking database that the Borrower, Renter and admin fakes share; `BookingStatusDisplay` (one label and tone per status for both apps); `backend.dart` with the admin fake factories.
- **`rental_data.dart`** now exports three per-owner barrels (`phase2/admin_ops.dart`, `borrower_ops.dart`, `renter_ops.dart`). The last two are empty placeholders until Smaran's and Srijan's zips replace them, so nobody edits a shared barrel again.
- **Mobile:** `AppEnv.appVersion` (needed for every terms tick).
- **Tests:** `settings_values_test.dart`, `orders_payments_test.dart`.

## Not in this build (on purpose)
Users, settlement, disputes screens (Phase 3); analytics and audit log (Phase 4); admin screen for resetting a handover code (the RPC exists, the screen comes with the Phase 3 handover work).

## Checked here, and what was not
Nothing in this zip was compiled or run: no Flutter SDK was available. Run `dart format .`, `flutter analyze` and the tests before you push (CI rejects unformatted code). The generated files were written by hand in the project's style but not run through the formatter.

## Done when (Mohan's gate)
`flutter analyze` and tests pass, CI is green, the admin panel in Chrome (fake mode) lets you approve the demo order, verify the demo payment and publish a new terms version, and the settings screen saves a value.
