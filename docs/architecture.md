# Architecture

How the parts fit together. Read with `docs/data-model.md` (tables), `docs/state-machine.md` (booking statuses),
`docs/security.md` (access) and `docs/api-contract.md` (every function).

## 1. System context

```mermaid
flowchart LR
    B["Renter<br/>(Android app)"] -->|HTTPS, anon key + user JWT| SB
    R["Owner<br/>(Android app)"] -->|HTTPS, anon key + user JWT| SB
    A["Sapati admin<br/>(Rental Admin, Chrome)"] -->|HTTPS, anon key + admin JWT| SB
    subgraph SB["Supabase project (free tier)"]
        AUTH["Auth<br/>e-mail + password"]
        REST["PostgREST<br/>RPCs and RLS reads"]
        RT["Realtime<br/>bookings, notifications"]
        ST["Storage<br/>5 buckets"]
        PG[("PostgreSQL<br/>tables, RLS, RPCs,<br/>pg_cron, Vault")]
        EF["Edge Functions<br/>delete-user,<br/>purge-identity-photos,<br/>deliver-notifications, esewa,<br/>ops-check, backup-manifest"]
        AUTH --- PG
        REST --- PG
        RT --- PG
        ST --- PG
        EF -->|service role| PG
    end
    GH["GitHub Actions<br/>CI, release, backup,<br/>keep-alive, retention"] -->|secrets| SB
    CF["Cloudflare Pages<br/>admin web hosting"] -.serves.-> A
    PAY["eSewa / Khalti / bank<br/>(outside the app)"] -.manual payment.-> B
```

With the static QR the Renter pays Sapati outside the app and uploads proof, and an admin verifies it. eSewa online
payment runs in test mode and is verified by the server. Payouts and refunds are made outside the app and only recorded (`docs/honesty-rules.md`).

## 2. Code structure

```mermaid
flowchart TB
    subgraph apps
        M["apps/mobile<br/>Renter + Owner features"]
        W["apps/admin_web<br/>admin features"]
    end
    subgraph packages
        C["rental_core<br/>theme, widgets, money.dart,<br/>honesty texts, formatters"]
        D["rental_data<br/>models, repository interfaces,<br/>fake/ and supabase/ implementations,<br/>RentalBackend factories"]
    end
    M --> C
    M --> D
    W --> C
    W --> D
    D --> C
    D -->|supabase_flutter| S[("supabase/<br/>migrations, tests, functions, seed")]
    F["shared/fixtures<br/>money_cases.json"] --> C
    F --> S
```

- **One seam.** Apps never import Supabase. Every screen reads a Riverpod provider that calls a `RentalBackend`
  factory, which returns the Supabase repository when the build has `SUPABASE_URL` and the anon key, and an in-memory
  fake otherwise. So every screen runs offline on fakes (demos, widget tests) and the same code runs on live data.
- **Rules live in the database.** Every status change, money amount, snapshot and permission is decided by a
  PostgreSQL function (`SECURITY DEFINER`, empty `search_path`) or a constraint. The apps only show and ask. The fakes
  copy the same rules so the UI behaves the same offline; the SQL suites are the reference.
- **Money in one formula, twice.** `money.dart` (Dart) and `rental_private.calculate_money` (SQL) are tested against
  the same fixture file, so a price shown in the app is the price the server charges.
- **Feature folders.** `apps/*/lib/features/<feature>/{application,presentation}/` plus a `routes.dart` the router only
  aggregates.

### The main models

The Dart classes of `packages/rental_data`. Columns and rules are in [data-model.md](data-model.md).

```mermaid
classDiagram
    class Profile { fullName; phone; kycStatus }
    class Item { ownerId; title; dailyPrice; declaredValue; status }
    class Booking { ownerId; renterId; dates; status; deposit }
    class LedgerEntry { type; amount; status }
    class ConversationThread { itemId; iAmOwner; canSend; termsNeeded }
    class ChatMessage { senderId; body; readAt }
    class TermsDocument { audience; version; body }
    class MarketplaceConfig { mode; version }
    Profile "1" --> "*" Item : lends
    Item "1" --> "*" Booking : Managed Rental
    Item "1" --> "*" ConversationThread : Peer-to-Peer
    Booking "1" --> "*" LedgerEntry : payout and refund
    Booking "1" --> "*" ChatMessage : masked until paid
    ConversationThread "1" --> "*" ChatMessage : not masked
    Booking "*" --> "3" TermsDocument : versions at the request
    MarketplaceConfig ..> Booking : lets begin
    MarketplaceConfig ..> ConversationThread : lets begin
```

## 3. One request, end to end

```mermaid
sequenceDiagram
    autonumber
    actor Bo as Renter app
    actor Re as Owner app
    actor Ad as Admin web
    participant DB as Supabase (RPCs + RLS)
    Bo->>DB: create_booking_request(item, dates)
    Note over DB: ID gate, dates free, rates and<br/>3 terms versions snapshotted
    DB-->>Re: notification + realtime
    Re->>DB: renter_decide_booking(accept, owner terms ticked)
    Note over DB: overlapping requests auto-declined
    alt auto_approve_orders on and both IDs verified
        DB->>DB: renter_accepted -> awaiting_payment
    else
        Ad->>DB: admin_approve_order
    end
    Bo->>DB: upload proof, submit_payment_proof(renter terms ticked)
    Ad->>DB: admin_verify_payment(amount = fee + deposit)
    Note over DB: 6-digit code derived (HMAC, secret in Vault),<br/>phone and exact address unlock
    Bo->>Bo: shows the code (get_handover_code)
    Re->>DB: record_handover(code, photos, checklist, face + ID photo)
    Bo->>DB: confirm_receipt
    Re->>DB: record_return (or report_damage)
    Ad->>DB: settle_booking or admin_resolve_case
    Note over DB: 2 ledger lines: Owner earning, deposit refund<br/>(late fee or deduction moved between them)
    Ad->>DB: admin_mark_ledger_paid(reference, screenshot)
    Bo->>DB: submit_review
    Re->>DB: submit_review
```

