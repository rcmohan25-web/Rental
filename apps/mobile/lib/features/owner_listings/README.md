# owner_listings

Add, edit, pause and delete listings (1 to 5 photos, declared value, rules, pickup area).

Layout
- `routes.dart`: `/listings` (Listings tab), `/listings/new`, `/listings/:id/edit`.
- `application/listing_providers.dart`: `listingRepositoryProvider`, `myItemsProvider`.
- `application/listing_error_messages.dart`: friendly text for contract error codes, `parseNpr`.
- `presentation/owner_listings_screen.dart`: the Owner's items with status chips, Pause, Publish, Edit, Delete, the Add listing button, and named shortcuts to Requests, Handovers, Earnings and Auto-accept (Messages instead of Auto-accept in Peer-to-Peer).
- `presentation/listing_form_screen.dart`: the form. A new listing has three steps (the item, price, place and rules); editing shows everything on one page. Leaving with unsaved changes asks first. In Peer-to-Peer it asks for an asking price and leaves out the delivery fee. "Publish" saves as active, "Save as draft" as draft. The exact address is private.
- `presentation/prohibited_items_screen.dart`: `/listings/prohibited`, what cannot be listed.

Prohibited items: before publishing, the form checks the title against the list and names the word. The database checks it
again (`PROHIBITED_ITEM`), also when the list could not be loaded. Drafts are not checked.

ID gate: Add listing and Publish call `ensureIdSubmitted` (`shared/id_gate.dart`). The database also enforces it (`KYC_REQUIRED`).
Saving order (in `SupabaseListingRepository`): upload photos, save a draft, save the private address, then publish. A failure in the middle leaves a draft, never a public listing without an address.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
