

### Late-return rule (approved by the supervisor on 3 December 2026)

| Part | Rule |
| --- | --- |
| Deadline | End of the end date in Kathmandu + `return_grace_hours` (24). Back at or before it: not late, no fee. |
| Late days | Every started 24 hours after the deadline counts as one day (10 hours late = 1 day; 24 h 1 min = 2 days). |
| Fee | late days x agreed daily price x `late_fee_multiplier` (1.5), rounded half up to whole NPR. |
| Cap | Never more than the deposit. What the uncapped fee is above the deposit is recorded as `recoverable_amount` for an offline process, never charged. |
| Where it goes | Taken from the deposit refund, added to the Renter earning. Sapati's commission does not change. |
| Snapshot | `late_fee_multiplier` and `return_grace_hours` are copied into each new booking; later changes apply to new requests only. Older bookings use the current setting. |
| Who | `settle_booking` (admin clicks **Settle**); recorded as a `deduct` decision with a note, so both parties see the amount. A late return with damage or a concern still goes to Disputes. |

Same numbers in Dart (`Money.lateDays`, `Money.lateFee`), SQL (`rental_private.late_fee`) and the shared fixtures.

### Also confirmed on 3 December 2026
Reminder timing (pay within 12 hours of approval, request warning 6 hours before expiry), the 30-day retention period for
handover ID photos, and the account deletion refusal rules (booking in progress, open case, payout or refund still due).

## Release rules (Build 0.8, team decisions)

| Rule | Decision |
| --- | --- |
| Minimum app version | Setting `min_app_version` (`1.2.3`). Apps older than it show a red "please update" bar on every tab; they keep working (the database rules protect the data either way). Raised by an admin right after publishing an APK that the database needs. Seeded `1.0.0`. |
| Service notice | Setting `service_notice` (at most 280 characters, empty = none), shown to every user as a blue bar, also before sign-in in About. For pauses in payment checks or maintenance. |
| Legal review of terms | Sapati's legal team approves each published version; an admin records it with a note (Release checks). Until then the release check shows a warning, accepted for the prototype. Users still see "Prototype terms, not legal advice". |
| Accepted terms | Each user can re-read, share as PDF and print the exact versions they accepted, also after a newer version replaced them. |
| Release channel | Signed APKs on the GitHub release page; the admin panel on Cloudflare Pages. Google Play is future work. |
