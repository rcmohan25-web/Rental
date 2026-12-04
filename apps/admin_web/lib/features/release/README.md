# release

**Owner: Mohan** (Build 0.8, Phase 5)

The **Release checks** screen (`/release`, last entry in the side navigation).

- `application/release_providers.dart`: `releaseStatusProvider` (`AdminReleaseRepository.status()`, RPC
  `admin_release_status`).
- `presentation/release_screen.dart`:
  - summary: "Ready for the demo" when no check fails (warnings allowed for the prototype);
  - the eleven checks computed by the database (settings, active terms, legal review, admins, buckets, RLS,
    `search_path` of definer functions, signed-out surface, scheduled jobs, code secret in Vault, minimum version);
  - legal review of the three active terms versions: **Record review** with a note (`admin_record_terms_review`,
    audited; the text never changes);
  - **App version and notice**: minimum app version (`1.2.3`) and the service notice (at most 280 characters), saved
    through `admin_update_setting`; apps read them through `get_app_status`.
- Test: `apps/admin_web/test/phase5_admin_test.dart`.
