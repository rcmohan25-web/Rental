# Software requirements

What Rental must do. Based on the Phase 2 specification of 29 Dec 2026 and the product as it is today. How each new part is
built: [design/marketplace-modes.md](design/marketplace-modes.md). When: [roadmap.md](roadmap.md).

**State:** Built = on `main`. Planned = designed, not built. Open = needs a decision or something from outside the code.

## 1. Words

| Word | Meaning |
| --- | --- |
| **Owner** | Publishes an item and provides it for rent |
| **Renter** | Finds an item and rents it |
| **Listing** | An item and its rental information, published by an Owner |
| **Managed Rental** | Sapati handles the request, payment, deposit, commission and settlement |
| **Peer-to-Peer** | Owner and Renter arrange everything themselves; the app helps them find and message each other |
| **Marketplace mode** | Which of the two applies to new interactions, for everyone |

> **The older documents, the app and the code still say Renter for the person who lends and Borrower for the person who
> takes.** The first build of Phase 2 changes that ([ADR-007](adr/ADR-007-owner-and-renter-names.md)). This file, `adr/`,
> `design/` and the Phase 2 part of the roadmap already use the words above.

## 2. People

| Person | Can |
| --- | --- |
| Owner and Renter | One account does both. Needs a submitted ID and a phone number to publish, request or contact |
| Admin | Runs the marketplace in the admin panel, with two-step sign-in |
| Admin with the mode permission | Also switches the marketplace mode |

## 3. Functional requirements

### Marketplace mode
| # | Requirement | State |
| --- | --- | --- |
| M1 | One mode applies to the whole app: `managed_rental` or `peer_to_peer`. The server decides it; an app never does | Planned |
| M2 | An admin with the mode permission switches it in the panel, after a confirmation and with a reason | Planned |
| M3 | A switch changes only new interactions. Every existing booking and conversation keeps the rules it began with | Planned |
| M4 | Each booking and conversation stores its mode and configuration version. Neither ever changes | Planned |
| M5 | Two admins cannot overwrite each other: a switch based on an old version is refused | Planned |
| M6 | Every switch records the admin, both modes, the version, the reason and the time | Planned |
| M7 | A request sent while the mode changes is handled completely under one mode | Planned |

### Managed Rental
| # | Requirement | State |
| --- | --- | --- |
| R1 | Request, acceptance, payment, handover, return, settlement and disputes as in [business-rules.md](business-rules.md) | Built |
| R2 | New requests are refused while Peer-to-Peer is active; running bookings continue to the end | Planned |
| R3 | Real online payments and refunds | Open: merchant account and lawyer |

### Peer-to-Peer
| # | Requirement | State |
| --- | --- | --- |
| P1 | A Renter contacts the Owner of a listing in the app. One conversation per listing and Renter | Planned |
| P2 | The two may exchange phone numbers and addresses; nothing is masked | Planned |
| P3 | The app offers no checkout, deposit, commission, handover code or settlement in this mode, and says so before the first message | Planned |
| P4 | Each person accepts the Peer-to-Peer terms once per version before contacting or answering | Planned; wording open (lawyer) |
| P5 | Either person can block the other and report a message, the listing or the person | Reports built; blocking planned |
| P6 | Limits on new conversations and messages stop mass messaging | Planned |
| P7 | No star ratings from Peer-to-Peer, because nothing proves that a rental took place | Planned |

### Listings, accounts and administration
| # | Requirement | State |
| --- | --- | --- |
| L1 | Listings with photos, search, filters and sorting, in both modes | Built |
| L2 | A listing stays published when the mode changes, so it carries the data for both modes, declared value included | Planned |
| L3 | Moderation, prohibited items, reports and complaints work the same in both modes | Built |
| A1 | Accounts, ID check, password reset, deletion, two-step sign-in for admins | Built |
| A2 | Notifications can always be left again, whichever way they were opened | Planned |
| D1 | Panel pages for users, listings, orders, payments, disputes, audit log and system state | Built |
| D2 | Marketplace Settings page: current mode, who changed it and when, what each mode means, history | Planned |

## 4. Quality requirements

| # | Requirement | How it is checked | State |
| --- | --- | --- | --- |
| Q1 | 100,000 accounts first, 1,000,000 later | Load test on a database with that many rows | Planned |
| Q2 | Speed goals per function | Set after the load test. Working target: 95 of 100 database reads under 100 ms at 100,000 accounts | Planned |
| Q3 | Rules and permissions hold in the database, whatever the app sends | SQL tests as real client roles | Built, extended per build |
| Q4 | Development and production are separate: data, keys, sign-in, storage | [ADR-004](adr/ADR-004-supabase-environment-strategy.md) | Open: paid plan |
| Q5 | Daily backups and a restore that was tried | A restore, photos included | Open: paid plan |
| Q6 | The published app keeps working after a database change | Changes add first and remove in a later release | Built, kept per build |
| Q7 | Every screen has loading, empty, error and success states, and meets WCAG 2.1 AA contrast and touch sizes | Widget tests and an accessibility review | Partly |
| Q8 | An availability target | Chosen with the plan and the support hours | Open |

"100,000 accounts" does not say how many people use the app at once. The load test assumes a share and states it.

## 5. Out of scope for Phase 2
Separate apps per mode, a mode per area or per user, payments inside Peer-to-Peer, microservices.
