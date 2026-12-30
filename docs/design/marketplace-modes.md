# Design: marketplace modes and Peer-to-Peer

**Approved on 29 Dec 2026.** The database and API are built: contract sections 5.6a and 5.6b (v2.14). The admin page is
built: [../admin-guide.md](../admin-guide.md). The app screens are built
(section 3). Requirements: [../requirements.md](../requirements.md). Reasons: [../adr/](../adr/README.md). When a build is merged, its part moves into
`docs/api-contract.md`, which stays the only contract. Owner lends, Renter takes; the existing columns `lender_id` and
`borrower_id` mean Owner and Renter.

## 1. How it fits together

```mermaid
flowchart TB
    APP["Mobile app<br/>Owner and Renter"] --> API
    WEB["Admin panel"] --> API
    subgraph API["Supabase: functions and row level security"]
        CFG["Marketplace configuration<br/>one row, versioned"]
        SHARED["Shared: accounts, ID check, listings, search,<br/>moderation, reports, complaints, notifications"]
        MAN["Managed Rental<br/>bookings, payments, handover,<br/>settlement, disputes"]
        P2P["Peer-to-Peer<br/>conversations"]
        CHAT["Messages<br/>one table for both"]
        LOG["Audit log"]
    end
    CFG -->|"new booking only when managed_rental"| MAN
    CFG -->|"new conversation only when peer_to_peer"| P2P
    SHARED --> MAN
    SHARED --> P2P
    MAN --> CHAT
    P2P --> CHAT
    CFG --> LOG
```

What a Renter's "I want this" does:

```mermaid
sequenceDiagram
    actor R as Renter
    participant S as Server
    actor O as Owner
    R->>S: get_marketplace_config
    S-->>R: mode and version (decides the button)
    alt managed_rental
        R->>S: create_booking_request
        S->>S: shared lock, check mode, store mode and version
        S-->>O: new request
    else peer_to_peer
        R->>S: start_conversation (first message)
        S->>S: shared lock, check mode, terms, blocks and limits
        S-->>O: new message
    end
    Note over R,S: Wrong mode for the call: MODE_NOT_ACTIVE.<br/>The app reads the mode again and shows the other button.
```

## 2. Rules that are easy to get wrong

| Case | Behaviour |
| --- | --- |
| Switch to Peer-to-Peer with requests waiting | They can still be accepted, declined, paid and settled |
| Switch back to Managed Rental | Open conversations continue. New ones get `MODE_NOT_ACTIVE` |
| Auto-accept, delivery fee, deposit | Kept on the listing, hidden in Peer-to-Peer, used again after a switch back |
| Declared value | Required to publish in both modes, so that a switch never leaves listings without it |
| Listing paused or deleted | The conversation stays readable and usable; no new one starts |
| Person suspended | Cannot start or send. Others can still read |
| Blocked | Neither can write in Peer-to-Peer. A running managed booking keeps its chat |
| Installed app older than Phase 2 | Browses normally. In Peer-to-Peer its request fails with a general message. So the new app must be released before the first switch; the settings page warns when the minimum version is older |

## 3. Screens

**App:** the listing page shows price, dates and "Send rental request" in Managed Rental. In Peer-to-Peer it shows
"Asking price per day", a short notice that Sapati does not handle money here, and "Contact Owner". Conversations get a
Messages list. While the mode is loading or unknown, neither button works. Someone's own listing has no button.

The listing form asks for an asking price and no delivery fee in Peer-to-Peer; a fee saved earlier stays. The Listings tab leads
to Messages first and hides Auto-accept. The Bookings tab says that running bookings continue and new rentals are arranged in
Messages.

The page reads the mode each time it opens. When the server answers `MODE_NOT_ACTIVE`, the page says that nothing was sent,
reads the mode again and shows what is possible now.

## 4. Tests each part needs

- **SQL:** every function for signed-out, stranger, other party, suspended, admin without permission and admin with it.
- **Isolation:** one booking is taken through the whole managed workflow while the mode is switched after every step.
- **Concurrency:** requests and conversations run while the mode is switched repeatedly; no row has a mode that differs from
  its version. Two admins switch at the same version; exactly one succeeds.
- **Compatibility:** the published app's calls still work after each migration.
- **Dart:** both modes on the in-memory data, loading, unknown mode, and a mode that changes while the page is open.
- **Live:** one conversation from first message to block and report, on a real Supabase stack in CI.
