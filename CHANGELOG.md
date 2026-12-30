# Changelog

What changed in the product, newest first. Versions follow [Semantic Versioning](https://semver.org). Contract versions
refer to `docs/api-contract.md`.

## Unreleased

Nothing yet.

## 1.1.0 (December 2026)

The first version with both marketplace modes. It is version `1.1.0+2` and needs all 50 database migrations and the Edge Function
`deliver-notifications` of the same version.

### In short
- **Two ways to rent.** Sapati runs one of them for everyone. In Managed Rental nothing changes for you. In Peer-to-Peer you write to
  the Owner of an item and agree everything yourselves. Managed Rental is active now.
- **New words:** the Owner lends an item, the Renter takes it.
- **Messages:** chat about a booking, block and report people, and get push notifications and e-mails.
- **Delivery** to an address you pin on the map, and **Auto-accept** for Owners.
- **eSewa** in test mode, next to payment by QR.
- **Your account:** forgot password, change password, change e-mail, help and contact, complaints with a number and a date.
- **Rental agreement** as a PDF for both sides.
- **Shorter forms, better search, larger and clearer text**, and errors that say what to do.

### Added
- **Push notifications and e-mail** for booking events, with settings per event (contract v2.3).
- **eSewa online payment in test mode**, checked by the server without an admin (v2.4). No real money moves.
- **Delivery:** the Owner delivers to the Renter's pinned address and sets a delivery fee; map and "See on Google Maps"
  (v2.5).
- **Auto-accept** per listing, with a 30-minute payment window (v2.5).
- **Trust and chat:** profile photos, verified legal name, badges, review moderation, booking chat that hides contact
  details until payment is verified (v2.6).
- **Operations:** daily operations check, weekly backup of the private photo buckets, optional crash reports, a
  Content-Security-Policy and a Play App Bundle (v2.7).
- **Rental agreement** as a PDF for both parties with a fingerprint to check a printed copy (v2.8).
- **Roadmap, launch checklist and environment guide** in `docs/`.
- **Forgot password, change password and change e-mail** in the app, with one-time codes instead of links. Saving a new
  password signs the other devices out.
- **E-mail confirmation** at sign-up, and a minimum password of 8 characters on the server. Hosted projects switch to
  these settings with `tools/setup_auth.mjs`.
- **Two-step sign-in for admins** with an authenticator app. The database refuses an admin session that owes the second
  step; a setting requires it from every admin, and Release checks counts who has not set it up (v2.9).
- **Alerts that reach a person:** payments, refunds and reports that wait for an admin, failed checks and outages open a GitHub
  issue assigned to the owner. It closes by itself.
- **Help and contact, company details and a privacy policy** in the app, open before sign-in too. Admins fill in the
  details under Settings and publish the policy under Terms. Until a legal review is recorded the app calls it a draft
  (v2.10).
- **Complaints** in the app with a number, a status and a deadline. Admins answer them on a new Complaints page, and the daily
  check fails when an answer is late. The 15 days are a draft value a lawyer must confirm (v2.11).
- **Prohibited items list:** a listing with a forbidden word in its title cannot be published. Admins keep the list. It is a
  draft until a lawyer checked it, and drones are switched off in it (v2.12).
- **Live tests:** the apps' data layer runs against a real Supabase stack in CI, including one booking from sign-up, ID check and
  payment proof to handover, return and payout.
- **Marketplace mode in the database:** Managed Rental or Peer-to-Peer, switched by an admin with a special permission and a
  reason. Every booking keeps the mode it began with. Managed Rental stays active (v2.13).
- **Peer-to-Peer conversations on the server:** a Renter writes to the Owner of a listing, without a booking. ID, terms,
  limits, reports and blocking included. (v2.14).
- **Marketplace Settings** in the admin panel: the active mode, what each mode means, the history, and a switch that needs a
  reason and the typed name of the mode. If another admin was faster, nothing is overwritten.
- **Long lists page by page** in the app and the admin panel: a list that is not complete says so and offers **Show more**. Work
  queues start with what waits longest, and the sums above the ledger and in Earnings count every row (v2.15).
- **The app in both modes:** in Peer-to-Peer a listing shows the asking price, says that Sapati does not handle money there, and
  offers **Contact Owner**. New: first message with the terms, Messages list, conversations, block and report, blocked people,
  and switches for message notifications. If the mode changes while a listing is open, the app says that nothing was sent.

- **Load test:** hundreds of people at once on 100,000 accounts, with speed goals. All are met on a test machine
  ([results](docs/operations/load-test.md)).
- **Weekly restore test:** the newest backups are restored into an empty Supabase and checked, photos included. If that fails, an issue
  tells the owner.
- **Release from one place:** a script checks that apps, changelog and tag have the same version and writes the release text. A test build
  for the phones is made before the tag, and the test list covers both modes.
- **Draft Peer-to-Peer terms** with the questions for the lawyer.
- **Steps for the production project** and a check that finds test or demo data in it. The workflows are ready for its secrets.

### Changed
- **Shorter ways through the app.** Sign-up asks for name, e-mail and password; the mobile number is asked for when it is first
  needed. A password is typed once and can be shown. A new listing has three short steps, and leaving it asks before anything is
  lost. In Peer-to-Peer the listing form, the Listings tab and the Bookings tab speak of asking prices and Messages.
- **Search** finds every word in any order, has a clear button, and offers the matching category when no title fits.
- **One look for loading, empty, error and success** in the app and the admin panel. An error stays readable for longer and is
  read aloud by a screen reader.
- **Darker pink on buttons, badges and the selected tab** (`#D61F69` instead of `#FF3D8B`), because white text on the brand pink is
  too pale to read. The logo keeps its pink.
- **Accessibility:** every screen is checked for contrast, touch size, names for screen readers and text twice as large
  ([review](docs/design/accessibility-review.md)).
- **Faster database:** Explore, search, access rules and admin lists use indexes, and requests for different listings no longer wait
  for each other. Measured with 100,000 accounts: search and Explore under 3 ms, admin queues 0.1 s instead of up to 3.6 s
  ([ADR-005](docs/adr/ADR-005-scalability-strategy.md)).
- **New words: the Owner lends, the Renter takes.** Before, the app said Renter for the person who lends and Borrower for the
  person who takes. The app, admin panel, push, e-mail, PDFs and documents use the new words. Database names stay, so
  installed apps keep working; the contract explains the old ones (v2.12.1).
- **The plan follows the Phase 2 specification** (two marketplace modes, production readiness): requirements, seven decision
  records, a design for the database and API, and a new build order in the roadmap. Documents only; nothing in the product
  changed.
- **A release build without usable backend keys refuses to start** and shows a code, instead of running on in-memory data
  with a known admin login. The release and admin deploy workflows stop for the same reasons.
- New look for the app and the admin panel (Plus Jakarta Sans, navy headers, soft cards, floating bottom bar).
- The project is organised as one product. Folders, tests, SQL suites and documents are named after what they cover instead
  of the build or person that made them. Database migrations keep their names, because Supabase records them by name.
- One changelog replaces the build logs. One maintainer in `CODEOWNERS`.
- The in-app text about notifications now says that push and e-mail exist.

### Fixed
- **Push and e-mail that nobody sends are noticed.** On both test projects every message was refused since 5 December, and no check said
  so. The daily check and the admin panel now do, and a message older than a day is not sent any more (v2.16).
- **The database backup did not hold enough for a working app:** the trigger that gives new accounts a profile, the access rules of the
  photos, the scheduled jobs and the list of migrations were missing, and after the documented restore no payment could have been
  verified. All data was there.
- The ratings on a listing page read all bookings, which slowed the whole app down with about 1,000 people at once.
- A lost or refused live connection no longer replaces a loaded list by an error. The app reads again every 30 seconds until it is back.
- The demo scenario for a new demo project stopped halfway, because it had no delivery address.
- **Prohibited items in the admin panel** had no "Add group" button and an unreadable title, and the payout dialog had the same fault
  with its screenshot button: a button without a set width pushed everything else aside.
- After a failed read the admin panel showed a loading circle for up to 38 seconds, like the app before.
- With large text the ratings, the Requests inbox and the listing form were cut off at the edge.
- The delivery pin could only be set by tapping the map. A button for each area now does it too.
- **Nothing is hidden at the end of a list any more.** Admin lists stopped after 200 or 500 rows without a word, so the newest
  orders and payouts could be out of reach.
- An Owner with more than 100 newer requests no longer loses sight of a running rental in Handovers.
- An old booking opens from a notification even when it is not in the loaded part of "My bookings".
- **Notifications is never a dead end:** when it, a listing or a conversation is the first screen of the app, the arrow and the
  phone's back button lead to Explore instead of closing the app.
- After a failed read the app showed a loading circle for up to 38 seconds before the error, also when trying again could not
  help. Now only a lost connection is tried again, for less than a second.
- "Mark all read" was dark blue on dark blue in Notifications. It is now a visible icon.
- A message, booking change or notification that arrived while the live connection was starting stayed invisible until the next
  one. The app now reads again when the connection is ready.
- The admin panel never sent crash reports, because its deploy workflow did not pass the Sentry address.
- The weekly backup of the private photo buckets never ran, because its workflow file was not valid YAML.
- That backup no longer stops at demo records that have no picture. It skips them with a warning and still fails on any other
  download error.

- The database check in CI failed at random with "address already in use", because an outgoing connection could take a port
  of the local Supabase stack. The ports are now reserved.
- The live tests failed at random with `NOT_ADMIN`, because the two-step sign-in test changes a setting for all admins while
  other files ran beside it. The files now run one after the other.
- The debug APK check could fail after a good build, because a needless `hashFiles()` condition before the upload timed out.
- Dependabot stopped on one invalid workflow file. CI now checks that every workflow file is valid YAML.

### Security
- The weekly backup hides the database password in its public log before any tool runs, and stops with a clear message when the
  address is unusable.
- The admin panel's Content-Security-Policy is enforced instead of only reporting.
- The weekly database backup is now encrypted before it is stored on GitHub. It needs the secret `BACKUP_PASSPHRASE` and
  stops with an error without it. Earlier backups were unencrypted and have been deleted.

<details><summary>Renamed SQL test suites</summary>

| Before | Now |
| --- | --- |
| `phase0_regression` | `core_schema` |
| `corrections_regression` | `integrity_rules` |
| `legacy_after_corrections` | `legacy_upgrade` |
| `phase1_regression` | `catalogue_and_settings` |
| `phase2_regression` | `request_to_payment` |
| `phase3_regression` | `handover_to_settlement` |
| `phase4_regression` | `jobs_and_engagement` |
| `phase5_release` | `release_readiness` |
| `security_regression` | `security` |
| `build11_reliability` | `phone_and_retry_safety` |
| `build12_push_email` | `push_and_email` |
| `build13_esewa_gateway` | `esewa_gateway` |
| `build14_auto_accept_delivery` | `auto_accept_and_delivery` |
| `build15_trust_chat` | `trust_and_chat` |
| `build16_operations` | `operations` |
| `build17_rental_agreement` | `rental_agreement` |

</details>

## 1.0.0 (5 Dec 2026)

The first complete release: the Android app for both sides of a rental and the Rental Admin web panel.

### Added
- Accounts with ID upload, admin ID check and the ID gate; a required Nepali mobile number.
- Listings with photos, declared value and private address; Explore with search and filters.
- Requests, accept with recorded terms, payment by static QR with proof, admin verification.
- Six-digit handover code, photo evidence, returns, damage reports, disputes and settlement with the late fee.
- Payout ledger, scheduled jobs and reminders, notifications, ratings, reports, saved listings.
- Account deletion and automatic removal of handover ID photos after 30 days.
- Accepted terms as PDF, minimum app version, service notice.
- Admin overview, analytics, audit log and Release checks.
- Signed release pipeline, brand icons and animated splash.

### Security
- Row level security on every table, the handover secret in Supabase Vault, and a suite of 74 attacks run as real client
  roles.

## Before 1.0.0 (21 Nov to 4 Dec 2026)

Prototype work: the repository, the first database schema, the API contract, and the request, payment, handover and
settlement flows. The details are in the Git history (`docs/BUILD_LOG.md` and `docs/team/` before this restructure).
