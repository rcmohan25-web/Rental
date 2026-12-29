import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../marketplace_repository.dart';
import 'fake_admin_terms_repository.dart';
import 'fake_booking_store.dart';

/// In-memory marketplace mode with the rules of admin_set_marketplace_mode. The mode itself lives in
/// the booking store, so that new fake requests are checked against it.
class FakeMarketplaceRepository implements MarketplaceRepository {
  FakeMarketplaceRepository({
    FakeBookingStore? store,
    FakeAdminTermsRepository? terms,
    this.canChange = true,
    this.latency = Duration.zero,
  })  : store = store ?? FakeBookingStore(),
        terms = terms ?? FakeAdminTermsRepository();

  final FakeBookingStore store;
  final FakeAdminTermsRepository terms;

  /// False: an admin without the permission.
  final bool canChange;
  final Duration latency;
  final List<MarketplaceSwitch> _history = [];

  @override
  Future<MarketplaceConfig> config() async {
    await Future<void>.delayed(latency);
    return store.marketplace;
  }

  @override
  Future<MarketplaceAdminConfig> adminConfig() async {
    await Future<void>.delayed(latency);
    return MarketplaceAdminConfig(
      config: store.marketplace,
      updatedAt: _history.firstOrNull?.at ?? DateTime.utc(2026, 12, 29),
      updatedByName: _history.firstOrNull?.byName,
      canChange: canChange,
      peerTermsPublished: _peerTermsPublished,
      openManagedBookings:
          store.bookings.where((b) => !b.status.isFinished).length,
      history: List.unmodifiable(_history),
    );
  }

  bool get _peerTermsPublished =>
      terms.active(TermsAudience.peerToPeer) != null;

  @override
  Future<MarketplaceConfig> setMode({
    required MarketplaceMode mode,
    required int expectedVersion,
    required String reason,
  }) async {
    await Future<void>.delayed(latency);
    final now = store.marketplace;
    final text = reason.trim();
    if (!canChange) _fail('PERMISSION_REQUIRED');
    if (text.length > 500) _fail('INVALID_VALUE');
    if (text.isEmpty) _fail('REASON_REQUIRED');
    if (expectedVersion != now.version) _fail('STALE_VERSION');
    if (mode == now.mode) _fail('INVALID_STATE');
    if (mode == MarketplaceMode.peerToPeer && !_peerTermsPublished) {
      _fail('TERMS_UNAVAILABLE');
    }
    final next = MarketplaceConfig(mode: mode, version: now.version + 1);
    store.marketplace = next;
    _history.insert(
      0,
      MarketplaceSwitch(
        at: DateTime.now().toUtc(),
        byName: 'Sapati Admin',
        from: now.mode,
        to: mode,
        version: next.version,
        reason: text,
      ),
    );
    return next;
  }

  Never _fail(String code) => throw AppException(code, code: code);
}
