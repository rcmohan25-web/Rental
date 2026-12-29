# auth

Animated splash (the brand R draws itself on; reduced motion respected), welcome on the brand landing design, **How Rental works** (three illustrated pages), log in and sign up (brand header; optional ID step with "Do it later").

Layout
- `routes.dart`: `/splash`, `/welcome`, `/onboarding`, `/login`, `/forgot-password`, `/sign-up`, `/confirm-email`, `/sign-up/id`.
- `application/auth_providers.dart`: `authRepositoryProvider`, `AuthRefresh` (re-runs the router redirect on sign-in or sign-out) and `mobileRedirect` (the auth guard).
- `application/auth_error_messages.dart`: friendly text for auth error codes and the form validators.
- `presentation/`: the screens (`splash_screen.dart` holds the animation) and `new_password_fields.dart`, shared with **Change password**.

How the guard works: signed-out users can only open splash, welcome, onboarding, login, forgot password, sign-up and confirm e-mail. Signed-in users are moved from splash, welcome and login to `/explore`. `/sign-up` is not redirected so the optional ID step is not skipped.

The sign-up form asks for a **mobile number** (required, Nepali mobile, checked with `NepaliPhone`). It is
sent as user metadata `phone`; the database keeps it when no other account uses it. A taken number does not stop the
sign-up: the phone gate asks for another one before the first request, listing or accept.

**Codes, not links.** Every e-mail carries a six-digit code to type into the app (texts in `supabase/templates/`). The app
needs no web page or deep link, it works when the e-mail is read on another device, and mail scanners cannot use up a code.
- **Forgot password** has three steps on one screen: address, code, new password. The code signs in, so the guard leaves
  `/forgot-password` alone; saving signs every other device out. An unknown address gets the same answer as a known one.
- **Confirm e-mail** follows sign-up when the project asks for confirmation, and opens from Log in when the address was
  never confirmed.

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states.
