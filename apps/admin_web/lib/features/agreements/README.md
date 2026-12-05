# agreements (admin, Build 1.7)

Rental agreements page (`/agreements`, `?booking=<id>` opens one directly). An admin pastes a booking id, sees the
frozen agreement (`get_rental_agreement`), prints the PDF with signature lines for both parties
(`buildAgreementPdf` in rental_data, `printing`) and checks a printed copy's fingerprint
(`verify_rental_agreement`). Opening an agreement as an admin is audited (`print_agreement`).

States: idle, loading (button spinner), error (`AGREEMENT_NOT_READY` and others as text), data.
Owner: Mohan.
