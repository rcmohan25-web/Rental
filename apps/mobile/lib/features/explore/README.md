# explore

**Owner: Smaran**

Item list from `public_items` (keyset pages), category chips, search, price and area filters, sort, notification bell.

Layout
- `routes.dart`: exposes `exploreRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `presentation/`: the Explore screen.
- `application/catalog_providers.dart`: items, settings and bookings from `RentalBackend` (Supabase with keys, fakes without).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
