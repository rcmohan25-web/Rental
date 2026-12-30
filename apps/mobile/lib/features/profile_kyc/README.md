# profile_kyc

Profile edit, ID upload with consent notice, verification status banner, ID gate.

Layout
- `routes.dart`: `/profile` (Profile tab) and `/profile/verify-id`.
- `application/profile_providers.dart`: `profileRepositoryProvider`, `kycRepositoryProvider`, `myProfileProvider`, `myKycStatusProvider`.
- `presentation/profile_kyc_screen.dart`: edit name, phone, area; ID status; sign out.
- `presentation/verify_id_screen.dart`: the ID form or the current status.
- `presentation/widgets/id_upload_form.dart`: ID photo, face photo, consent notice, misuse warning, own-ID confirmation, submit. Also used by the sign-up ID step.
- `presentation/widgets/kyc_status_banner.dart`: none, pending, verified, rejected (with reason).

The ID gate for other features lives in `apps/mobile/lib/shared/id_gate.dart`:
`if (!await ensureIdSubmitted(context, ref)) return;` before sending a request, publishing a listing or accepting a request.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.

## Password and e-mail
- **Change password** (`/profile/change-password`): needs the current password; signs the other devices out.
- **Change e-mail** (`/profile/change-email`): needs the current password, then a code from the old **and** the new
  address. Until both are given the old address stays.

## Saved listings and account deletion
- Profile has the notification bell, **Saved listings** (`/profile/saved`, the heart on item details), a link to
  Notifications and **Delete my account** (`/profile/delete-account`).
- Delete account explains what is erased and what Sapati keeps, needs DELETE typed, and calls the `delete-user` Edge Function
  (`AccountRepository`). It is refused with a clear reason while a booking is in progress, a case is open or a payout is
  still due. On success the user is signed out.

## Accepted terms and About
- **Terms you accepted** (`/profile/terms`, also `/profile/terms?booking=<id>` from a booking): every terms version the
  user ticked, newest first (`TermsHistoryRepository`, RPC `get_my_terms_acceptances`). A row opens
  `/profile/terms/view` (the `AcceptedTerms` is passed as `extra`) with the full text, **Share as PDF** and **Print**
  (`printing`). The PDF is built by `application/terms_pdf.dart` (`pdf` package, built-in fonts; `pdfSafe` maps
  characters outside Latin-1) and always carries the two honesty lines.
- **About Rental** (`/profile/about`): version (`AppEnv.appVersion`), supported or update required, the honesty rules,
  "your data in short", links to Help and contact and the privacy policy (feature `legal`), open source licences.
- The app status bars (update required, service notice) live in `apps/mobile/lib/shared/app_status.dart` and are shown
  by the main shell on the four tabs.
- The mobile number is needed before borrowing or lending (validated with `NepaliPhone`, saved through `set_my_phone`).
  The profile can be saved without one, but a saved number cannot be cleared. The gate in `apps/mobile/lib/shared/id_gate.dart` asks for it in a dialog when it is missing.
