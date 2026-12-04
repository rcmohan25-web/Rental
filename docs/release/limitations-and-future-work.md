# Limitations and future work

**For the report** (plan section 15). Every feature of Rental 1.0.0 is in exactly one of three groups: built and
automated, built but done by a person, or planned. This follows `docs/honesty-rules.md`; use the same words in the
report and in the demo.

## Built and automated (the system enforces it)

| Area | What the system does |
| --- | --- |
| Accounts | E-mail sign-up and sign-in; profile; ID upload with consent and misuse warning; the ID gate (no request or listing without an ID) |
| Listings | 1 to 5 photos (compressed, location data removed), declared value, rules, pause, soft delete, public cards without the exact address |
| Booking rules | Inclusive days, fee, deposit (20% of declared value with a minimum), commission, earning: one formula in Dart and SQL tested on shared fixtures; snapshot of rates and terms at request time; double booking impossible (database constraint plus open-ended block for overdue or disputed items) |
| Lifecycle | 12 statuses, every change a database function checking the caller and the state; request expiry, overdue flag, reminders and escalation notices on a schedule (pg_cron) |
| Terms | Three audiences, versioned and immutable; two ticks recorded with the exact version and app version; re-readable with a PDF |
| Privacy | Phone and exact address hidden until payment is verified; private buckets; ID and handover photos admin-only; handover ID photos deleted 30 days after an undisputed completion; account deletion anonymises |
| Handover code | Derived six-digit code, hash stored, secret in Vault, five attempts then locked, single use |
| Money records | Two ledger lines per completed booking; late fee and damage deduction move money only within the deposit |
| Admin | ID queue, orders, payments, settlement and ledger, disputes, users (suspend, reactivate), terms manager, settings, reports, analytics, audit log of every admin change, release checks |
| Quality | 725 SQL assertions (74 of them attacks run as real client roles), Dart unit, widget and integration tests, CI on every change, signed release builds |

## Built, but a person does it (manual by design in the prototype)

| Area | Manual part | Why |
| --- | --- | --- |
| Payments | The Borrower pays Sapati by eSewa, Khalti or bank QR outside the app; an admin compares the amount and verifies | No payment gateway contract for a student prototype |
| Payouts and refunds | An admin pays outside the app and records the reference and a screenshot | Same |
| Identity | An admin compares the ID photo and the face photo; "verified" means checked by an admin. At handover the Renter compares the original ID | No automated KYC or face matching is claimed |
| Disputes and legal action | An admin decides deductions; escalation to legal action and recovery above the deposit happen offline | The app records evidence and deadlines only |
| Terms | Templates marked "prototype, not legal advice"; Sapati's legal team reviews them (recorded in Release checks) | Legal wording needs a lawyer |
| Releases | APK installed from the GitHub release page ("unknown sources"), not from Google Play | Play developer account not needed for the assignment |

## Known limitations of 1.0.0

| Limitation | Effect | Mitigation now |
| --- | --- | --- |
| Free Supabase tier | Project pauses after about a week idle; 500 MB database, 1 GB storage (check current limits); no automatic backups | Keep-alive workflow; image compression; weekly backup workflow with a tested restore |
| Backups exclude Storage files and the Vault secret | Photos would be lost in a full project loss | Item photos can be re-uploaded; private photos are short-lived evidence; open codes can be reset |
| Built-in Supabase e-mail | Heavily rate-limited | E-mail confirmation off for the demo; custom SMTP on sapati.com is future work |
| Notifications are in-app only | Users see updates when they open the app (bell, realtime) | Reminders cover the important moments |
| No content security policy on the admin web | Defence in depth missing against injected scripts | Other security headers set; no user HTML is ever rendered; CSP needs testing with Flutter web |
| English only, Android only | Nepali speakers and iPhone users not served | Plain-language texts |
| Release check warnings expected in the prototype | Terms not yet reviewed by Sapati legal; pg_cron and Vault warnings on a local machine | Shown honestly on the Release checks screen |

## Future work (planned, not built)

Real payment gateway (eSewa or Khalti merchant API) with automatic payouts and refunds; escrow and insurance;
automated KYC with face matching and liveness checks; push notifications (Firebase Cloud Messaging); Nepali language
toggle; iOS release and Google Play listing; in-app chat; map of pickup areas (OpenStreetMap); Supabase Pro for daily
backups and point-in-time recovery; custom SMTP sender on sapati.com; crash reporting (Sentry free tier); a content
security policy for the admin panel; disputes with partial refunds paid through the gateway; a retry key for the payment
proof, a separate general-terms acceptance record, profile photos and review moderation (API contract section 13).

## Roadmap (priority order)

| Priority | Item | Notes |
| --- | --- | --- |
| 1 | Payment gateway (eSewa or Khalti merchant API) | replaces QR + proof; automatic verification, payouts and refunds; the ledger stays the record |
| 1 | Push notifications (Firebase Cloud Messaging) | notification table and events exist; add device tokens and an Edge Function sender |
| 1 | Custom SMTP on sapati.com | turn e-mail confirmation back on |
| 2 | Retry key for the payment proof; general-terms acceptance row | API contract section 13 |
| 2 | Profile photos and a separate verified legal name | API contract section 13 |
| 2 | Review moderation; crash reporting (Sentry); admin content security policy | |
| 2 | Supabase Pro: daily backups, point-in-time recovery, no pausing | |
| 3 | Automated KYC with face matching and liveness | today "verified" means checked by an admin |
| 3 | Escrow, insurance, partial refunds through the gateway | |
| 3 | Nepali language, iOS build, Google Play listing, in-app chat, pickup map | |
