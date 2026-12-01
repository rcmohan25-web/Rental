/// The admin-edited settings (table `app_settings`, RPC `admin_update_setting`).
/// Values are the raw JSON: rates are fractions (0.1), amounts whole numbers, one boolean.
/// A change applies only to bookings created afterwards.
abstract class AdminSettingsRepository {
  /// Every stored key with its value. Keys that were never set are missing.
  Future<Map<String, Object?>> getAll();

  /// INVALID_KEY or INVALID_VALUE when the server refuses the value.
  Future<void> update(String key, Object value);
}
