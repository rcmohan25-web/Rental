# Release test list

The manual pass before a release, for both marketplace modes. Copy the tables into the release issue and fill them in there; this
file stays empty. The automated tests are in [testing.md](../development/testing.md).

**You need** two Android phones (A and B), Chrome (C), the demo project with its demo accounts, and the test build
([runbook, part 5](release-runbook.md#5-test-build-on-the-phones)). About half a day for two people.
**Result:** P pass, F fail (open an issue and write its number), - not applicable. A release needs no F in parts 1 to 5.
**Before you start:** publish the [draft Peer-to-Peer terms](../legal/peer-to-peer-terms-draft.md) on the demo project, and write down which
app version each phone has now.

## 1. The new version on a phone

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 1 | Install over the version that is on the phone | No uninstall needed; still signed in; Profile > About shows the new version | A | | |
| 2 | Install on a phone that never had Rental | Splash, sign-up and Explore open | B | | |
| 3 | Admin panel | The new version stands at the bottom of the side navigation | C | | |
| 4 | Minimum app version above the installed one, then back | Red "please update" bar on every tab; gone again | C, A | | |
| 5 | Service notice | Blue bar; cleared again | C, A | | |
| 6 | Release checks | No red line | C | | |

## 2. Accounts, listings and notifications (the same in both modes)

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 7 | Sign up without ID, try to request | "Upload ID"; the ID screen opens | A | | |
| 8 | Sign up with ID; admin verifies | Banner turns verified; ID queue empty | A, C | | |
| 9 | ID rejected with a reason, then sent again | Reason shown; back in the queue | A, C | | |
| 10 | New listing with 5 large photos | Three steps; photos upload; the listing is in Explore | B | | |
| 11 | Listing title with a prohibited word | Cannot be published | B | | |
| 12 | Search, filter, clear | Matching listings; the clear button empties the field | A | | |
| 13 | Report a listing; admin pauses it | The listing leaves Explore | A, C | | |
| 14 | Complaint, and its answer | Number and date shown; the answer arrives | A, C | | |
| 15 | Suspended user | Cannot request, list or write; works after reactivation | C, A | | |
| 16 | Push with the phone locked | Arrives within about a minute; a tap opens the right screen | A | | |
| 17 | Close the app fully, tap a push, press the phone's back button | Explore opens; the app does not close | A | | |
| 18 | Bell and "Mark all read" | Count is live and goes to zero | A, B | | |
| 19 | Offline, then online | Orange bar; nothing saved while offline; works after | A | | |
| 20 | Slow network (developer options or a weak hotspot) | Loading states, no double actions | A | | |
| 21 | Delete account with an active booking, then without | Refused with the reason; then signed out | A, C | | |

## 3. Managed Rental

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 22 | Request, accept with the Owner terms | Accept is off until ticked | A, B | | |
| 23 | Admin approval (auto-approval off) | The order waits in the queue; then "Pay now" | C, A | | |
| 24 | Auto-accept, then do not pay | Straight to "Pay now"; cancelled after 30 minutes | A, B | | |
| 25 | Pay by QR with the Renter terms and proof | Upload is off until ticked; "Manual payment (prototype)" is visible | A | | |
| 26 | Payment rejected, then sent again | Reason shown; works | C, A | | |
| 27 | Wrong amount at verification | Refused ("amount does not match") | C | | |
| 28 | eSewa test payment, with a double tap | Verified without an admin; one attempt | A, C | | |
| 29 | Cancel on the eSewa page | "Awaiting payment"; the check says cancelled | A | | |
| 30 | Double tap on Send request and Pay | One booking, one payment | A | | |
| 31 | Contact, address and chat before and after payment | Hidden, then shown to the two people only | A, B | | |
| 32 | Report a chat message; admin hides it | Both see "Removed by Sapati" | A, B, C | | |
| 33 | Handover without the ID photo | Refused | B | | |
| 34 | Wrong code, then five wrong codes, admin reset, right code | Counter goes down; locked; the new code works | B, C, A | | |
| 35 | Receipt with a problem | The admin sees it on the case | A, C | | |
| 36 | Return without issues, settle, record payouts | Two ledger lines; the refund shows as paid | B, C, A | | |
| 37 | Return with damage; admin deducts | At most the deposit; refund smaller; Owner earns more | B, C | | |
| 38 | Late return | Late fee taken from the deposit | B, C | | |
| 39 | Overdue | Marked overdue; admins notified; item blocked | C | | |
| 40 | Rate change after a request | The old booking keeps its amounts | C, A | | |
| 41 | Delete an item with an open request, and with an accepted booking | Request declined; deletion refused | B | | |
| 42 | Both ratings after completion | One each, final | A, B | | |
| 43 | Rental agreement; accepted terms as PDF | Print from phone and panel; the fingerprint matches | A, C | | |

## 4. Peer-to-Peer, and the switch

Leave one booking from part 3 running before the switch. When you are done, the demo project is back in Managed Rental.

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 44 | Listing open on the phone while an admin switches to Peer-to-Peer, then send the request | "Nothing was sent"; the page shows Contact Owner | A, C | | |
| 45 | A second admin window tries to switch as well | Refused, loads again; one entry in the history | C | | |
| 46 | Go on with the running booking: pay, hand over, return | Works as Managed Rental to the end | A, B, C | | |
| 47 | Contact Owner without an ID or phone number | Asked for them first | A | | |
| 48 | Contact Owner, accept the terms, answer from the other phone | Notice on the listing and in the conversation; messages arrive live; the push opens the conversation | A, B | | |
| 49 | Write a phone number | Shown as written | A, B | | |
| 50 | Block, write from the other phone, unblock | Refused on both phones; works again | A, B | | |
| 51 | Report a message, the person and the listing | The admin sees all three | A, C | | |
| 52 | New listing, Listings tab, Bookings tab | Asking price instead of fee and deposit; the way to Messages | B | | |
| 53 | Switch back to Managed Rental | Send rental request is back; the open conversation still works | A, B, C | | |

## 5. Accessibility and the panel

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 54 | Largest font of the phone, main flow of both modes | Screens scroll; nothing is cut off | A | | |
| 55 | TalkBack: sign-up, Explore, listing, first message, conversation, payment, new listing, address | Buttons, fields, errors, status and form steps are read; the pin can be set without the map | A | | |
| 56 | Panel in a narrow window | The side navigation becomes a drawer; tables scroll | C | | |
| 57 | Admin signs out and in again | Opens only after the six-digit code; a wrong one is refused | C | | |
| 58 | Panel with the browser console open: ID photo, agreement | No Content-Security-Policy message | C | | |

## 6. After publishing

| # | Case | Expected | Device | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| 59 | Install from the public release page, signed out of GitHub | The file is there; its SHA-256 matches | B | | |
| 60 | After `setup_auth.mjs demo --apply`: sign up and forgot password with a real address | The code arrives; the other phone is signed out | A, B | | |
| 61 | Change password and e-mail | Wrong password refused; both addresses get a code | A | | |
| 62 | Phone B back to the version before, then forward again ([how](release-runbook.md#9-roll-back)) | Signs in and shows its bookings | B | | |
| 63 | Both backups and the restore test | Green | C | | |
