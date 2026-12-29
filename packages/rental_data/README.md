# rental_data

Models, repository interfaces, in-memory fakes and Supabase implementations. Contract: `docs/api-contract.md`.

```
lib/rental_data.dart           the one import for the apps
lib/models/                    hand-written models
lib/repositories/*.dart        abstract interfaces, one file per actor or area
lib/repositories/repositories.dart  exports every interface, grouped by domain
lib/repositories/fake/         in-memory fakes; FakeBookingStore is the one fake database all roles share
lib/repositories/supabase/     Supabase implementations; supabase_helpers.dart maps errors to AppException(code)
lib/repositories/backend.dart  RentalBackend: the only place that picks Supabase (keys present) or fakes
lib/documents/                 PDF documents (the rental agreement)
```

## Rules
- No `freezed`, no `build_runner`; `equatable` and hand-written `fromJson`/`toJson`. Only those know database names.
- A list that can grow returns a `ListPage` (contract section 1.3), never a list that is cut off silently.
- Every interface has a fake and a Supabase implementation, and the fake follows the same rules as the SQL.
- A change to a model or an interface that changes the contract follows the steps in `CONTRIBUTING.md`.
- `ledgerTypeFromDb` reads the database kind `lender_earning` as the model's `renter_earning`.

## Adding a repository
1. Write the interface in `lib/repositories/` and export it from `repositories.dart` under its domain.
2. Add the fake (export it from `fake/fakes.dart`) and the Supabase implementation.
3. Add a factory to `RentalBackend`, then test the fake and the JSON mapping.

## Tests
`cd packages/rental_data && flutter test`. The files are named after what they cover; `booking_lifecycle_test.dart` runs a
booking from request to payout on one fake store. See `docs/development/testing.md`.
