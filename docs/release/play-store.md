# Google Play: App Bundle and data safety (Build 1.6)

Not published yet (no Play developer account). This is ready for when there is one. Owner: Mohan.

## The bundle
`release.yml` builds `rental-<version>.aab` with the upload key (`ANDROID_KEYSTORE_BASE64`). Use **Play App
Signing**: Google keeps the app signing key, the upload key stays Sapati's. Upload the `.aab` to the Internal testing
track first. Keep `rental-<version>-symbols.tar.gz` to read obfuscated crash traces.

## Data safety form (answers for this prototype)

| Question | Answer | Why |
| --- | --- | --- |
| Data collected | Yes | |
| Personal info: name, e-mail, phone number, address | Collected, required, not shared with third parties except the other party of a booking after payment | account, contact gate, delivery |
| Photos (ID document, face, item, handover, payment proof, profile photo) | Collected, required for ID check and bookings; ID and face photos are deleted 30 days after an undisputed booking | `docs/security.md` |
| Approximate or precise location | Precise location: **not** collected from the device. The Borrower places a pin by hand | map pin picker |
| Messages (in-app chat) | Collected, between the two parties; readable by Sapati admins only when a message is reported | Build 1.5 |
| Financial info | Payment references and amounts only; card or wallet details are never collected (eSewa test mode handles payment on eSewa's page) | Build 1.3 |
| App activity, device IDs | Push token (Firebase) for notifications | Build 1.2 |
| Crash logs | Collected when Sentry is configured; no user identifiers | Build 1.6 |
| Data encrypted in transit | Yes (HTTPS only) | |
| Users can request deletion | Yes, in the app (Profile > Delete account) | `delete-user` |

Third-party services: Supabase (database, storage), Firebase Cloud Messaging (push), Gmail SMTP (e-mail), eSewa (test
mode), OpenStreetMap tiles, Sentry (optional). Privacy policy URL: to be published on sapati.com with Sapati legal.
