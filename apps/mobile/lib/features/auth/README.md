# auth

**Owner: Mohan**

Animated splash (the brand R draws itself on; reduced motion respected), welcome on the brand landing design, **How Rental works** (three illustrated pages), log in and sign up (brand header; optional ID step with "Do it later").

Layout
- `routes.dart`: `/splash`, `/welcome`, `/onboarding`, `/login`, `/sign-up`, `/sign-up/id`.
- `application/auth_providers.dart`: `authRepositoryProvider`, `AuthRefresh` (re-runs the router redirect on sign-in or sign-out) and `mobileRedirect` (the auth guard).
- `application/auth_error_messages.dart`: friendly text for auth error codes and the form validators.
- `presentation/`: the six screens (`splash_screen.dart` holds the animation).

How the guard works: signed-out users can only open splash, welcome, onboarding, login and sign-up. Signed-in users are moved from splash, welcome and login to `/explore`. `/sign-up` is not redirected so the optional ID step is not skipped.

Build 1.1: the sign-up form asks for a **mobile number** (required, Nepali mobile, checked with `NepaliPhone`). It is
sent as user metadata `phone`; the database keeps it when no other account uses it. A taken number does not stop the
sign-up: the phone gate asks for another one before the first request, listing or accept.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
