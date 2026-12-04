# apps/mobile (Rental, Android)

Borrower and Renter app. Package id `com.sapati.rental`, launcher label **Rental**, launch splash in brand navy.

## Run
```bash
cp ../../env/dev.example.json ../../env/dev.json   # fill in your keys
flutter run --dart-define-from-file=../../env/dev.json
```
Without the env file (or without the two keys) the app runs on the in-memory fakes, so every screen can be tried offline.
In fake mode the seeded admin is admin@sapati.test / admin12345 and sign-up works in memory. The Borrower, Renter and
payment fakes share one fake booking store: send a request in Explore, open Listings > Requests inbox (you act as the
fake Renter), accept, then follow the booking in Bookings. The admin steps need the admin panel and the live backend. Since Build 0.6 the
fake Renter has a booking ready to hand over (Listings > Handovers and returns) and demo earnings (Listings > Earnings).
The Borrower of that seeded booking is another fake user, so to see a real code follow one booking end to end on the live
backend.

## Structure
```
lib/main.dart, app.dart          entry and MaterialApp.router (Mohan)
lib/router/mobile_router.dart    auth redirect, bottom-bar shell, each feature's routes (Mohan)
lib/config/app_env.dart          build-time config, including appVersion recorded with terms ticks (Mohan)
lib/shared/                      image_selector (photo + compression), id_gate, main_shell with the offline bar,
                                 notification_bell, report_dialog, favourite_button, friendly_errors, connectivity (Mohan)
lib/features/<feature>/          one owner per folder, see each README
assets/payment_qr/               static eSewa, Khalti and bank QR images (see its README)
```

| Feature | Owner |
| --- | --- |
| auth, profile_kyc | Mohan |
| explore, item_details, borrower_bookings, notifications, reviews | Smaran |
| renter_listings, renter_inbox, renter_handover_return, renter_earnings | Srijan |

## Navigation
`/splash` then `/welcome`, `/login`, `/sign-up`, `/sign-up/id` for signed-out users. After sign-in the bottom bar has Explore (`/explore`),
Bookings (`/bookings`), Listings (`/listings`) and Profile (`/profile`). Detail and form screens (`/item-details/:id`, `/listings/new`,
`/profile/verify-id`, `/bookings/:id`, `/bookings/:id/pay`, `/inbox`, `/handover`, `/handover/:id`, `/handover/:id/return`,
`/handover/:id/damage`, `/earnings`) hide the bar. Build 0.7 adds `/notifications` (the bell on every tab screen), `/reviews/:bookingId`
(rate the other person of a completed booking), `/profile/saved` (saved listings) and `/profile/delete-account`. Build 0.8 adds
`/profile/terms` (terms you accepted, `?booking=<id>` for one booking), `/profile/terms/view` (one version with Share as PDF
and Print) and `/profile/about`.

## Shared helpers (use them, do not copy them)
- `ensureIdSubmitted(context, ref)` from `shared/id_gate.dart`: the ID gate dialog.
- `imageSelectorProvider` from `shared/image_selector.dart`: camera or gallery, compressed to about 1080 px and 300 KB, EXIF and location removed. Override it in tests.
- `AppEnv.appVersion` from `config/app_env.dart`: pass it as `app_version` with every terms tick.
- Build 0.7: `NotificationBell` (put it in a tab screen's AppBar actions), `showReportDialog(context, ref, itemId: or userId:)`,
  `FavouriteButton(itemId:)`, `friendlyError(e)` for the Phase 4 error codes and the no-connection message, `onlineProvider`
  (checks the Supabase host every 15 seconds; always online in fake mode).

- Build 0.8: `AppStatusBanners` and `appStatusProvider` from `shared/app_status.dart` (minimum version and service notice,
  shown by the main shell; a failing call shows nothing), `currentAppVersionProvider` (override it in tests).

## Release (Build 0.8)
- Version `1.0.0+1` in `pubspec.yaml`, equal to the `AppEnv.appVersion` default; release builds pass `APP_VERSION`.
- Signing: `android/key.properties` (git-ignored, copy `android/key.properties.example`) and the upload keystore in
  `android/app/`; without them a release build uses the debug key (never share such an APK). CI signs from secrets:
  `.github/workflows/release.yml`, procedure in `docs/release/release-runbook.md`.
- Brand pack applied (Build 0.8 update 1, `docs/brand/README.md`): launcher, round and adaptive icons (with a monochrome
  layer for Android 13 themed icons), native launch screen and Android 12+ system splash, the **animated splash**
  (`features/auth/presentation/splash_screen.dart`, the R draws itself on), the welcome screen on the brand landing
  background, **How Rental works** (`/onboarding`, three illustrated pages), the brand header on Log in and Create
  account. Images in `assets/brand/` (`shared/brand_assets.dart`); the R is drawn by `RentalMark` from `rental_core`.
- Integration test on a device: `flutter test integration_test/app_smoke_test.dart -d <device id>`.
- New packages: `pdf`, `printing` (accepted terms PDF); dev: `integration_test`.

## Android folder
Created once by `scripts/bootstrap.sh` (or `.ps1`) and committed. The main AndroidManifest declares the INTERNET permission (release builds need it). If the Android build fails with a plugin version message, raise the version in `android/settings.gradle.kts` as the message says.
