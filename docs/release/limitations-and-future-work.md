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
| Backups exclude the Vault secret and public photos | Item photos and avatars would be lost in a full project loss | Build 1.6: private buckets are backed up weekly (encrypted); item photos can be re-uploaded; open codes can be reset |
| E-mail sender | From Build 1.2 a Gmail account (custom SMTP for Auth, port 465 for booking e-mails): about 500 a day, may land in spam | A sapati.com domain with a provider such as Resend is future work |
| eSewa runs in test mode only | No real money moves online; a real merchant account is needed for live use | QR with an admin check stays for real payments |
| Agreement signatures are on paper | The PDF has signature lines; nothing is signed inside the app | Fingerprint check of a printed copy; the accepted terms apply either way |
| Chat masking is pattern based | Numbers written in words or images slip through | Reports, admin hiding, terms forbid off-platform deals |
| CSP is report-only | Not yet enforced on the admin web | Switch after a week without reports (`docs/security.md` section 9) |
| English only, Android only | Nepali speakers and iPhone users not served | Plain-language texts |
| Release check warnings expected in the prototype | Terms not yet reviewed by Sapati legal; pg_cron and Vault warnings on a local machine | Shown honestly on the Release checks screen |

## Future work (planned, not built)

Live eSewa (merchant account) and Khalti with automatic payouts and refunds; escrow and insurance; automated KYC with
face matching and liveness checks; Nepali language toggle; iOS release and a published Google Play listing; Supabase Pro
for daily backups and point-in-time recovery; disputes with partial refunds paid through the gateway; digital (in-app)
signatures of the agreement. Built in Builds 1.1 to 1.7: retry keys, general-terms record, push and
e-mail, eSewa test mode, delivery with maps, auto-accept, chat, profile photos, review moderation, Sentry, CSP, App Bundle, the rental agreement PDF with signature lines and the UI refresh.

## Roadmap (priority order)

| Priority | Item | Notes |
| --- | --- | --- |
| 1 | Live eSewa merchant account (test mode built in 1.3), Khalti | automatic payouts and refunds; the ledger stays the record |
| 2 | E-mail from a sapati.com domain | Build 1.2 sends from Gmail; a verified domain improves delivery |
| 2 | Supabase Pro: daily backups, point-in-time recovery, no pausing | |
| 3 | Automated KYC with face matching and liveness | today "verified" means checked by an admin |
| 3 | Escrow, insurance, partial refunds through the gateway | |
| 3 | Nepali language, iOS build, Google Play listing (bundle ready, `play-store.md`) | |
