# rental_data

Models, repository interfaces, in-memory fakes and Supabase implementations. Contract: `docs/api-contract.md`.

```
lib/models/                    hand-written models (frozen: contract-change PR, three approvals)
lib/repositories/*.dart        abstract interfaces, one file per actor or area
lib/repositories/fake/         in-memory fakes; FakeBookingStore is the one fake database the Borrower, Renter and admin fakes share
lib/repositories/supabase/     Supabase implementations (Srijan; Phase 3 to 5 written by Mohan); supabase_helpers.dart maps errors to AppException(code)
lib/repositories/backend.dart  RentalBackend: the only place that picks Supabase (keys present) or fakes
lib/repositories/phase2..5/    per-owner barrels so nobody edits a shared export file
```

## Rules
- No `freezed`, no `build_runner`; `equatable` and hand-written `fromJson`/`toJson`. Only those know database names.
- Every interface has a fake and a Supabase implementation, and the fake follows the same rules as the SQL.
- Types added after the freeze (Phase 3 to 5) live next to their interfaces, so no frozen model changed.
- `ledgerTypeFromDb` reads the database kind `lender_earning` as the model's `renter_earning`.

## Barrels and what they hold
| Barrel | Owner | Contents |
| --- | --- | --- |
| `phase2/` (`admin_ops`, `borrower_ops`, `renter_ops`) | Mohan, Smaran, Srijan | orders, payments, settings, terms; bookings and Borrower payments; Renter bookings |
| `phase3/` (same three) | Mohan, Smaran, Srijan | cases, ledger, users; Borrower handover (receipt, settlement); Renter handover, earnings |
| `phase4/admin_ops.dart`, `app_ops.dart` | Mohan | overview, analytics, audit, reports; notifications, reviews, reports, favourites, account |
| `phase5/release_ops.dart` | Mohan | `AppStatusRepository`, `TermsHistoryRepository`, `AdminReleaseRepository`, `compareAppVersions` |

## Tests (`cd packages/rental_data && flutter test`)
`models_test`, `min_deposit_models_test`, `fake_repositories_test`, `identity_fakes_test`, `listing_fakes_test`,
`borrower_payment_flow_test`, `renter_and_json_test`, `phase3_fakes_test`, `phase4_test`, `phase5_release_test`,
`release_lifecycle_test` (request to payout on one fake store).
