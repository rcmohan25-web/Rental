# rental_data

Models and repositories.

```
lib/models/                 one hand-written file per entity (FROZEN after Phase 0)
lib/repositories/           abstract interfaces, one file per actor
lib/repositories/supabase/  real implementations      (Srijan)
lib/repositories/fake/      in-memory fakes for UI work (feature owner)
```

Rules
- Models and `docs/api-contract.md` are written by **Smaran and Srijan** in Phase 0, then frozen.
  Changing them needs a PR approved by all three.
- Frontends code against the abstract interfaces with the **fake** implementation until the RPCs land.
- No `freezed`, no `build_runner`, no generated files in git. Use `equatable` and hand-written `fromJson` / `toJson`.
- One file per actor in `repositories/` so two people never edit the same file.

## Phase barrels (one per owner, so nobody edits a shared barrel)
- `repositories/phase2/` (Build 0.5) and `repositories/phase3/` (Build 0.6): `admin_ops.dart` (Mohan), `borrower_ops.dart` (Smaran), `renter_ops.dart` (Srijan).
- Build 0.6 adds `AdminCaseRepository`, `AdminLedgerRepository`, `AdminUserRepository`, `BorrowerHandoverRepository`, `RenterHandoverRepository`, their fakes (all on the shared `FakeBookingStore`, which now also applies the Phase 3 rules), `ledger_kind.dart` (`ledgerTypeFromDb`: the database kind `lender_earning` is the model's `renter_earning`), and the Supabase implementations (Srijan).
- `repositories/phase4/` (Build 0.7, all written by Mohan): `admin_ops.dart` (`AdminOverviewRepository`, `AdminAnalyticsRepository`, `AdminAuditRepository`, `AdminReportRepository` and fakes) and `app_ops.dart` (`NotificationRepository`, `ReviewRepository`, `ReportRepository`, `FavouriteRepository`, `AccountRepository` and fakes). Supabase implementations: `supabase/supabase_admin_insight_repositories.dart` and `supabase/supabase_engagement_repositories.dart`. `AdminLedgerRepository.markPaid` takes an optional payout screenshot (`ImageUpload? proof`). No frozen model changed: the Phase 4 types live next to their interfaces.
- `repositories/phase5/release_ops.dart` (Build 0.8, Mohan): `AppStatusRepository` (`get_app_status`, also signed out), `TermsHistoryRepository` (`get_my_terms_acceptances`), `AdminReleaseRepository` (`admin_release_status`, `admin_record_terms_review`, the two release settings), with the models `AppStatus`, `AcceptedTerms`, `ReleaseCheck`, `ReleaseTerms`, `ReleaseStatus` and `compareAppVersions` in `release_repositories.dart`; fakes in `fake/fake_release_repositories.dart` (one `FakeAppStatusRepository` shared by the admin fake and the apps); Supabase implementations in `supabase/supabase_release_repositories.dart`. `RentalBackend.appStatus()`, `termsHistory()`, `adminRelease()`. No frozen model changed.
- Tests added in Build 0.8: `test/phase5_release_test.dart` and `test/release_lifecycle_test.dart` (the whole lifecycle, request to payout, on one fake store).
