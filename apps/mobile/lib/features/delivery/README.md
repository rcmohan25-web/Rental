# delivery (Build 1.4)

The Renter delivers the item to the Borrower's address and collects it there. Owner: Smaran (Borrower side) and Srijan
(Renter side), built by Mohan.

- `AddressPickerScreen` (`/delivery/address`, `?booking=<id>` for one booking): address text, optional note and a pin
  tapped on an OpenStreetMap map (`flutter_map`). Saved with `set_my_address` or `set_booking_delivery` (until payment).
- `BorrowerDeliveryCard` on the booking detail; `RenterDeliveryCard` on the inbox and handover cards from
  `payment_verified` (the server hides the address before), with the map and "See on Google Maps" (a link, no API key).
- Tiles: `tile.openstreetmap.org` with the app id as user agent and the "OpenStreetMap contributors" attribution.
