# settings

**Owner: Mohan**

Commission rate, deposit rate, minimum security deposit and the other app_settings keys.
Shows: Applies to new requests from now on.

Layout
- `routes.dart`: exposes `settingsRoutes`.
- `application/settings_values.dart`: `settingSpecs` (label, help, kind per key), `parseSettingInput`
  (percent typed, fraction stored) and `formatSettingValue`. Pure Dart, unit tested.
- `application/settings_providers.dart`: `adminSettingsProvider`.
- `presentation/settings_screen.dart`: one card per setting with its own Save (RPC `admin_update_setting`).
  The server rejects a minimum deposit above the minimum declared value (shown as a clear message).

Rules: use repository interfaces from `rental_data` (fakes first), no direct Supabase calls from screens,
handle loading, empty and error states, edit only this folder (open an issue for anything else).
