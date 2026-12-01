# terms_manager

**Owner: Mohan**

Three term sets (general, borrower, renter) with versions and one active version each.
Publishing a new version archives the old one (RPC `admin_publish_terms`); history stays readable.
Shows "Prototype terms, not legal advice" and "Applies to new requests from now on".

Layout
- `routes.dart`: exposes `termsManagerRoutes`.
- `application/terms_providers.dart`: `adminTermsProvider`.
- `presentation/terms_manager_screen.dart`: audience chips, active version, publish dialog, history.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
