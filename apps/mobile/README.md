# apps/mobile (Rental, Android)

Borrower and Renter app, version **1.0.0+1**. Package id `com.sapati.rental`, launcher label **Rental**.

## Run
```bash
cp ../../env/dev.example.json ../../env/dev.json   # Supabase URL and anon key
flutter run --dart-define-from-file=../../env/dev.json
```
Without the env file the app runs on in-memory fakes, so every screen works offline. Fake mode: sign-up works in
memory; the Borrower, Renter and payment fakes share one fake booking store (send a request in Explore, open Listings >
Requests inbox as the fake Renter, accept, follow it in Bookings); the fake Renter also has a booking ready to hand over
and demo earnings. Admin steps need the admin panel.

## Structure
```
lib/main.dart, app.dart          entry and MaterialApp.router (Mohan)
lib/router/mobile_router.dart    auth redirect, bottom-bar shell, aggregates each feature's routes.dart (Mohan)
lib/config/app_env.dart          build-time config; appVersion is recorded with every terms tick (Mohan)
lib/shared/                      shared helpers (Mohan), below
lib/features/<feature>/          one owner per folder, see each README
assets/brand/, assets/payment_qr/  brand images; static eSewa, Khalti and bank QR images
integration_test/                on-device smoke test (Smaran)
```

| Feature | Owner | Screens |
| --- | --- | --- |
| `auth` | Mohan | animated splash, welcome, How Rental works, log in, sign up with the optional ID step |
| `profile_kyc` | Mohan | profile, Verify identity, saved listings, delete account, terms you accepted (PDF), About |
| `explore`, `item_details` | Smaran | listings with filters; details, ratings, dates, cost, request |
| `borrower_bookings` | Smaran | My bookings, booking detail, payment, receipt, refund, rating prompt |
| `notifications`, `reviews` | Smaran (built by Mohan) | notification centre; rate a completed booking |
| `renter_listings`, `renter_inbox` | Srijan | listings and the form; requests with the renter terms tick |
| `renter_handover_return`, `renter_earnings` | Srijan (built by Mohan) | handover with code and evidence, return, damage; earnings |

## Navigation
Signed out: `/splash`, `/welcome`, `/onboarding`, `/login`, `/sign-up`, `/sign-up/id`. Tabs: Explore (`/explore`),
Bookings (`/bookings`), Listings (`/listings`), Profile (`/profile`). Full-screen routes: `/item-details/:id`,
`/listings/new`, `/listings/:id/edit`, `/inbox`, `/handover`, `/handover/:id`, `/handover/:id/return`,
`/handover/:id/damage`, `/earnings`, `/bookings/:id`, `/bookings/:id/pay`, `/notifications`, `/reviews/:bookingId`,
`/profile/verify-id`, `/profile/saved`, `/profile/delete-account`, `/profile/terms`, `/profile/terms/view`, `/profile/about`.

## Shared helpers (use them, do not copy them)
- `ensureIdSubmitted(context, ref)` (`shared/id_gate.dart`): the ID gate dialog before requesting, publishing or accepting.
- `imageSelectorProvider` (`shared/image_selector.dart`): camera or gallery, about 1080 px and 300 KB, EXIF and location removed.
- `AppEnv.appVersion`: send it with every terms tick.
- `NotificationBell`, `showReportDialog`, `FavouriteButton`, `friendlyError`, `onlineProvider` (offline bar).
- `AppStatusBanners`, `appStatusProvider` (`shared/app_status.dart`): "please update" and service notice bars.
- Brand images: `shared/brand_assets.dart`; the R mark is `RentalMark` from `rental_core`.

## Tests
`flutter test` (auth redirect, profile and KYC, Explore, item details, payment, next step, Borrower handover, Renter
listings, inbox and handover, Phase 4 and 5 screens, branding); device: `flutter test integration_test/app_smoke_test.dart -d <device id>`.

## Release
- Version in `pubspec.yaml` equals the `AppEnv.appVersion` default; release builds pass `APP_VERSION`.
- Signing from `android/key.properties` (git-ignored; copy `key.properties.example`); without it a release build uses the
  debug key (never share that APK). CI signs from secrets in `.github/workflows/release.yml`; procedure in
  `docs/release/release-runbook.md`.
- Icons, adaptive and themed icons, native and Android 12+ splash come from the brand pack (`docs/brand/README.md`).
- The `android/` folder was created once by `scripts/bootstrap.sh` and is committed; it declares the INTERNET permission.

## Builds 1.3 to 1.6
- New packages: `webview_flutter` (eSewa test page), `flutter_map` + `latlong2` (OpenStreetMap pin), `url_launcher`
  ("See on Google Maps"), `sentry_flutter` (crash reports, off without `SENTRY_DSN`). Run `flutter pub get`.
- New features: `gateway_payment` (`/pay/esewa/:id`), `delivery` (`/delivery/address`), `chat` (`/chat/:id`);
  auto-accept screen `/listings/auto-accept`; shared `trust_summary.dart` and `monitoring.dart`.
- AndroidManifest: a `<queries>` entry for https links (Google Maps directions).
- Env file keys: `SENTRY_DSN`, `SENTRY_ENVIRONMENT` (optional). Setup: `docs/setup/builds-1.3-1.6.md`.

## Build 1.7
- New feature `agreement` (`/agreement/:id`): the rental agreement with print, share and "Check a printed copy";
  "Rental agreement (PDF)" on booking detail, the Renter's Requests and Handover screens, from payment verified on.
- UI refresh from the approved mockups: floating navy bottom bar (`FloatingNavBar`), Explore with the gradient header
  and the search inside it, Log in and Create account with the form at the bottom of a navy screen
  (`BottomFormPanel`, `shared/auth_brand_top.dart`; `shared/auth_header.dart` is no longer used). The font and card
  look come from `AppTheme` for every screen.
