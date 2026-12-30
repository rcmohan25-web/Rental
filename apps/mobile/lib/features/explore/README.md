# explore

Item list from `public_items` (keyset pages), category chips, search, price and area filters, sort, notification bell.

Search finds listings whose title has every word, in any order. When nothing is found and the word names a category
(`categoryFor`), the empty screen offers that category. **Clear search and filters** also empties the search field.

Layout
- `routes.dart`: exposes `exploreRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `presentation/`: the Explore screen.
- `application/catalog_providers.dart`: items, settings and bookings from `RentalBackend` (Supabase with keys, fakes without).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
