# Design: marketplace modes and Peer-to-Peer

**Approved on 29 Dec 2026, not built yet.** The database and API changes for Phase 2. Requirements:
[../requirements.md](../requirements.md). Reasons: [../adr/](../adr/README.md). When a build is merged, its part moves into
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

## 2. Tables

### New
| Table | Columns | Rules |
| --- | --- | --- |
| `marketplace_config` | `id` (always 1), `active_mode` (`managed_rental`, `peer_to_peer`), `version` bigint, `updated_at`, `updated_by` | Exactly one row, created by the migration as `managed_rental`, version 1. No client grants |
| `admin_permissions` | `user_id`, `permission` (`marketplace_mode`), `granted_at` | Key: both columns. Written in SQL only. Existing active admins get it in the migration |
| `conversations` | `id`, `item_id`, `owner_id`, `renter_id`, `marketplace_mode`, `marketplace_config_version`, `created_at`, `last_message_at`, `closed_at`, `closed_reason` | One per `item_id` and `renter_id`. Owner and Renter differ. Mode and version never change. The two parties and admins read; only functions write |
| `user_blocks` | `blocker_id`, `blocked_id`, `created_at` | Key: both people. A person reads only their own blocks |
| `peer_terms_acceptances` | `user_id`, `terms_document_id`, `accepted_at`, `app_version` | One per person and version. Never changes |

### Changed, always by adding
| Table | Change |
| --- | --- |
| `bookings` | `marketplace_mode` (not null, checked, default `managed_rental`) and `marketplace_config_version` (default 1). The snapshot trigger protects both |
| `booking_messages` | `conversation_id`; `booking_id` may be empty; exactly one of the two is set. The read policy also covers conversations |
| `notifications` | `conversation_id`; new event `conversation_message` |
| `terms_documents` | New audience `peer_to_peer`. It is never part of a booking's terms |

Indexes: `conversations(owner_id, last_message_at desc)`, `conversations(renter_id, last_message_at desc)`,
`booking_messages(conversation_id, created_at)`, `user_blocks(blocked_id)`.

## 3. Functions

### Configuration
| Function | Who | Returns | Errors |
| --- | --- | --- | --- |
| `get_marketplace_config()` | signed in | `{active_mode, version}` | `NOT_AUTHENTICATED` |
| `admin_get_marketplace_config()` | admin | the row, `updated_by_name`, `can_change`, `peer_terms_published`, `open_managed_bookings`, the last 50 switches | `NOT_ADMIN` |
| `admin_set_marketplace_mode(p_mode, p_expected_version, p_reason)` | admin with the permission | the new row | `NOT_ADMIN`, `PERMISSION_REQUIRED`, `INVALID_VALUE`, `REASON_REQUIRED`, `STALE_VERSION`, `INVALID_STATE` (already in this mode), `TERMS_UNAVAILABLE` |

Order inside a switch: exclusive lock 624003, permission, version, write, audit row. All in one transaction.

### Peer-to-Peer
| Function | Who | Returns | Errors |
| --- | --- | --- | --- |
| `start_conversation(p_item_id, p_body, p_terms_id, p_app_version, p_client_id)` | Renter | conversation and message. If one exists for this listing, the message goes there | `MODE_NOT_ACTIVE`, `ACCOUNT_RESTRICTED`, `KYC_REQUIRED`, `PHONE_REQUIRED`, `OWN_ITEM`, `ITEM_UNAVAILABLE`, `TERMS_NOT_ACCEPTED`, `TERMS_VERSION_MISMATCH`, `USER_BLOCKED`, `INVALID_VALUE`, `RATE_LIMITED` |
| `list_my_conversations(p_before, p_limit)` | party | newest first: listing title and photo, other person's first name, last message, unread count, `i_am_owner` | |
| `list_conversation_messages(p_conversation_id, p_before, p_limit)` | party, admin | same shape as `list_booking_messages`, `masking` always false | `NOT_ALLOWED` |
| `send_conversation_message(p_conversation_id, p_body, p_client_id, p_terms_id, p_app_version)` | party | the message. The Owner accepts the terms with the first answer | `NOT_ALLOWED`, `INVALID_STATE`, `USER_BLOCKED`, `TERMS_NOT_ACCEPTED`, `RATE_LIMITED` |
| `mark_conversation_read(p_conversation_id)` | party | number of messages | `NOT_ALLOWED` |
| `set_user_block(p_user_id, p_blocked)` | signed in | `{blocked}` | `INVALID_VALUE`, `NOT_ALLOWED` (admins and strangers without any contact) |
| `list_my_blocks()` | signed in | first name and date | |

### Changed, same signature
| Function | Change |
| --- | --- |
| `create_booking_request` | Shared lock 624003, then `MODE_NOT_ACTIVE` unless the mode is `managed_rental`; stores mode and version. A repeated call with the same retry key still returns the first booking. A block between the two gives `ITEM_UNAVAILABLE`, so that it does not tell who blocked whom |
| `report_booking_message`, `admin_list_message_reports` | Work for conversation messages too |
| `count_unread_messages` | Adds `by_conversation`; `total` includes both |
| `request_account_deletion` | Closes the person's conversations and removes their blocks |
| `admin_release_status` | Checks: configuration row, someone holds the permission, Peer-to-Peer terms published and reviewed (a warning) |

Every other booking function stays unchanged and never reads the current mode.

## 4. Rules that are easy to get wrong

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

## 5. Screens

**Admin panel, Marketplace Settings:** current mode with date and admin, what each mode means, number of managed bookings
still running, history, and one button to switch. The dialog names the effect, asks for a reason and the typed mode name.
`STALE_VERSION` reloads the page and says that someone else changed it. Without the permission the page is read-only.

**App:** the listing page shows price, dates and "Send rental request" in Managed Rental. In Peer-to-Peer it shows
"Asking price per day", a short notice that Sapati does not handle money here, and "Contact Owner". Conversations get a
Messages list. While the mode is loading or unknown, neither button works.

## 6. Tests each part needs

- **SQL:** every function for signed-out, stranger, other party, suspended, admin without permission and admin with it.
- **Isolation:** one booking is taken through the whole managed workflow while the mode is switched after every step.
- **Concurrency:** requests and conversations run while the mode is switched repeatedly; no row has a mode that differs from
  its version. Two admins switch at the same version; exactly one succeeds.
- **Compatibility:** the published app's calls still work after each migration.
- **Dart:** both modes on the in-memory data, loading, unknown mode, and a mode that changes while the page is open.
- **Live:** one conversation from first message to block and report, on a real Supabase stack in CI.
