# reviews

**Owner: Smaran** (built by Mohan in Build 0.7; Smaran reviews as CODEOWNER)

- `/reviews/:bookingId`: rate the other person of a **completed** booking with 1 to 5 stars and an optional comment (500
  characters), once; then both ratings are shown.
- `ReviewPromptCard` (Borrower booking screen, completed bookings) and the "Rate the Borrower" button in Renter earnings
  open it.
- `ItemRatingSection` on item details: average, count and the newest three Borrower comments with first names only.
- Data: `ReviewRepository` (`submit_review`, `get_booking_reviews`, `get_item_reviews`, `get_user_rating`).
