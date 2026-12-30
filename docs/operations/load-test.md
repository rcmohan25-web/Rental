# Load test

What happens when many people use Rental at the same time. `docs/adr/ADR-005-scalability-strategy.md` measured one reader on a
large database; this test adds the crowd. Script: `tools/load_test.mjs`.

## The assumption
"100,000 accounts" does not say how many people are there at once. There are no real users to count yet, so this is a guess:

| | |
| --- | --- |
| Accounts | 100,000 |
| Use the app on one day | 10%, so 10,000 people |
| Stay each time | 10 minutes, once a day |
| Come in the busiest hour | 20%, so 2,000 people |
| **At the same time in that hour** | 2,000 × 10 / 60 = **about 330 people** |

The goals must hold for **400 people at once**. 1,000 are tested to see how much room is left. After the pilot, replace the guess
with what was counted.

## The goals
For 95 of 100 calls, measured at the server, without the way to the phone. At most 1 call in 1,000 may fail.

| Kind of call | Goal |
| --- | --- |
| Reading: Explore, listing, bookings, notifications, messages | 300 ms |
| Search | 300 ms |
| Sending: a booking request | 800 ms |
| A notification appears on an open phone | 2 s |

A refusal by a rule ("somebody else just took these days") is a correct answer, not a failure.

## Result, 30 Dec 2026
Full Supabase stack on one machine with 4 processor cores; 100,002 accounts, 50,000 listings, 200,000 bookings, 500,000
notifications. Each person opens Explore, searches, opens a listing, sometimes asks for it, looks at own bookings and messages,
with 2 to 8 seconds between two taps.

| Call | Goal | 400 people | 1,000 people | 1,000 people before the fix |
| --- | --- | --- | --- | --- |
| Explore | 300 ms | 7 ms | 11 ms | |
| Search | 300 ms | 6 ms | 6 ms | |
| Listing | 300 ms | 8 ms | 6 ms | **4.9 s** |
| Ratings of a listing | 300 ms | 8 ms | 6 ms | **4.8 s** |
| Own bookings | 300 ms | 5 ms | 4 ms | |
| Unread counts, notifications, messages | 300 ms | 7 ms | 10 ms | |
| Booking request | 800 ms | 24 ms | 10 ms | **3.7 s** |
| Notification on an open phone (200 phones) | 2 s | 767 ms | not tested | |
| Calls in a second | | 154 | 380 | 367 |
| Failed calls | under 0.1% | 0 | 0 | 2 |

**All goals are met**, with room for 1,000 people.

## What it found
1. **The ratings of a listing read all bookings.** At 1,000 people that kept the database busy and slowed everything else down. The
   index `bookings_item` (migration `20270112010000_bookings_by_listing.sql`) solves it.
2. **A refused live connection replaced a loaded list by an error.** Supabase's free plan accepts 200 live phones, and every open app
   is one. The app now keeps what it shows, reads again every 30 seconds and connects when there is room.

## What it does not show
| Gap | Why | When it is closed |
| --- | --- | --- |
| Times on Supabase's own machines | The test ran on our machine, together with the script that plays the crowd | Run it once on a new project that holds only made-up data, before opening to everyone |
| More than 200 live phones | The local stack has the limit of the free plan | The same run. The Pro plan includes 500 and charges $10 for each further 1,000; its limit is 10,000 ([limits](https://supabase.com/docs/guides/realtime/limits), [prices](https://supabase.com/docs/guides/realtime/pricing)) |
| Signing in, photos | They run on other parts of Supabase with their own limits | The same run |
| The mobile network in Nepal | Adds the same time to every call. Mumbai is the nearest region | Measured from a phone when rental-prod is made |
| 1,000,000 accounts | Not promised yet | `speed_check.py` with ten times the rows |

So the free plan is enough for a demo and for at most 200 open apps, and the assumed busiest hour needs Pro.

## Run it
```bash
supabase start
node tools/load_test.mjs --fill                    # 100,000 accounts; takes some minutes
node tools/load_test.mjs --people 400 --live 200   # the goals; the exit code is 1 when one is not met
node tools/load_test.mjs --people 1000             # the room that is left
supabase stop --no-backup
```
It writes booking requests, so it refuses rental-dev, rental-demo and every address that was not named for it. For a project made
for the test: `--test-project https://<ref>.supabase.co` with `LOAD_TEST_ANON_KEY`, `LOAD_TEST_JWT_SECRET` and
`LOAD_TEST_DB_URL`. **Never use a project with real people**, and add rental-prod to `NEVER` in the script on the day it is made.
