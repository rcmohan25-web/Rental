# renter_handover_return

**Owner: Srijan** (built by Mohan in Build 0.6)

Handover with evidence and the Borrower's six-digit code, return with photos, damage report.

Layout
- `routes.dart`: `/handover` (list), `/handover/:id` (hand over), `/handover/:id/return`, `/handover/:id/damage`.
- `application/handover_providers.dart`: `renterHandoverRepositoryProvider`, `handoverBookingsProvider` (payment verified to disputed), `handoverBookingProvider(id)`, `handoverCheckProvider(id)`, `friendlyHandoverError`.
- `presentation/renter_handover_return_screen.dart`: one card per booking with its next step; `HandoverBookingCard`.
- `presentation/handover_screen.dart`: 1 check the Borrower (verified full name, "ID checked by Sapati", ID-misuse warning), 2 photos (item 1 to 5, Borrower face, original ID; camera only for face and ID), 3 checklist (every line), 4 code. The button stays disabled until everything is there. A wrong code shows the tries left; five lock it (only an admin can reset).
- `presentation/return_screen.dart`: photos, "No issues" or "There is an issue" with a note, then an offer to report damage.
- `presentation/damage_screen.dart`: description, amount, photos; explains that only the deposit can be used.
- `presentation/widgets/evidence_picker.dart`: takes photos with `imageSelectorProvider` (compressed, location removed) and **uploads each one at once**, so a wrong code never needs new uploads.

Rules enforced by the server: evidence before the code, a wrong code is counted and kept, five lock it, photos must be the Renter's own uploads in `handover/<renter>/<booking>/`, an issue needs a note, one open damage report per booking. Evidence is private: only Sapati admins see the face and ID photos. From Build 1.1 the item photos recorded at pickup and return are also shown to both parties (on the handover list here and in the Borrower's booking detail).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
