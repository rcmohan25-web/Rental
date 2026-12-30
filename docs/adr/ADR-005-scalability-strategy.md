# ADR-005: Measure, then indexes and locks, before bigger machines

**Status:** Accepted, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
The first goal is 100,000 accounts. On 29 Dec 2026 the current schema was filled on a test machine with 100,000 accounts,
50,000 listings, 200,000 bookings and 500,000 notifications, and each read was timed as a signed-in user. This shows which
queries grow with the data. It is not a load test and does not predict times on Supabase.

| Read | Now | With the proposed change |
| --- | --- | --- |
| Explore, newest first | 53 ms | under 1 ms |
| Explore, by price | 50 ms | under 1 ms |
| Search by title | 14 to 17 ms | under 1 ms |
| Own bookings and payouts, when a client sends no filter of its own | 0.9 s and 0.4 s | 13 ms and 4 ms, with the policy change below |
| Notifications, inbox, unread counts | under 1 ms | |
| Admin overview | 31 ms | |
| Admin analytics, 30 days | 209 ms | |
| Release checks | 2.2 s | |

Three problems do not show on today's screens:
- **All booking requests wait for one another.** Each takes two database-wide exclusive locks that were meant for changes of
  settings and terms.
- **Admin lists stop at a fixed number of rows, oldest first** (200 bookings, 500 payouts). Newer rows cannot be reached.
- **Policies ask "who is this?" or "is this an admin?" once per row** instead of once per query. The apps filter their own
  reads, so their screens are fast today, but any other client can cause the slow reads in the table.

## Decision
1. Indexes for Explore (newest, price) and a trigram index for title search.
2. Booking requests take those locks as shared; only changes of settings and terms take them exclusively.
3. Admin lists continue page by page from the last row shown, newest first where that is what admins need.
4. Policies evaluate `auth.uid()` and `is_admin()` once per query; overlapping read policies are merged.
5. Release checks and analytics are measured again after 1 to 4 and changed only if they are still slow.
6. A load test on Supabase itself then gives the speed goals and the machine size.

No cache servers, read replicas or microservices until that test shows a need.

## Consequences
One migration changes many policies, so the full security suite runs against it. One million accounts is checked with the same
script and ten times the rows, before that number is promised.

## Result of 1 to 5 (build 7, 29 Dec 2026)
Measured by `tools/sql_standalone/speed_check.py` on the same machine and data, before and after the migration
`20270111010000_database_speed.sql`. Each time is the middle one of several reads.

| Read | Before | After |
| --- | --- | --- |
| Explore, newest first | 40 ms | under 1 ms |
| Explore, lowest price | 54 ms | under 1 ms |
| Explore, highest price | 55 ms | under 1 ms |
| Explore, category and area | 11 ms | under 1 ms |
| Search, common word | 18 ms | under 1 ms |
| Search, one listing | 30 ms | 2 ms |
| Search, no result | 16 ms | under 1 ms |
| Own bookings | under 1 ms | under 1 ms |
| Own bookings, no filter sent | 901 ms | 19 ms |
| Own payouts, no filter sent | 776 ms | 11 ms |
| Own payments, no filter sent | 403 ms | 7 ms |
| Requests for an Owner | 34 ms | 5 ms |
| Earnings of an Owner | 14 ms | 8 ms |
| Notifications | under 1 ms | under 1 ms |
| Admin: overview | 46 ms | 30 ms |
| Admin: orders to approve | 711 ms | 13 ms |
| Admin: closed orders | 847 ms | 11 ms |
| Admin: cases to settle | 3.2 s | 52 ms |
| Admin: disputes | 3.6 s | 109 ms |
| Admin: closed cases | 1.0 s | 44 ms |
| Admin: payouts due | 30 ms | 13 ms |
| Admin: payouts paid | 66 ms | 14 ms |
| Admin: users | 45 ms | 7 ms |
| Admin: find a user | 104 ms | 3 ms |
| Admin: reviews | 36 ms | 3 ms |
| Admin: reports | 1.6 s | 15 ms |
| Admin: IDs to check | 93 ms | under 1 ms |
| Admin: analytics, 30 days | 610 ms | 808 ms |
| Admin: release checks | 2.3 s | 186 ms |

- The access rules give the same rows as before: 14 people on 41 tables, 574 comparisons, no difference.
- Requests for different listings no longer wait for each other. `check_requests.py` proves that, and that of 8 people who ask for
  the same days one gets the item.
- Analytics did not get faster (460 to 660 ms before, 600 to 800 ms after, in repeated runs). It is one admin page that is
  seldom opened, so it was left alone.
- The indexes take 208 MB instead of 136 MB at this size.
- These times are for one reader on a test machine.

## Result of 6 (build 9, 30 Dec 2026)
The load test ran on the full Supabase stack on a test machine: 100,000 accounts, 400 people at once (the assumed busiest hour) and
1,000. It found one more missing index, `bookings_item`; with it every goal is met for both. Goals, numbers and what the test does
not show: [load-test.md](../operations/load-test.md).

No cache server, read replica or microservice is needed for 100,000 accounts. The machine size is decided after the same test on a
hosted project; start with the machine included in the Pro plan, because it can be made bigger at any time.
