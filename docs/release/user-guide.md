# User guide

How each role uses Rental 1.0.0. Screenshots for the report: take them on the demo project with the demo accounts
(never real people). Words in **bold** are the buttons and screens in the app.

## Everyone

1. **Create account** with e-mail and password, then upload your ID and a face photo (or **Do it later**). You cannot
   request or list until an ID is submitted; payment instructions appear only after Sapati has checked both IDs.
2. **Profile**: name, phone, area (Kathmandu, Lalitpur or Bhaktapur), ID status, **Saved listings**,
   **Notifications**, **Terms you accepted**, **About Rental**, **Sign out**, **Delete my account**.
3. Your phone number and exact pickup address are shared only with the other person of a booking, and only after
   Sapati has verified the payment.

## Borrower

1. **Explore**: search, category chips, filter by price and area, sort. Open a listing to see photos, condition, the
   daily price and the refundable deposit, ratings, and the dates already taken.
2. Pick dates: the cost breakdown shows rental fee, deposit and the total you pay Sapati. **Send request**.
3. **My bookings** shows the next step on every booking. When the Renter accepts and Sapati approves: **Pay now**.
4. Payment ("Manual payment (prototype)"): read the borrower terms and tick the box, scan Sapati's eSewa, Khalti or
   bank QR, pay the exact total, enter the reference, upload the screenshot. Sapati checks it; if it is rejected you
   see why and can send it again.
5. After verification: **Show handover code** and the Renter's phone and pickup address. At pickup the Renter checks
   your original ID, photographs it and you, and types the code you read out.
6. **Confirm receipt** (or report a problem with a note). Return the item on time; a late return costs a late fee
   taken from the deposit.
7. After Sapati settles, the deposit refund appears as due, then as paid with Sapati's reference. Rate the Renter once.

## Renter

1. **Listings** > add a listing: 1 to 5 photos, title, category, condition, declared value (sets the deposit), daily
   price, pickup area and exact address (hidden until payment is verified), rules. Pause or delete it later.
2. **Requests inbox**: **Accept** opens the renter terms; tick to accept (overlapping requests are declined
   automatically) or **Decline** with an optional reason.
3. After Sapati verifies the payment: **Hand over the item**. Compare the Borrower's original ID with the verified name,
   photograph the item (1 to 5), the Borrower's face and the original ID, complete the checklist, type the Borrower's
   six-digit code. Five wrong codes lock it until Sapati resets it.
4. When the item comes back: **Record the return** with photos, "No issues" or a note; **Report damage** with photos
   and the amount if needed.
5. **Earnings**: on hold, due and paid (with Sapati's reference). Your earning is the rental fee minus Sapati's
   commission; you pay no fee. Rate the Borrower once.

## Sapati admin (Rental Admin in Chrome)

| Screen | Use |
| --- | --- |
| Overview | Counts that need work, platform size, scheduled checks and **Run checks now** |
| ID verification queue | Compare the ID and face photo, verify or reject with a reason |
| Orders | Approve or decline accepted requests (when auto-approval is off or an ID was pending) |
| Payment verification | Compare the amount with the booking, verify or reject with a reason |
| Settlement and ledger | Settle returned bookings, record payouts and refunds with a reference and screenshot |
| Disputes | Locked codes (reset), overdue items, damage and concerns: compare pickup and return photos, decide with a note, escalate |
| Users | Search, suspend with a reason, reactivate |
| Reports | Decide reports, pause a reported listing |
| Terms manager | Publish a new version per audience (applies to new requests only) |
| Platform settings | Commission, deposit rate and minimum, late fee, grace, expiry, legal period, retention, auto-approval (new requests only) |
| Analytics, Audit log | Activity charts; every admin change with before and after |
| Release checks | Go-live checklist, legal review of the terms, minimum app version, service notice |
