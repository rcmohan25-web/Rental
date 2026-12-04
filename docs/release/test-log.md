# Test log (release 1.0.0)

**Owner: Smaran** (QA), every member fills in the rows they test. The plan (section 14) defines the levels; the full
inventory of automated tests is `docs/test-plan.md`.

## Automated results

| Level | Command | Result in the build environment (Build 0.8) | Result on the team machine / CI |
| --- | --- | --- | --- |
| SQL, all suites (incl. 74 security attacks) | `python3 -B tools/sql_standalone/run_standalone.py --seed` | 33 migrations; 101 + 85 + 40 + 74 + 129 + 153 + 69 + 74 = **725 assertions, 0 failures**; seed applied | |
| SQL on the Supabase stack (real pgTAP) | `python -B supabase/tests/run_local_regression.py fresh` | not run here (no Docker) | |
| Demo scenario | `seed.sql`, `demo_seed.sql`, `demo_scenario.sql` (twice) | 6 bookings at the 6 stages; second run does nothing | |
| Dart format and analyze | `dart format --output=none --set-exit-if-changed apps packages`, `flutter analyze` | not run here (no Flutter SDK); every Dart file parses | |
| rental_core, rental_data tests | `flutter test` in each package | not run here | |
| Mobile and admin widget tests | `flutter test` in each app | not run here | |
| Integration (device) | `cd apps/mobile && flutter test integration_test/app_smoke_test.dart -d <device>` | not run here | |
| Release build | tag `v1.0.0` (release.yml) | not run here | |

## Manual matrix (two Android phones and Chrome)

Result: **P** pass, **F** fail (open an issue and write its number), **-** not applicable. Device: A, B (phones),
C (Chrome). Use the demo project and the demo accounts.

| # | Case (plan section 14) | Expected | Device | Result | Date | Tester | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Sign up without ID, try to request | Request blocked with "Upload ID"; ID screen opens | A | | | | |
| 2 | Sign up with ID; admin verifies | Status banner turns verified; ID queue empty | A, C | | | | |
| 3 | ID rejected with a reason, resubmit | Reason shown; resubmission back in the queue | A, C | | | | |
| 4 | Renter lists an item (5 photos, large images) | Photos compressed under 300 KB; listing in Explore | B | | | | |
| 5 | Request, accept with the renter terms tick | Accept disabled until ticked; booking accepted | A, B | | | | |
| 6 | Admin approval (auto-approve off) | Order in the queue; approve moves it to "Pay now" | C, A | | | | |
| 7 | Pay with the borrower terms tick and proof | Upload disabled until ticked; "Manual payment (prototype)" visible | A | | | | |
| 8 | Rejected payment, then resubmit | Reason shown; resubmit works | C, A | | | | |
| 9 | Wrong amount at verification | Refused ("amount does not match") | C | | | | |
| 10 | Contact before and after verification | Phone and exact address hidden, then shown to the two parties only | A, B | | | | |
| 11 | Handover with a wrong code, then the right one | Counter goes down; right code completes | B, A | | | | |
| 12 | Five wrong codes, admin reset | Locked; admin reset; new code works | B, C, A | | | | |
| 13 | Handover without the ID photo | Refused | B | | | | |
| 14 | Receipt with a problem note | Admin sees the concern on the case | A, C | | | | |
| 15 | Return, no issues, settle, record payouts | Two ledger lines; refund shown as paid with the reference | B, C, A | | | | |
| 16 | Return with damage; admin deducts | Deduction capped at the deposit; refund reduced; Renter earning raised | B, C | | | | |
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
| 34 | Accessibility: TalkBack on Explore, item, payment | Buttons and status chips are read with their text | A | | | | |
| 35 | Admin on a narrow window | Side navigation becomes a drawer; tables scroll | C | | | | |

## Security tests (automated, `security_regression.test.sql`)

Each attack of the plan's security list runs as the real client role. Covered: anon reads and writes; making yourself
admin, changing your status or ID status; writing booking status, settings, ledger, audit log or terms directly; reading
another person's booking, private profile, ID submission, ID photo, handover photo, payment proof, ledger, audit log,
notifications or address; uploading into another user's ID folder; requesting without an ID, while suspended or for your
own item; skipping either terms tick or ticking the wrong version; a proof from someone else's folder; phone and address
before verification; the admin or the Renter reading the handover code; guessing the code (counted, locked at five, then
even the right code is refused); handover without the ID photo or with a photo never uploaded; every admin function as a
normal user; verifying the wrong amount; out-of-range rates; a rate change altering existing bookings; booking taken
dates again.
