# legal

Who runs Rental, how to reach support, and the privacy policy. Both screens also work before sign-in.

Layout
- `routes.dart`: `/help` (Help and contact) and `/privacy`.
- `application/legal_providers.dart`: `legalInfoProvider` (`LegalInfoRepository`, RPC `get_legal_info`).
- `presentation/help_screen.dart`: support e-mail and phone, complaints (`complaints/`, signed in only), company details. Without a connection it still shows the
  default support address.
- `presentation/privacy_screen.dart`: the published policy, labelled as a draft until its legal review is recorded. Without
  a published policy it shows a short summary and says so.
- `presentation/legal_links.dart`: the two links under the sign-up and log-in forms.

An admin fills in the company details under **Settings > Company details** and publishes the policy under **Terms > Privacy
policy** in the admin panel. The app never shows a placeholder as if it were a real detail.
