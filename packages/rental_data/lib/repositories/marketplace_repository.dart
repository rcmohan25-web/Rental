import '../models/models.dart';

/// The marketplace mode (RPCs `get_marketplace_config`, `admin_get_marketplace_config`,
/// `admin_set_marketplace_mode`; docs/api-contract.md section 5.12).
abstract class MarketplaceRepository {
  /// The mode for new requests. Needs a signed-in user.
  Future<MarketplaceConfig> config();

  /// Admin only: NOT_ADMIN.
  Future<MarketplaceAdminConfig> adminConfig();

  /// Switches the mode for new requests. [expectedVersion] is the version on the admin's screen.
  /// Errors: NOT_ADMIN, PERMISSION_REQUIRED, INVALID_VALUE, REASON_REQUIRED, STALE_VERSION (someone
  /// else switched first: read again), INVALID_STATE (already active), TERMS_UNAVAILABLE.
  Future<MarketplaceConfig> setMode({
    required MarketplaceMode mode,
    required int expectedVersion,
    required String reason,
  });
}
