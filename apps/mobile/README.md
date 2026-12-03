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
(rate the other person of a completed booking), `/profile/saved` (saved listings) and `/profile/delete-account`.

## Shared helpers (use them, do not copy them)
- `ensureIdSubmitted(context, ref)` from `shared/id_gate.dart`: the ID gate dialog.
- `imageSelectorProvider` from `shared/image_selector.dart`: camera or gallery, compressed to about 1080 px and 300 KB, EXIF and location removed. Override it in tests.
- `AppEnv.appVersion` from `config/app_env.dart`: pass it as `app_version` with every terms tick.
- Build 0.7: `NotificationBell` (put it in a tab screen's AppBar actions), `showReportDialog(context, ref, itemId: or userId:)`,
  `FavouriteButton(itemId:)`, `friendlyError(e)` for the Phase 4 error codes and the no-connection message, `onlineProvider`
  (checks the Supabase host every 15 seconds; always online in fake mode).

## Android folder
Created once by `scripts/bootstrap.sh` (or `.ps1`) and committed. The main AndroidManifest declares the INTERNET permission (release builds need it). If the Android build fails with a plugin version message, raise the version in `android/settings.gradle.kts` as the message says.
