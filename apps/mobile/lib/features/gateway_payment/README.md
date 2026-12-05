# gateway_payment (Build 1.3)

eSewa ePay v2 in **TEST MODE** (no real money). Owner: Smaran (built by Mohan).

- `EsewaCheckoutScreen` (`/pay/esewa/:id`): amount from the booking snapshot, borrower terms tick, "Continue to
  eSewa" opens eSewa's page in a web view (a local HTML form posts the signed fields). The web view stops at the success
  or failure URL and asks the server to verify (Edge Function `esewa`, which asks eSewa's status API). Only the
  server's answer verifies the booking. "Check payment status" verifies the newest open attempt again.
- The payment screen shows a "Pay with eSewa" card when `gateway_payments` is on; instant bookings show only that card.
- Offline (fakes) there is no eSewa page: the attempt verifies at once.
