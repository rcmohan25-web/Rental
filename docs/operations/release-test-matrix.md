# Release test matrix

The manual pass before a release. Copy this file's table into the release issue and fill in every row there; this file stays
empty. The automated tests are in `docs/development/testing.md`.

## Manual matrix (two Android phones and Chrome)

Result: **P** pass, **F** fail (open an issue and write its number), **-** not applicable. Device: A, B (phones),
C (Chrome). Use the demo project and the demo accounts.

| # | Case | Expected | Device | Result | Date | Tester | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Sign up without ID, try to request | Request blocked with "Upload ID"; ID screen opens | A | | | | |
| 2 | Sign up with ID; admin verifies | Status banner turns verified; ID queue empty | A, C | | | | |
| 3 | ID rejected with a reason, resubmit | Reason shown; resubmission back in the queue | A, C | | | | |
| 4 | Owner lists an item (5 photos, large images) | Photos compressed under 300 KB; listing in Explore | B | | | | |
| 5 | Request, accept with the owner terms tick | Accept disabled until ticked; booking accepted | A, B | | | | |
| 6 | Admin approval (auto-approve off) | Order in the queue; approve moves it to "Pay now" | C, A | | | | |
| 7 | Pay with the renter terms tick and proof | Upload disabled until ticked; "Manual payment (prototype)" visible | A | | | | |
| 8 | Rejected payment, then resubmit | Reason shown; resubmit works | C, A | | | | |
| 9 | Wrong amount at verification | Refused ("amount does not match") | C | | | | |
| 10 | Contact before and after verification | Phone and delivery address hidden, then shown to the two parties only | A, B | | | | |
| 11 | Handover with a wrong code, then the right one | Counter goes down; right code completes | B, A | | | | |
| 12 | Five wrong codes, admin reset | Locked; admin reset; new code works | B, C, A | | | | |
| 13 | Handover without the ID photo | Refused | B | | | | |
| 14 | Receipt with a problem note | Admin sees the concern on the case | A, C | | | | |
| 15 | Return, no issues, settle, record payouts | Two ledger lines; refund shown as paid with the reference | B, C, A | | | | |
| 16 | Return with damage; admin deducts | Deduction capped at the deposit; refund reduced; Owner earning raised | B, C | | | | |
| 17 | Late return | Late fee taken from the deposit at settlement | B, C | | | | |
| 18 | Overdue (not returned after the grace) | Job marks it overdue and disputed; admins notified; item blocked | C | | | | |
| 19 | Rate change after a request | Existing booking keeps its amounts; new requests use the new rate | C, A | | | | |
| 20 | Suspended user | Cannot request, list or accept; reactivation restores | C, A | | | | |
| 21 | Deleted item with an open request | Request declined; accepted bookings block deletion | B | | | | |
| 22 | Double tap on Send request and Pay | One booking, one payment (retry keys) | A | | | | |
| 23 | Offline, then back online | Orange offline bar; nothing saved while offline; works after | A | | | | |
| 24 | Slow network (Android developer options or a weak hotspot) | Loading states, no duplicate actions | A | | | | |
| 25 | Notifications | Bell count live; tapping opens the right screen | A, B | | | | |
| 26 | Both ratings after completion | One each, final | A, B | | | | |
| 27 | Report a listing; admin pauses it | Listing leaves Explore | A, C | | | | |
| 28 | Delete account with an active booking, then without | Refused with the reason, then signed out and anonymised | A, C | | | | |
| 29 | Terms you accepted, Share as PDF | PDF opens in another app with the accepted text | A | | | | |
| 30 | Minimum app version above the installed one | Red "please update" bar on every tab; About says update required | C, A | | | | |
| 31 | Service notice | Blue notice bar; cleared again | C, A | | | | |
| 32 | Release checks | No red line on the demo project | C | | | | |
| 33 | Accessibility: large font (Android font size largest) | Screens scroll, nothing cut off on the main flow | A | | | | |
| 34 | Accessibility: TalkBack on sign-up, Explore, item, payment, a new listing and the delivery address | Buttons, fields, errors and status chips are read with their text; each step of the form is announced; the pin can be set without the map | A | | | | |
| 35 | Admin on a narrow window | Side navigation becomes a drawer; tables scroll | C | | | | |
| 36 | eSewa test payment | Booking verified without an admin; a double tap makes one attempt | A, C | | | | |
| 37 | Cancel on the eSewa page | Booking stays "awaiting payment"; "Check payment status" says cancelled | A | | | | |
| 38 | Auto-accept, then do not pay | Straight to "Pay now"; cancelled after 30 minutes | A, B | | | | |
| 39 | Delivery address and pin | Owner sees them only after payment, with "See on Google Maps" | A, B | | | | |
| 40 | Chat with a phone number | Hidden before payment, shown after; a stranger's `/chat/<id>` shows an error | A, B | | | | |
| 41 | Report a message; admin hides it | Both phones show "Removed by Sapati" | A, B, C | | | | |
| 42 | Push with the phone locked | Arrives within about a minute; tapping opens the booking | A | | | | |
| 43 | Rental agreement | Prints from the phone and the admin panel; the fingerprint check matches | A, C | | | | |
| 44 | Both backups | Workflows are green; the files decrypt with the passphrase | C | | | | |
| 45 | Forgot password with a real e-mail address | Code arrives; new password works; the other phone is signed out | A, B | | | | |
| 46 | Change password and change e-mail | Wrong current password refused; both addresses get a code; log in works with the new address only | A | | | | |
| 47 | Admin sets up two-step sign-in, signs out and in again | QR code scans; the panel opens only after the code; a wrong code is refused | C | | | | |
| 48 | Admin panel with the browser console open: sign in, open an ID photo, print an agreement | No Content-Security-Policy message | C | | | | |
| 49 | Marketplace Settings on the demo project: switch to Peer-to-Peer and back, with a second admin window open | Both entries in the history; the second window is refused and loads again | C | | | | |
| 50 | Peer-to-Peer on the demo project: Contact Owner, accept the terms, answer from the other phone | Notice on the listing and in the conversation; both messages arrive live; the push opens the conversation | A, B | | | | |
| 51 | Block from one phone, write from the other; then unblock | Refused with a message on both phones; works again after unblocking | A, B | | | | |
| 52 | Listing open on the phone while an admin switches the mode, then send | "Nothing was sent", and the page shows what the new mode offers | A, C | | | | |
| 53 | Close the app fully, tap a push, then the phone's back button | The app shows Explore and does not close | A | | | | |
