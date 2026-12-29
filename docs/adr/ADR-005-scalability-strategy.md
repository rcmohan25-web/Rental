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
