# Honesty rules

The product never claims something it does not do. These rules apply to the apps, the store page, support answers and
documents. When a milestone of `docs/roadmap.md` changes a fact (for example live payments), change the rule, the texts in
`honesty_texts.dart` and the terms together.

1. QR payments are manual (eSewa, Khalti or bank transfer, paid to the Sapati account by scanning a static QR) and say "Manual payment (prototype)". eSewa online payment runs in **test mode** and every eSewa screen says "Test mode: no real money". No escrow or insurance.
2. Payouts and refunds are recorded, not executed. An admin pays outside the app and records the reference.
3. Identity checks are manual. "Verified" means checked by an admin. No automated face matching or liveness detection is claimed.
4. Legal action is an offline process. The app records evidence, deadlines and case status only.
5. Terms and Conditions are templates, marked "prototype, not legal advice", and are reviewed by Sapati's legal team before real use.
   The privacy policy says "Draft wording. No lawyer has approved this policy yet." until an admin records its legal review.
   Company details that are not filled in are left out, never replaced by an example.
6. Ticking a box is a recorded acceptance, not a certified e-signature.
7. Demo data is fake or consented. Never put real strangers' IDs or faces in screenshots.
8. The identity-misuse clause is a template. Name no specific law or penalty until Sapati's legal team confirms it.
9. In Peer-to-Peer the listing and every conversation say that Sapati does not handle money, deposits, delivery or insurance
   there, and that messages are not filtered (`HonestyTexts.peerToPeer`).

Ready-made texts: `packages/rental_core/lib/constants/honesty_texts.dart`.

The About screen (Profile > About Rental) lists rules 1 to 6 in the app; the accepted-terms PDF carries
"Prototype terms, not legal advice" and "Ticking this box records your acceptance. It is not a certified electronic
signature." on its first page. Recording a legal review in the admin panel does not remove the prototype label.

The map pin is "not a verified address" (`HonestyTexts.mapPinApproximate`); chat says contact details
are hidden until payment (`chatMasking`); badges say what "ID verified" means (`badgesMeaning`); the delivery fee goes to
the Owner in full (`deliveryFeeToOwner`).
