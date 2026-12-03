import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_kyc_repository.dart';
import 'auth_repository.dart';
import 'booking_repository.dart';
import 'fake/fakes.dart';
import 'item_repository.dart';
import 'kyc_repository.dart';
import 'listing_repository.dart';
import 'phase2/admin_ops.dart';
import 'phase2/borrower_ops.dart';
import 'phase2/renter_ops.dart';
import 'phase3/admin_ops.dart';
import 'phase3/borrower_ops.dart';
import 'phase3/renter_ops.dart';
import 'profile_repository.dart';
import 'settings_repository.dart';
import 'supabase/supabase_repositories.dart';

/// The one seam between the apps and the data layer. Apps never import
/// Supabase: they call these factories (from a Riverpod provider) and get the
/// Supabase repositories after [initialize], or the in-memory fakes before it
/// (no keys: the app still runs offline).
///
/// Owner: Srijan. Build 0.5: every Phase 2 factory is wired to Supabase when live, fakes otherwise.
/// Build 0.6: every Phase 3 factory is wired to Supabase when live (Srijan's zip), fakes otherwise.
abstract final class RentalBackend {
  static const Duration _fakeLatency = Duration(milliseconds: 300);
  static final FakeIdentityStore _identity = FakeIdentityStore();
  static final FakeListingRepository _fakeListings = FakeListingRepository(
    latency: _fakeLatency,
  );

  /// One shared in-memory booking "database" for every fake of Phase 2.
  static final FakeBookingStore _bookingStore = FakeBookingStore();
  static final FakeAdminSettingsRepository _fakeAdminSettings =
      FakeAdminSettingsRepository(latency: _fakeLatency);
  static final FakeAdminTermsRepository _fakeAdminTerms =
      FakeAdminTermsRepository(latency: _fakeLatency);

  static SupabaseClient? _client;

  /// True when the Supabase repositories are in use.
  static bool get isLive => _client != null;

  /// Call once from main() when the build has SUPABASE_URL and the anon key.
  /// Only the anon (publishable) key is ever used in the apps.
  static Future<void> initialize({
    required String url,
    required String anonKey,
  }) async {
    await Supabase.initialize(url: url, publishableKey: anonKey);
    _client = Supabase.instance.client;
  }

  static AuthRepository auth() {
    final client = _client;
    return client == null
        ? FakeAuthRepository(store: _identity, latency: _fakeLatency)
        : SupabaseAuthRepository(client);
  }

  static ProfileRepository profiles() {
    final client = _client;
    return client == null
        ? FakeProfileRepository(store: _identity, latency: _fakeLatency)
        : SupabaseProfileRepository(client);
  }

  static KycRepository kyc() {
    final client = _client;
    return client == null
        ? FakeKycRepository(store: _identity, latency: _fakeLatency)
        : SupabaseKycRepository(client);
  }

  static AdminKycRepository adminKyc() {
    final client = _client;
    return client == null
        ? FakeAdminKycRepository(store: _identity, latency: _fakeLatency)
        : SupabaseAdminKycRepository(client);
  }

  static ItemRepository items() {
    final client = _client;
    return client == null
        ? FakeItemRepository(latency: _fakeLatency)
        : SupabaseItemRepository(client);
  }

  static SettingsRepository settings() {
    final client = _client;
    return client == null
        ? FakeSettingsRepository(latency: _fakeLatency)
        : SupabaseSettingsRepository(client);
  }

  static ListingRepository listings() {
    final client = _client;
    return client == null ? _fakeListings : SupabaseListingRepository(client);
  }

  // ---------------------------------------------------------------- Phase 2
  static BookingRepository bookings() {
    final client = _client;
    return client == null
        ? FakeBookingRepository(
            items: items(),
            settings: settings(),
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseBookingRepository(client);
  }

  static BorrowerPaymentRepository borrowerPayments() {
    final client = _client;
    return client == null
        ? FakeBorrowerPaymentRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseBorrowerPaymentRepository(client);
  }

  static RenterBookingRepository renterBookings() {
    final client = _client;
    return client == null
        ? FakeRenterBookingRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseRenterBookingRepository(client);
  }

  static AdminOrderRepository adminOrders() {
    final client = _client;
    return client == null
        ? FakeAdminOrderRepository(store: _bookingStore, latency: _fakeLatency)
        : SupabaseAdminOrderRepository(client);
  }

  static AdminPaymentRepository adminPayments() {
    final client = _client;
    return client == null
        ? FakeAdminPaymentRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseAdminPaymentRepository(client);
  }

  static AdminSettingsRepository adminSettings() {
    final client = _client;
    return client == null
        ? _fakeAdminSettings
        : SupabaseAdminSettingsRepository(client);
  }

  static AdminTermsRepository adminTerms() {
    final client = _client;
    return client == null
        ? _fakeAdminTerms
        : SupabaseAdminTermsRepository(client);
  }

  // ---------------------------------------------------------------- Phase 3
  static AdminCaseRepository adminCases() {
    final client = _client;
    return client == null
        ? FakeAdminCaseRepository(store: _bookingStore, latency: _fakeLatency)
        : SupabaseAdminCaseRepository(client);
  }

  static AdminLedgerRepository adminLedger() {
    final client = _client;
    return client == null
        ? FakeAdminLedgerRepository(store: _bookingStore, latency: _fakeLatency)
        : SupabaseAdminLedgerRepository(client);
  }

  static AdminUserRepository adminUsers() {
    final client = _client;
    return client == null
        ? FakeAdminUserRepository(identity: _identity, latency: _fakeLatency)
        : SupabaseAdminUserRepository(client);
  }

  static BorrowerHandoverRepository borrowerHandover() {
    final client = _client;
    return client == null
        ? FakeBorrowerHandoverRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseBorrowerHandoverRepository(client);
  }

  static RenterHandoverRepository renterHandover() {
    final client = _client;
    return client == null
        ? FakeRenterHandoverRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseRenterHandoverRepository(client);
  }
}
