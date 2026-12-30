# Roadmap

How Rental goes from a working prototype to a service real people can use. Written 29 Dec 2026. The order matters more than
the dates: each milestone removes a reason why the next one would be unsafe. Nothing here is built yet unless it says
**Done** or **Built**.

> **Phase 2 comes first.** The owner's specification of 29 Dec 2026 adds a second way of working, Peer-to-Peer, and asks for
> production readiness at 100,000 accounts. It is the newer instruction, so it sets the order. What was left of the earlier
> milestones is placed below. **Owner lends and Renter takes** everywhere
> ([ADR-007](adr/ADR-007-owner-and-renter-names.md)).

## Phase 2: two marketplace modes and production readiness

Requirements: [requirements.md](requirements.md). How it is built: [architecture.md](architecture.md) and [api-contract.md](api-contract.md).
Each build is one or more pull requests, and the next starts when the previous one is merged.

| Build | Contents | Done when | Specification |
| --- | --- | --- | --- |
| 1. Audit and design (**done**, approved 29 Dec 2026) | Audit of the code and both databases, requirements, decision records, database and API design | The owner approved the design | P2-01, P2-02 |
| 2. Owner and Renter names (**done**) | The new words in the app, panel, push, e-mail, PDF, terms and documents; Dart code renamed | Nobody reads "Borrower" any more; a test proves that each old database value still means the same person | P2-02 |
| 3. Marketplace configuration (**done**) | Mode, version, permission, audit, mode on every booking, server check | Switching works in the database, and a booking survives a switch at every step | P2-03 |
| 4. Peer-to-Peer server (**done**) | Conversations, terms, blocking, limits, reports, push | Two people can talk about a listing on a real Supabase stack; strangers see nothing | P2-04 |
| 5. Marketplace Settings (**done**) | The admin page with confirmation, history and a safe answer to a stale version | An admin can switch and see who did it before | P2-05 |
| 6. App in both modes (**done**) | Mode-dependent listing page, Messages, contact, block and report; Notifications can always be left | Both modes pass their widget tests, and every way into Notifications leads out again | P2-04, P2-06 |
| 7. Speed of the database (**done**) | Indexes, shared locks, policies, every long list page by page ([ADR-005](adr/ADR-005-scalability-strategy.md)) | Measured again at 100,000 accounts, all security tests green | P2-07 |
| 8. Journeys and design system (**done**) | Shorter sign-up and listing form, the Bookings and Listings tabs in Peer-to-Peer, search, one style for empty, error and success, accessibility | [Accessibility review](design/accessibility-review.md) without open serious points | P2-06 |
| 9. Production and load test (**free parts done**, 30 Dec 2026) | Load test ([results](operations/load-test.md)), weekly restore test, [steps for rental-prod](operations/production-setup.md), rollback practice. Left: buying and setting up rental-prod | The restore worked and the speed goals are written down | P2-07 |
| 10. Release (**1.1.0 prepared**) | Version, release notes, all documents, one [test list](operations/release-test-matrix.md) for both modes, draft Peer-to-Peer terms. Left: the test on two phones and Chrome, the release, watching it for a week, the lawyer | The [launch checklist](launch-checklist.md) has no open line for a closed pilot | P2-08 |

Build 9 needs a purchase and accounts from the owner. The first switch to Peer-to-Peer needs the new app on people's phones
and Peer-to-Peer terms from the lawyer.

### Where the earlier milestones went
| Earlier milestone | Now |
| --- | --- |
| 2.0: what is left (production project, restore, sign-in settings, crash reports) | Build 9 |
| 2.1: company papers, legal texts, record keeping, incident plan | In parallel, by the owner; needed for build 10. Peer-to-Peer terms are a new question for the lawyer |
| 2.2: live payments | After Phase 2, and needed only for Managed Rental with real money |
| 2.3, 2.4, 3.0 | After Phase 2, in the same order |

### What happens to each document
| Document | Action | Build |
| --- | --- | --- |
| Requirements, decision records | New | 1 |
| API contract, data model, security | Update with every database change | 3, 4, 7 |
| Business rules, state machine | Update: both modes, what a switch does | 3, 4 |
| Architecture | Update: target structure, context and data flow diagrams | 4 |
| Admin guide | Split from the user guide and extended with the mode | 5 |
| User guide, honesty rules, limitations | Update: words, then Peer-to-Peer | 2, 6 |
| Class diagram of the main models | New, short, in the architecture document | 6 |
| Testing | Update: isolation, concurrency and load tests | 3, 9 |
| Environments, release runbook, backup and restore | Update for production | 9 |
| README, launch checklist | Update | 2, 10 |
| Phase 2 design (`design/marketplace-modes.md`) | Removed: everything in it is built and described in the contract, business rules and architecture | 10 |
| Peer-to-Peer terms | New draft for the lawyer | 10 |

