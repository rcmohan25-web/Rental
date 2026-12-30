# Google Play

Not published yet: there is no Play developer account. What Google asks for first is in `docs/roadmap.md` (milestone 2.3).
Check the answers below again when a feature changes.

## The bundle
`release.yml` builds `rental-<version>.aab` with the upload key (`ANDROID_KEYSTORE_BASE64`). Use **Play App
Signing**: Google keeps the app signing key, the upload key stays Sapati's. Upload the `.aab` to the Internal testing
track first. Keep `rental-<version>-symbols.tar.gz` to read obfuscated crash traces.

## Data safety form (answers today)

| Question | Answer | Why |
| --- | --- | --- |
| Data collected | Yes | |
| Personal info: name, e-mail, phone number, address | Collected, required, not shared with third parties except the other party of a booking after payment. In Peer-to-Peer people share what they write themselves | account, contact gate, delivery |
| Photos (ID document, face, item, handover, payment proof, profile photo) | Collected, required for ID check and bookings; ID and face photos are deleted 30 days after an undisputed booking | `docs/security.md` |
| Approximate or precise location | Precise location: **not** collected from the device. The Renter places a pin by hand | map pin picker |
| Messages (in-app chat) | Collected, between the two parties; readable by Sapati admins, for reports and disputes | booking chat, Peer-to-Peer conversations |
| Financial info | Payment references and amounts only; card or wallet details are never collected (eSewa test mode handles payment on eSewa's page) | payments |
| App activity, device IDs | Push token (Firebase) for notifications | push |
| Crash logs | Collected when Sentry is configured; no user identifiers | crash reports |
| Data encrypted in transit | Yes (HTTPS only) | |
| Users can request deletion | Yes, in the app (Profile > Delete account) | `delete-user` |

Third-party services: Supabase (database, storage), Firebase Cloud Messaging (push), Gmail SMTP (e-mail), eSewa (test
mode), OpenStreetMap tiles, Sentry (optional). Privacy policy: in the app
(sign-up, Profile). Google also needs a public web address for it, on sapati.com (roadmap 2.3).
