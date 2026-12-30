# What works, what a person does, what is missing

Every feature is in exactly one group: the system does it, a person does it, or it is not built. The wording follows
`docs/honesty-rules.md`.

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
| Quality | 1,466 SQL assertions (74 of them attacks run as real client roles), Dart unit, widget and integration tests, CI on every change, signed release builds |

## Built, but a person does it (manual for now)

| Area | Manual part | Why |
| --- | --- | --- |
| Payments | With the QR, the Renter pays outside the app and an admin compares the amount and verifies. eSewa online is verified by the server, in test mode | No merchant account yet |
| Payouts and refunds | An admin pays outside the app and records the reference and a screenshot | Same |
| Identity | An admin compares the ID photo and the face photo; "verified" means checked by an admin. At handover the Owner compares the original ID | No automated KYC or face matching is claimed |
| Prohibited items | The system checks the title of a listing; a person decides the list and handles an item hidden under another name (reports) | Photos and descriptions need judgement |
| Complaints | The system gives the number and the deadline and warns when one is late; a person reads and answers | Each needs a judgement |
| Disputes and legal action | An admin decides deductions; escalation to legal action and recovery above the deposit happen offline | The app records evidence and deadlines only |
| Terms | Templates marked "prototype, not legal advice"; Sapati's legal team reviews them (recorded in Release checks) | Legal wording needs a lawyer |
| Releases | APK installed from the GitHub release page ("unknown sources"), not from Google Play | No Play developer account yet |

## Known limitations

| Limitation | Effect | Mitigation now |
| --- | --- | --- |
| Free Supabase tier | Project pauses after about a week idle; 500 MB database, 1 GB storage (check current limits); no automatic backups | Keep-alive workflow; image compression; weekly encrypted backup with a weekly restore test |
| QR images are placeholders | The three files in `apps/mobile/assets/payment_qr/` are the same sample image, not Sapati's accounts | Must be replaced before anyone pays |
| Password reset for admins | The admin panel has no "forgot password" | Another project owner resets it in the Supabase dashboard |
| Supabase's free plan accepts 200 open apps at once | The 201st gets no live updates | The app reads again every 30 seconds until there is room; Pro includes 500 |
| No cancellation after payment | Both sides must contact Sapati | Handled by hand |
| Backups exclude the Vault secret and public photos | Item photos and avatars would be lost in a full project loss | Private buckets are backed up weekly (encrypted); item photos can be re-uploaded; a restore gives open bookings a new code |
| E-mail sender | A Gmail account (custom SMTP for Auth, port 465 for booking e-mails): about 500 a day, may land in spam | A sapati.com domain with a provider such as Resend is on the roadmap |
| eSewa runs in test mode only | No real money moves online; a real merchant account is needed for live use | QR with an admin check stays for real payments |
| Agreement signatures are on paper | The PDF has signature lines; nothing is signed inside the app | Fingerprint check of a printed copy; the accepted terms apply either way |
| Peer-to-Peer waits for its terms and for phones with 1.1.0 | Older apps have no screens for it, and no lawyer has approved the terms ([draft](legal/peer-to-peer-terms-draft.md)) | Managed Rental stays active until both are there ([admin-guide.md](admin-guide.md)) |
| A conversation shows its newest 200 messages | Older ones are kept but not shown | Enough for one rental |
| An Owner sees at most 1,000 own listings | Older ones are not shown | Far more than anyone has today |
| "My bookings" follows at most 1,000 bookings | "Show more" ends there | A booking still opens from its notification |
| Admin analytics take up to a second at 100,000 accounts | The page opens a little later | Seldom used |
| The Messages list is live only for the first unread message of a conversation | A second message shows after opening or pulling down; an open conversation is fully live | Pull to refresh |
| Chat masking is pattern based | Numbers written in words or images slip through | Reports, admin hiding, terms forbid off-platform deals |
| Lost admin phone | The panel cannot reset the second step | The project owner does it in the SQL editor (`docs/security.md`) |
| Accessibility was checked by tests, not by people | A screen reader user may meet something the tests cannot see | TalkBack pass before each release ([review](design/accessibility-review.md)) |
| English only, Android only | Nepali speakers and iPhone users not served | Plain-language texts |
| Release check warnings are expected | Terms not yet reviewed by Sapati legal; pg_cron and Vault warnings on a local machine | Shown honestly on the Release checks screen |

## Not built
See [roadmap.md](roadmap.md). It is the only list of planned work.
