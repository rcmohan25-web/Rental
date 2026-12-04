# payments

**Owner: Mohan**

Verify proof of payment or reject with reason. Verifying creates the Borrower's handover code.

Layout
- `routes.dart`: exposes `paymentsRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `application/payments_providers.dart`: Riverpod providers.
- `presentation/payments_screen.dart`: proof image (signed URL), expected amount, amount received, verify or reject with a reason.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
Errors are shown through `adminErrorText` (shell/application/admin_error_messages.dart).
