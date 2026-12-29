# ADR-003: Every booking and conversation stores its mode

**Status:** Proposed, 29 Dec 2026 · **Approver:** Mohan Rokaya

## Context
A booking lives for weeks. The mode can change in that time, and the booking must finish under its own rules.

## Decision
- `bookings` and `conversations` get `marketplace_mode` (`managed_rental` or `peer_to_peer`, never empty) and
  `marketplace_config_version`.
- The server writes both when the row is created. A trigger refuses every later change.
- Bookings that exist today become `managed_rental` with version 1, which is what they were.
- Functions that act on an existing booking or conversation never read the current mode.

## Alternatives
- *Work the mode out from the switch history:* fragile, and a wrong clock would change the rules of a booking.

## Consequences
- After a switch to Peer-to-Peer, requests that were waiting can still be accepted, paid, handed over and settled. Admin
  pages for payments and disputes stay in use until the last managed booking is closed.
- After a switch back, open conversations stay usable, but no new one can start.
