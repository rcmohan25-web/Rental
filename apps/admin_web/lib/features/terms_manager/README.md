# terms_manager

The term sets of a booking (general, renter, owner), the Peer-to-Peer terms and the privacy policy, with versions and one
active version each.
Publishing a new version archives the old one (RPC `admin_publish_terms`); history stays readable.
Shows "Prototype terms, not legal advice" and "Applies to new requests from now on".

Layout
- `routes.dart`: exposes `termsManagerRoutes`.
- `application/terms_providers.dart`: `adminTermsProvider`.
- `presentation/terms_manager_screen.dart`: audience chips, active version, publish dialog, history.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
