# Demo script (about 15 minutes)

**Owner: all three** (rehearse together, `rehearsal-and-recording.md`). Runs on the **rental-demo** project prepared
with `seed.sql`, `demo_seed.sql` and `demo_scenario.sql` (release runbook part 1). Everything shown is fake data.

## Setup

| Device | Who drives | Signed in as | Role in the story |
| --- | --- | --- | --- |
| Phone A (Android, release APK) | Smaran | `borrower@sapati.test` (Bikash Thapa) | Borrower |
| Phone B (Android, release APK) | Srijan | `renter1@sapati.test` (Prasanta Shrestha) | Renter of the Sony camera, projector, drill and drone |
| Laptop, Chrome, projector screen | Mohan | `admin@sapati.test` (Sapati Admin) on the deployed admin panel | Sapati admin |

One password for the five demo accounts (in the team chat, not here). Before starting: both phones online, admin panel
on **Overview**, Phone A on Explore, Phone B on Listings, a sample payment screenshot and a photo of any object in
both phones' galleries (the "camera" for the demo can be any prop).

Already prepared by `demo_scenario.sql` (Bikash is the Borrower of each):

| Booking | Stage | Used in step |
| --- | --- | --- |
| PlayStation 5 (Aayush) | awaiting payment | fallback for step 3 |
| Canon EOS 90D (Aayush) | payment submitted | fallback for step 3 (verify) |
| Epson projector (Prasanta) | payment verified, code ready | fallback for step 4 |
| Bosch drill set (Prasanta) | returned, no issues | fallback for step 5 |
| Yamaha guitar (Aayush) | returned with a damage report | step 6 |
| 4-person tent (Aayush) | completed, rated by both | step 7 |

## Steps

| # | Time | Who | Do | Say (one line) | If it fails |
| --- | --- | --- | --- | --- | --- |
| 0 | 1:00 | Mohan | Title slide, then the admin Overview | "Rental lets people in the Kathmandu valley rent things from each other. Sapati runs it: it holds the deposit and checks every payment by hand." Point at "Manual payment (prototype)". | none |
| 1 | 1:00 | Smaran | Phone A: Explore, category chip "Cameras", open **Sony Alpha A7 III** | "Deposit and fee are shown separately; the deposit is 20% of the declared value." Show the greyed dates in the picker (another booking). | Fakes: run the debug APK without keys |
| 2 | 2:30 | Smaran, Srijan, Mohan | Phone A: pick 3 days, cost breakdown, **Send request**. Phone B: bell shows 1, Requests inbox, **Accept**: the renter terms sheet, tick "I have read and accept the renter terms", **Accept request**. Chrome: Orders, **Approve order** (or note that auto-approval moved it on) | "The rates and the three terms versions are copied into the booking now; changing them later never changes this booking." | Skip to the prepared PS5 booking |
| 3 | 2:30 | Smaran, Mohan | Phone A: My bookings, **Pay now**: QR, read and tick the borrower terms, eSewa, reference, upload the screenshot. Chrome: Payment verification: type the amount received, it matches, approve | "No gateway: the admin compares the amount with the snapshot. Only now do phone numbers and the exact address unlock." Phone A shows the six-digit code and the Renter's phone. | Use the prepared Canon payment |
| 4 | 2:00 | Srijan, Smaran | Phone B: the booking, **Hand over the item**: compare the ID name, photo of the item, Borrower face photo, ID photo, checklist; type the code Smaran reads out (**Show handover code** on Phone A), **Record handover** | "Delivery cannot be recorded without the code, and five wrong codes lock it until an admin resets it." Optional: type one wrong code first to show the counter. | Use the prepared projector booking |
| 5 | 2:00 | Smaran, Srijan, Mohan | Phone A: **Confirm receipt** (OK). Phone B: **Record the return**, photo, "No issues", **Record return**. Chrome: Settlement, **Settle (no issues)**, then **Record payout** on the deposit refund with a reference | "Two ledger lines: the Renter's earning (fee minus 10% commission) and the deposit refund. Sapati pays outside the app and records the reference." | Use the prepared drill booking |
| 6 | 1:30 | Mohan | Chrome: Disputes, the guitar case: pickup and return photos side by side, damage claim; **Close: deduct from deposit** NPR 1,000 with a note | "The deduction comes only from the deposit; anything above it is recorded as a claim to recover offline. Legal action happens outside the app." | Show the case without deciding |
| 7 | 1:30 | Smaran, Mohan | Phone A: the tent booking: both ratings, **Terms you accepted**, **Share as PDF**. Chrome: **Release checks** | "Every terms tick is stored with the exact text and the app version; the user can keep a PDF. The release checklist runs live security checks against the database." | Screenshots in the slides |
| 8 | 1:00 | Mohan | Slide: tests and limitations | "725 SQL assertions including 74 attack attempts run on every change, plus Dart unit, widget and integration tests. What is manual and what is future work is in our Limitations section." | none |

Total about 15 minutes; steps 4 and 6 can be shortened if the examiners want questions earlier.

## Questions to be ready for

- *Why Supabase and not your own server?* Free tier, Postgres with row level security, so the rules live next to the
  data; one SQL function per status change; no server code to host.
- *What stops a Borrower from marking a booking paid?* The app cannot write status at all (no update grant); only
  `admin_verify_payment` can, and it checks the admin role and the exact amount. Shown by the security suite.
- *What if the Renter guesses the code?* Six digits, five attempts, then locked; the hash is stored, never the code;
  the secret is in Vault; not even an admin can read the code.
- *What happens to ID photos?* Private buckets; admins only; handover ID photos deleted 30 days after an undisputed
  completion (approved by the supervisor); account deletion removes ID files and personal details.
- *What is not real?* Payments, payouts, identity checks and legal action are manual; terms are templates; push
  notifications, gateway, escrow and insurance are future work (`limitations-and-future-work.md`).
