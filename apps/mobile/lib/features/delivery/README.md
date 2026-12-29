# delivery

The Owner delivers the item to the Renter's address and collects it there.

- `AddressPickerScreen` (`/delivery/address`, `?booking=<id>` for one booking): address text, optional note and a pin
  tapped on an OpenStreetMap map (`flutter_map`). Saved with `set_my_address` or `set_booking_delivery` (until payment).
  Somebody who cannot use the map puts the pin in the middle of their area with a button; the address text says the rest.
- `RenterDeliveryCard` on the booking detail; `OwnerDeliveryCard` on the inbox and handover cards from
  `payment_verified` (the server hides the address before), with the map and "See on Google Maps" (a link, no API key).
- Tiles: `tile.openstreetmap.org` with the app id as user agent and the "OpenStreetMap contributors" attribution.
