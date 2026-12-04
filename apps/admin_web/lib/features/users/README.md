# users

**Owner: Mohan** (Build 0.6, Phase 3)

All accounts: name, phone, area, ID status, account status, open bookings, joined date.

Layout
- `routes.dart`: `/users`.
- `application/users_providers.dart`: `adminUsersProvider(search)` (`admin_list_users`).
- `presentation/users_screen.dart`: search by name or phone, **Suspend** and **Reactivate** with a reason (`admin_set_user_status`, audited). Admin accounts have no actions (`CANNOT_TARGET_ADMIN`).

A suspended user cannot request, accept, pay or publish; bookings already in progress continue. Deleted accounts (self-service deletion) show as "Deleted user" with status deleted and have no actions.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
