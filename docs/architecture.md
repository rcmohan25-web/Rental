# Architecture

**Owner: Mohan.** State at version 1.0.0 (Builds 0.8 and 0.9). For the report: this file plus `docs/data-model.md` (tables and
ER diagram), `docs/state-machine.md` (lifecycle), `docs/security.md` and `docs/api-contract.md` (every RPC; Appendix A is the generated list of
every database function) describe the whole system. Diagrams are Mermaid: GitHub renders them, and
https://mermaid.live exports them as PNG or SVG for the report.

## 1. System context

```mermaid
flowchart LR
    B["Borrower<br/>(Android app)"] -->|HTTPS, anon key + user JWT| SB
    R["Renter<br/>(Android app)"] -->|HTTPS, anon key + user JWT| SB
    A["Sapati admin<br/>(Rental Admin, Chrome)"] -->|HTTPS, anon key + admin JWT| SB
    subgraph SB["Supabase project (free tier)"]
        AUTH["Auth<br/>e-mail + password"]
        REST["PostgREST<br/>RPCs and RLS reads"]
        RT["Realtime<br/>bookings, notifications"]
        ST["Storage<br/>4 buckets"]
        PG[("PostgreSQL<br/>tables, RLS, RPCs,<br/>pg_cron, Vault")]
        EF["Edge Functions<br/>delete-user,<br/>purge-identity-photos"]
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

Money never moves through the app: the Borrower pays Sapati outside the app and uploads proof, an admin verifies it,
and payouts and refunds are made outside the app and only recorded (`docs/honesty-rules.md`).

## 2. Code structure

```mermaid
flowchart TB
    subgraph apps
        M["apps/mobile<br/>Borrower + Renter features"]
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
  aggregates. One owner per folder (`.github/CODEOWNERS`).

## 3. One request, end to end

```mermaid
sequenceDiagram
    autonumber
    actor Bo as Borrower app
    actor Re as Renter app
    actor Ad as Admin web
    participant DB as Supabase (RPCs + RLS)
    Bo->>DB: create_booking_request(item, dates)
    Note over DB: ID gate, dates free, rates and<br/>3 terms versions snapshotted
    DB-->>Re: notification + realtime
    Re->>DB: renter_decide_booking(accept, renter terms ticked)
    Note over DB: overlapping requests auto-declined
    alt auto_approve_orders on and both IDs verified
        DB->>DB: renter_accepted -> awaiting_payment
    else
        Ad->>DB: admin_approve_order
    end
    Bo->>DB: upload proof, submit_payment_proof(borrower terms ticked)
    Ad->>DB: admin_verify_payment(amount = fee + deposit)
    Note over DB: 6-digit code derived (HMAC, secret in Vault),<br/>phone and exact address unlock
    Bo->>Bo: shows the code (get_handover_code)
    Re->>DB: record_handover(code, photos, checklist, face + ID photo)
    Bo->>DB: confirm_receipt
    Re->>DB: record_return (or report_damage)
    Ad->>DB: settle_booking or admin_resolve_case
    Note over DB: 2 ledger lines: Renter earning, deposit refund<br/>(late fee or deduction moved between them)
    Ad->>DB: admin_mark_ledger_paid(reference, screenshot)
    Bo->>DB: submit_review
    Re->>DB: submit_review
```

## 4. Deployment and operations

```mermaid
flowchart LR
    dev["Developer machine<br/>flutter run (fakes or dev project)"] -->|PR| gh["GitHub main<br/>(protected)"]
    gh -->|flutter-ci.yml| ci1["format, analyze,<br/>all Dart tests, debug APK, web build"]
    gh -->|db-ci.yml| ci2["migrations + 827 SQL assertions<br/>(plain PostgreSQL and Supabase stack)"]
    gh -->|tag v1.0.0: release.yml| rel["signed APKs + admin zip<br/>+ checksums -> draft release"]
    gh -->|tag or manual: deploy-admin.yml| cf["Cloudflare Pages<br/>rental-admin"]
    sched["Scheduled workflows"] --> keep["keepalive.yml<br/>every 3 days"]
    sched --> bak["backup-db.yml<br/>weekly dump"]
    sched --> ret["retention.yml<br/>daily photo purge"]
    cron["pg_cron in the database"] --> jobs["expiry 15 min, overdue hourly,<br/>reminders hourly, escalation daily"]
```

Two Supabase projects: **rental-dev** (development, may be reset) and **rental-demo** (the release APK and the
deployed admin panel point here). Setup and the release procedure: `docs/release/release-runbook.md`.

## 5. Phase 5 additions (Build 0.8)

| Piece | Where | Why |
| --- | --- | --- |
| Handover code secret in Supabase Vault | migration `20261217010000` | The contract (section 8) asked for Vault; the same secret is copied, so issued codes stay valid |
| `get_app_status`, minimum app version, service notice | migration, `apps/mobile/lib/shared/app_status.dart`, admin Release checks | Ask old APKs to update after a breaking change; tell users when payment checks are paused |
| "Terms you accepted" with PDF | `profile_kyc`, `get_my_terms_acceptances` | Plan 4.2 and 6.2: re-read the accepted version at any time; in-app PDF of the accepted terms |
| Legal review record | `terms_documents.reviewed_*`, `admin_record_terms_review` | Supervisor decision: Sapati's legal team reviews the wording; the review is now recorded |
| Go-live checklist | `admin_release_status`, admin **Release checks** | One screen that checks settings, terms, admins, buckets, RLS, function hardening, signed-out surface, jobs, Vault, version |
| Security suite | `supabase/tests/security_regression.test.sql` (74) | The plan's section 14 attack list, run as real client roles |
| Standalone SQL runner | `tools/sql_standalone/` | Check every migration and suite on plain PostgreSQL (fast CI job, no Docker) |
| Release pipeline | `.github/workflows/release.yml`, Android signing, brand icons | Signed, obfuscated APKs and the admin zip on a draft GitHub release from a tag |

## 6. Builds 1.3 to 1.6

- **eSewa (test mode):** app -> Edge Function `esewa` (start: RPC as the user + signing) -> eSewa page in a web view ->
  app stops at the success URL -> `esewa` verify -> eSewa status API -> `service_complete_gateway_payment`.
- **Delivery and maps:** `flutter_map` with OpenStreetMap tiles, pin picker; directions by a Google Maps link
  (`url_launcher`), no Google API key.
- **Chat:** `booking_messages` in the realtime publication; the app watches it and re-reads `list_booking_messages`.
- **Operations:** GitHub Actions `ops-check.yml` (daily) and `backup-buckets.yml` (weekly) call Edge Functions with
  `x-cron-secret`; Sentry free tier in both apps (`shared/monitoring.dart`, `config/monitoring.dart`).
