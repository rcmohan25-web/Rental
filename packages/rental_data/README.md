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

## Builds 1.3 to 1.5
`build13/` (`GatewayPaymentRepository`), `build14/` (`DeliveryRepository`, `AutoAcceptRepository`), `build15/`
(`ChatRepository`, `TrustRepository`, `AdminModerationRepository`), each with a fake and a Supabase implementation and a
`RentalBackend` factory. Model additions (contract v2.4 to v2.6): `Booking.deliveryFee`, `instant`, `paymentHoldUntil`
(`borrowerPays` includes the delivery fee), `Item.deliveryFee`, `autoAccept`, `lenderAvatarUrl`, `lenderIdVerified`,
`BookingContact` pin and `legalName`, `ListingInput.deliveryFee`. Tests: `test/build13_16_test.dart`.

## Build 1.7
`build17/`: `AgreementRepository` (`RentalAgreement`, `AgreementParty`, `AgreementTerms`) with a fake (frozen on first
read) and `SupabaseAgreementRepository` (`get_rental_agreement`, `verify_rental_agreement`), `RentalBackend.agreement()`.
`documents/agreement_pdf.dart`: `buildAgreementPdf` (signature lines for both parties, fingerprint on every page),
used by the mobile app and the admin panel; new dependency `pdf`. Test: `test/build17_test.dart`.
