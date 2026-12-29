# owner_inbox

Incoming requests, accept or decline, owner terms tick right after Accept.

Layout
- `routes.dart`: `/inbox` (opened from the inbox icon on the Listings tab).
- `application/inbox_providers.dart`: `ownerBookingRepositoryProvider`, `incomingRequestsProvider` (page by page), `ownerTermsProvider`, `friendlyInboxError`.
- `presentation/owner_inbox_screen.dart`: one card per request (item, Renter first name only, dates, what the Owner earns, status). Accept runs the ID gate, then the terms sheet, then the RPC. Decline takes an optional reason.
- `presentation/accept_terms_sheet.dart`: the owner terms version snapshotted on the booking, the tick (`TermsCheckbox`) and an Accept button that stays disabled until it is ticked.

Rules enforced by the server (the screen only explains them): the tick and the version id must match the snapshot (TERMS_NOT_ACCEPTED, TERMS_VERSION_MISMATCH), the Owner needs a submitted ID (KYC_REQUIRED), and accepting declines pending requests for overlapping dates. After Accept the booking waits for the admin (or goes straight to payment when auto approve is on and both IDs are checked).
Cards from payment verified on show the next step (Hand over, Record return, Report damage) and open the `owner_handover_return` screens.
The inbox never shows a phone number or address: the list comes from `list_renter_inbox`, which returns only the Renter's first name.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