## Earlier milestones

| Milestone | Outcome | Needs from outside the code |
| --- | --- | --- |
| [2.0 Production foundations](#20-production-foundations) | The system can hold real people's data safely | Paid Supabase plan, a domain, password manager |
| [2.1 Legal and trust](#21-legal-and-trust) | Sapati may operate, and users know who they deal with | Company papers, a lawyer, registration |
| [2.2 Live payments](#22-live-payments) | Real money comes in, and goes back correctly | eSewa merchant account |
| [2.3 Public launch](#23-public-launch) | People can install it and get help | Play developer account, testers, support staff |
| [2.4 Growth](#24-growth) | More people can use it, for more things | What the pilot teaches |
| [3.0 Automation](#30-automation) | Less manual work per booking | Volume that justifies the cost |

Milestones 2.1 and 2.2 depend on papers that take weeks, so **start their paperwork while 2.0 is being built**.

## 2.0 Production foundations

**Done when** a stranger's ID photo could be stored without worry, and a lost database could be back the same day.

| # | Change | Why (what is true today) |
| --- | --- | --- |
| 1 | **Done.** Release builds refuse to start without backend keys | They ran silently on in-memory data, with a known admin login. The release and deploy workflows now check the keys too |
| 2 | A separate `rental-prod` project, with its own secrets, deploy step and approval | The release points at the demo project |
| 3 | **Done.** Forgot password, change password, change e-mail | A user who forgot the password was locked out |
| 4 | **Built, to switch on.** E-mail confirmation on, longer minimum password | On in the repository and the local stack. The hosted projects still have confirmation off and a minimum of 6; `tools/setup_auth.mjs` switches them, after the new app version is out |
| 5 | **Done.** Two-step sign-in for admins | One admin password opened every ID photo. Live and required on rental-demo since 29 Dec 2026 |
| 6 | Real backups and a tested restore, including photos | **Restore test built** (weekly, photos included). The first try showed that the dumps lacked four things a working app needs; fixed. Daily backups come with the paid plan |
| 7 | **Done.** Content-Security-Policy enforced on the admin panel | It only reported |
| 8 | **Built, one step left.** Supabase, Sentry and uptime alerts that reach a person | Waiting payments and reports only showed in a log. The daily check and a new uptime check now open an issue assigned to the owner. Left: a free Sentry account for crash reports |
| 9 | **Done.** Dependency updates that pass again | One workflow file was not valid YAML, which stopped Dependabot. It is fixed, and CI now checks every workflow file |
| 10 | **Done.** End-to-end test of the booking flow against a real Supabase stack in CI | The Dart tests used in-memory data and the SQL tests used no app. The test uses the apps' data layer, not their screens |

The free Supabase plan pauses after a week without use, has no automatic backups and allows 500 MB of data. The Pro plan
starts at $25 a month and adds daily backups kept for 7 days; restoring to any minute costs from $100 a month more
([Supabase pricing](https://supabase.com/pricing.md)). Pro is enough for the pilot.

## 2.1 Legal and trust

**Done when** Sapati is registered to do this and a lawyer has approved every text a user accepts.

Nepal's rules changed recently. E-commerce businesses must register on the Department of Commerce portal, with fines of up
to Rs 200,000 for not doing it
([Kathmandu Post, July 2025](https://kathmandupost.com/money/2025/07/08/nepal-s-online-sellers-must-register-or-pay-up-to-rs200-000-fine)).
Later rules add security, record-keeping and complaint duties
([Kathmandu Post, January 2026](https://kathmandupost.com/money/2026/01/10/online-business-platforms-come-under-ict-minimum-standards)).
This table is a reading of news reports, not legal advice. A lawyer has to confirm how it applies to a rental marketplace.

| # | In the product | In the company |
| --- | --- | --- |
| 1 | **Built for the app, to fill in.** Company name, registration number, address and contact person shown in the app and on the web. Admins fill them in under Settings. Left: the website (2.3) | Register the business and the platform |
| 2 | **Built.** Complaint form with a number, a status and a deadline. The deadline of 15 days is a draft for the lawyer | Name a person who handles complaints |
| 3 | **Built, wording to approve.** Privacy policy and support contact linked from sign-up, log-in and Profile. The [draft](legal/privacy-policy-draft.md) lists the questions for the lawyer. Left: the store page (2.3) | Have the policy written; decide how long each kind of data is kept |
| 4 | Final terms for Renters, Owners and general use; remove "prototype" labels only after the review is recorded | Legal review, in Nepali and English |
| 5 | **Built, list to decide.** Prohibited items list, enforced when a listing is published. Admins keep it; the first list is a draft with drones still allowed | Decide the list (weapons, drones, vehicles, medicine) |
| 6 | Cancellation and refund rules shown before paying | Decide them; see 2.2 |
| 7 | Record keeping that matches the law, separate from the 30-day removal of ID photos | Confirm the number of years |
| 8 | Incident plan: how to pause the service and tell users (the service notice exists) | Name who decides |

**Ask the lawyer first:** may Sapati hold customers' deposits in its own account, or does that need a licence from Nepal
Rastra Bank or a payment partner? The answer can change the payment design, so get it before building 2.2.

## 2.2 Live payments

**Done when** real payments, refunds and payouts match the bank and eSewa statements every day.

| # | Change | Why (what is true today) |
| --- | --- | --- |
| 1 | Switch eSewa to live, with separate secrets for each environment | The function supports live mode, but every text says test mode |
| 2 | Replace the QR images | All three files are the same placeholder image, not Sapati's accounts |
| 3 | Cancel after paying, with clear refund rules for both sides | Cancelling is possible only before payment |
| 4 | Refund queue with a deadline, and a message to the user at each step | Refunds are paid by hand and only recorded |
| 5 | Daily reconciliation: bookings against the eSewa report | Nobody would notice a missing payment |
| 6 | Payout details checked against the verified legal name | Free text today |
| 7 | Receipts and invoices with a number, and VAT when it applies | There is only the agreement PDF |
| 8 | Two admins for large payouts and refunds | One admin can record any payout |

eSewa asks a private limited company for its incorporation certificate, PAN or VAT, memorandum and articles, a board
decision, the signatories' citizenship and a tax clearance
([eSewa requirements](https://blog.esewa.com.np/documents-required-esewa-merchant-api-integration)). The integration
follows [ePay v2](https://developer.esewa.com.np/pages/Epay-V2), which the code already uses.

## 2.3 Public launch

**Done when** the pilot has run without a serious problem and [launch-checklist.md](launch-checklist.md) has no open line.

| # | Change | Why |
| --- | --- | --- |
| 1 | Google Play listing with closed testing | A personal developer account created after 13 Nov 2023 needs 12 testers for 14 days in a row before it may publish ([Google](https://support.google.com/googleplay/android-developer/answer/14151465)). |
| 2 | Account deletion on a web page, not only in the app | Google Play requires it ([Google](https://support.google.com/googleplay/android-developer/answer/13327111)) |
| 3 | Developer verification before sharing APK files outside Play | Android is extending it worldwide from 2027 ([Android developers](https://android-developers.googleblog.com/2026/06/android-developer-verification.html)) |
| 4 | A map tile provider with an agreement | OpenStreetMap's own servers are best effort and may withdraw access ([tile policy](https://operations.osmfoundation.org/policies/tiles/)) |
| 5 | E-mail from sapati.com | Gmail limits the volume and lands in spam |
| 6 | Phone number check by SMS | Numbers are typed in and never checked |
| 7 | Public website with listings, help, terms and contact | There is only the app |
| 8 | Support inbox and answer times | The support address is only a text in the app |
| 9 | Closed pilot: one area, invited people, a few categories, low item values | Real behaviour is unknown |

## 2.4 Growth

The pilot decides the order. Current candidates:

- **Nepali language** for every screen, message and term.
- **Extend a rental** from inside a booking, with the extra payment.
- **Availability calendar**: the Owner blocks days, weekly price, minimum number of days.
- **Categories and areas set by an admin.** The three areas are fixed in the code today.
- **Search by distance** and on a map.
- **Pick-up by the Renter** as a choice next to delivery.
- **Web version for Renters**, then **iPhone**.
- **Better trust:** reply to a review, response time, repeat Renters.
- **Referral and promotion codes.**

## 3.0 Automation

- ID check by a provider, with an admin only for unclear cases.
- Automatic payouts and partial refunds through the payment partner.
- Khalti as a second online payment.
- Damage protection or insurance with a partner.
- Signature of the agreement inside the app, with a legally accepted method.
- Fraud signals: many accounts on one phone, unusual values, repeated disputes.

## Decisions only the owner can make

| Decision | Why it matters | Suggestion |
| --- | --- | --- |
| Is the code public or private? | The repository is public, so anyone sees the code and can download its workflow files | Private |
| Which licence? | MIT lets anyone, also a competitor, copy the product | Remove MIT for future versions; copies already taken keep it |
| Who owns the code? | Three people wrote it and no agreement between them is on file | A short written agreement before money is involved |
| Who runs it? | IDs, payments and disputes need people every day | Two trained admins before the pilot |
| How are deposits held? | See 2.1 | Ask the lawyer first |

## How this list is used
Work on one build or milestone at a time. Each line becomes an issue and one or more small pull requests. When a line is done, move
it to `CHANGELOG.md` and tick the matching line in the launch checklist.
