# Contributing: Smaran

Team rules: root `CONTRIBUTING.md`.

## Folders you own (CODEOWNERS `@Smaran-Aryal`)
`apps/mobile/lib/features/{explore,item_details,borrower_bookings,notifications,reviews}`,
`apps/admin_web/lib/features/{analytics,audit_log}`, `packages/rental_core/lib/money/`,
`packages/rental_core/lib/widgets/terms_checkbox.dart`, `shared/fixtures/money_cases.json`, `apps/mobile/integration_test/`,
`docs/test-plan.md`; with Srijan: `packages/rental_data/lib/models/`, `repositories/` interfaces, `docs/api-contract.md`.
You are also a second reviewer on most of Mohan's folders.

## Branches and PRs
- `feature/<phase>-borrower`, `feature/<area>-smaran`.
- A change to `money.dart` must come with fixture cases in `money_cases.json`, and Srijan must confirm the SQL matches
  (the corrections suite reads `supabase/tests/approved_money_cases.json`).
- A change to models or the contract needs the `contract-change` label and three approvals.

## Before every PR
```bash
dart format .
flutter analyze
(cd packages/rental_core && flutter test)
(cd packages/rental_data && flutter test)
(cd apps/mobile && flutter test)
(cd apps/admin_web && flutter test)     # when analytics or audit_log changed
```

## Rules for your screens
Every number comes from `Money`; nothing is calculated in a widget. Handle loading, empty and error states. Use the
shared helpers (`ensureIdSubmitted`, `NotificationBell`, `friendlyError`). Payment screens always show the manual
payment label. New notification events get a title in `notification_text.dart`.

## QA duties
Keep `docs/test-plan.md` (inventory and manual checklists) and `docs/release/test-log.md` current; record your runs in
your `EVIDENCE.md`; open an issue for every failed row.
