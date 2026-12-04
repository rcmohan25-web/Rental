# orders

**Owner: Mohan**

Order queue and approval when auto_approve_orders is off. Filters by status; approve or decline with a reason.

Layout
- `routes.dart`: exposes `ordersRoutes`, aggregated by the app router. Keep all paths of this feature here.
- `application/orders_providers.dart`: Riverpod providers.
- `presentation/orders_screen.dart`: the screen: status filters, both ID statuses per order, approve (only when both IDs are verified) or decline with a reason.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
Errors are shown through `adminErrorText` (shell/application/admin_error_messages.dart).