### Peer-to-Peer instead

One mode is active for the whole marketplace (contract 5.6a). In Peer-to-Peer the steps above cannot begin, and running
bookings still finish. Accounts, ID check, listings, search, reports and notifications are the same in both modes.

```mermaid
flowchart TB
    CFG["marketplace_config<br/>one row, versioned"]
    SHARED["Shared: accounts, ID check, listings, search,<br/>moderation, reports, complaints, notifications"]
    MAN["Managed Rental<br/>bookings, payments, handover,<br/>settlement, disputes"]
    P2P["Peer-to-Peer<br/>conversations"]
    CHAT["booking_messages<br/>one table for both"]
    CFG -->|"new booking only when managed_rental"| MAN
    CFG -->|"new conversation only when peer_to_peer"| P2P
    CFG -->|"every switch"| LOG["audit log"]
    SHARED --> MAN & P2P
    MAN --> CHAT
    P2P --> CHAT
```

```mermaid
sequenceDiagram
    autonumber
    actor Re as Renter app
    actor Ow as Owner app
    participant DB as Supabase (RPCs + RLS)
    Re->>DB: get_peer_terms
    Re->>DB: start_conversation(listing, first message, terms ticked)
    Note over DB: mode, ID, phone, listing, block,<br/>terms and daily limit checked
    DB-->>Ow: notification + realtime
    Ow->>DB: send_conversation_message(answer, terms ticked once)
    DB-->>Re: notification + realtime
    Note over Re,Ow: They agree on price, handover and payment themselves.<br/>No booking, payment or deposit exists in the database.
    opt trouble
        Re->>DB: report_booking_message, set_user_block
    end
```

## 4. Deployment and operations

```mermaid
flowchart LR
    dev["Developer machine<br/>flutter run (fakes or dev project)"] -->|PR| gh["GitHub main<br/>(protected)"]
    gh -->|flutter-ci.yml| ci1["format, analyze,<br/>all Dart tests, debug APK, web build"]
    gh -->|db-ci.yml| ci2["migrations + 1,457 SQL assertions<br/>(plain PostgreSQL and Supabase stack)"]
    gh -->|tag v1.0.0: release.yml| rel["signed APKs + admin zip<br/>+ checksums -> draft release"]
    gh -->|tag or manual: deploy-admin.yml| cf["Cloudflare Pages<br/>rental-admin"]
    sched["Scheduled workflows"] --> keep["keepalive.yml<br/>every 3 days"]
    sched --> bak["backup-db.yml<br/>weekly, encrypted"]
    sched --> buck["backup-buckets.yml<br/>weekly, encrypted"]
    sched --> ops["ops-check.yml, uptime.yml<br/>daily and uptime checks"]
    sched --> ret["retention.yml<br/>daily photo purge"]
    cron["pg_cron in the database"] --> jobs["expiry, overdue, reminders, escalation,<br/>payment holds, notification delivery"]
```

The environments and their secrets are in `docs/environments.md`. There is no production environment yet.

## 5. Release and trust features

| Piece | Where | Why |
| --- | --- | --- |
| Handover code secret in Supabase Vault | migration `20261217010000` | A secret should not sit in a normal table; the same secret is copied, so issued codes stay valid |
| `get_app_status`, minimum app version, service notice | migration, `apps/mobile/lib/shared/app_status.dart`, admin Release checks | Ask old APKs to update after a breaking change; tell users when payment checks are paused |
| "Terms you accepted" with PDF | `profile_kyc`, `get_my_terms_acceptances` | Users can re-read and save the exact version they accepted |
| Legal review record | `terms_documents.reviewed_*`, `admin_record_terms_review` | Sapati's legal team reviews the wording; the review is now recorded |
| Go-live checklist | `admin_release_status`, admin **Release checks** | One screen that checks settings, terms, admins, buckets, RLS, function hardening, signed-out surface, jobs, Vault, version |
| Security suite | `supabase/tests/security.test.sql` (74) | A list of attacks, run as real client roles |
| Standalone SQL runner | `tools/sql_standalone/` | Check every migration and suite on plain PostgreSQL (fast CI job, no Docker) |
| Release pipeline | `.github/workflows/release.yml`, Android signing, brand icons | Signed, obfuscated APKs and the admin zip on a draft GitHub release from a tag |

## 6. Payments, delivery, chat and operations

- **eSewa (test mode):** app -> Edge Function `esewa` (start: RPC as the user + signing) -> eSewa page in a web view ->
  app stops at the success URL -> `esewa` verify -> eSewa status API -> `service_complete_gateway_payment`.
- **Delivery and maps:** `flutter_map` with OpenStreetMap tiles, pin picker; directions by a Google Maps link
  (`url_launcher`), no Google API key.
- **Chat:** `booking_messages` in the realtime publication; the app watches it and re-reads `list_booking_messages`.
- **Operations:** GitHub Actions `ops-check.yml` (daily) and `backup-buckets.yml` (weekly) call Edge Functions with
  `x-cron-secret`; Sentry free tier in both apps (`shared/monitoring.dart`, `config/monitoring.dart`).
