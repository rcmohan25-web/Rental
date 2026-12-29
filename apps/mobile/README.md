# apps/mobile (Rental, Android)

Renter and Owner app, version **1.0.0+1**. Package id `com.sapati.rental`, launcher label **Rental**.

## Run
```bash
cp ../../env/dev.example.json ../../env/dev.json   # Supabase URL and anon key
flutter run --dart-define-from-file=../../env/dev.json
```
Without the env file a **development** build runs on in-memory fakes, so every screen works offline. Fake mode: sign-up works in
memory; the Renter, Owner and payment fakes share one fake booking store (send a request in Explore, open Listings >
Requests inbox as the fake Owner, accept, follow it in Bookings); the fake Owner also has a booking ready to hand over
and demo earnings. Admin steps need the admin panel. A **release** build without usable keys shows only "Rental cannot
start" and a code (`docs/environments.md`).

## Structure
```
lib/main.dart, app.dart          entry and MaterialApp.router
lib/router/mobile_router.dart    auth redirect, bottom-bar shell, aggregates each feature's routes.dart
lib/config/app_env.dart          build-time config; appVersion is recorded with every terms tick
lib/shared/                      shared helpers, below
lib/features/<feature>/          one folder per feature, see each README
assets/brand/, assets/payment_qr/  brand images; static eSewa, Khalti and bank QR images
integration_test/                on-device smoke test
```

| Feature | Screens |
| --- | --- |
| `auth` | animated splash, welcome, How Rental works, log in, sign up with the optional ID step |
| `profile_kyc` | profile, Verify identity, saved listings, delete account, terms you accepted (PDF), About |
| `explore`, `item_details` | listings with filters; details, ratings, then dates, cost and request (Managed Rental) or Contact Owner (Peer-to-Peer) |
| `renter_bookings` | My bookings, booking detail, payment, receipt, refund, rating prompt |
| `notifications`, `reviews` | notification centre; rate a completed booking |
| `owner_listings`, `owner_inbox` | listings and the form; requests with the owner terms tick |
| `owner_handover_return`, `owner_earnings` | handover with code and evidence, return, damage; earnings |
| `gateway_payment` | eSewa checkout in a web view (`/pay/esewa/:id`, test mode) |
| `delivery` | delivery address and map pin (`/delivery/address`) |
| `chat` | booking chat (`/chat/:id`) |
| `messages` | Peer-to-Peer: Messages, conversation, first message, blocked people |
| `agreement` | the rental agreement: print, share, check a printed copy (`/agreement/:id`) |

## Navigation
Signed out: `/splash`, `/welcome`, `/onboarding`, `/login`, `/sign-up`, `/sign-up/id`. Tabs: Explore (`/explore`),
Bookings (`/bookings`), Listings (`/listings`), Profile (`/profile`). Full-screen routes: `/item-details/:id`,
`/listings/new`, `/listings/:id/edit`, `/inbox`, `/handover`, `/handover/:id`, `/handover/:id/return`,
`/handover/:id/damage`, `/earnings`, `/bookings/:id`, `/bookings/:id/pay`, `/notifications`, `/messages`, `/messages/new/:itemId`,
`/messages/blocked`, `/conversation/:id`, `/reviews/:bookingId`,
`/profile/verify-id`, `/profile/saved`, `/profile/delete-account`, `/profile/terms`, `/profile/terms/view`, `/profile/about`.

## Shared helpers (use them, do not copy them)
- `ensureIdSubmitted(context, ref)` (`shared/id_gate.dart`): the ID gate dialog before requesting, publishing or accepting.
- `imageSelectorProvider` (`shared/image_selector.dart`): camera or gallery, about 1080 px and 300 KB, EXIF and location removed.
- `AppEnv.appVersion`: send it with every terms tick.
- `listingModeProvider`, `marketplaceModeProvider` (`shared/marketplace_mode.dart`): the active marketplace mode. It only decides
  what is shown; the server checks.
- `BackToExplore` and `backToExploreButton` (`shared/back_to_explore.dart`): for every screen a link or push can open first.
- `retryLostConnection` (`shared/retry.dart`): which failed reads providers repeat.
- `MessagesButton`, `NotificationBell`, `showReportDialog`, `FavouriteButton`, `friendlyError`, `onlineProvider` (offline bar).
- `AppStatusBanners`, `appStatusProvider` (`shared/app_status.dart`): "please update" and service notice bars.
- Brand images: `shared/brand_assets.dart`; the R mark is `RentalMark` from `rental_core`.

## Tests
`flutter test` (auth redirect, profile and KYC, Explore, item details, payment, next step, Renter handover, Owner
listings, inbox and handover, notifications, reviews, terms, push settings, eSewa, chat, both marketplace modes, the way back, agreement, branding); device: `flutter test integration_test/app_smoke_test.dart -d <device id>`.

## Release
- Version in `pubspec.yaml` equals the `AppEnv.appVersion` default; release builds pass `APP_VERSION`.
- Signing from `android/key.properties` (git-ignored; copy `key.properties.example`); without it a release build uses the
  debug key (never share that APK). CI signs from secrets in `.github/workflows/release.yml`; procedure in
  `docs/operations/release-runbook.md`.
- Icons, adaptive and themed icons, native and Android 12+ splash come from the brand pack (`docs/brand/README.md`).
- The `android/` folder was created once by `scripts/bootstrap.sh` and is committed; it declares the INTERNET permission.

## Third-party pieces
`webview_flutter` (eSewa page), `flutter_map` with `latlong2` (OpenStreetMap pin), `url_launcher` ("See on Google Maps";
the manifest has a `<queries>` entry for https links), `firebase_messaging` (push, off without the Firebase keys) and
`sentry_flutter` (crash reports, off without `SENTRY_DSN`). Setup: `docs/operations/feature-setup.md`.
