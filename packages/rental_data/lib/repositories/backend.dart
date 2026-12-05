import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_kyc_repository.dart';
import 'auth_repository.dart';
import 'booking_repository.dart';
import 'build11/build11_ops.dart';
import 'build12/build12_ops.dart';
import 'build13/build13_ops.dart';
import 'build14/build14_ops.dart';
import 'build15/build15_ops.dart';
import 'build17/build17_ops.dart';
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
import 'phase4/admin_ops.dart';
import 'phase4/app_ops.dart';
import 'phase5/release_ops.dart';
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
/// Build 0.7 (Mohan): the Phase 4 factories (notifications, reviews, reports, favourites, account,
/// admin overview, analytics, audit log, reports) are wired the same way.
/// Build 0.8 (Mohan): the Phase 5 factories (app status, accepted terms, admin release checks).
/// Build 1.1 (Mohan): handover item photos for both parties.
/// Build 1.2 (Mohan): device tokens and notification preferences.
/// Builds 1.3 to 1.5 (Mohan): eSewa test mode; delivery addresses and auto-accept; chat, trust and
/// admin moderation.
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

  // Phase 4 fakes that keep state for the whole app session. The ones that existing screens read
  // in the background (bell, ratings, saved heart) answer without latency, so widget tests of those
  // screens never leave a pending timer.
  static final FakeJobLog _fakeJobs = FakeJobLog();
  static final FakeNotificationRepository _fakeNotifications =
      FakeNotificationRepository(store: _bookingStore);
  static final FakeReviewRepository _fakeReviews =
      FakeReviewRepository(store: _bookingStore);
  static final FakeReportRepository _fakeReports =
      FakeReportRepository(latency: _fakeLatency);
  static final FakeFavouriteRepository _fakeFavourites =
      FakeFavouriteRepository();
  static final FakeAdminReportRepository _fakeAdminReports =
      FakeAdminReportRepository(latency: _fakeLatency);

  // Phase 5: one app status shared by the admin fake (writes) and the apps (reads).
  static final FakeAppStatusRepository _fakeAppStatus =
      FakeAppStatusRepository();
  static final FakeAdminReleaseRepository _fakeAdminRelease =
      FakeAdminReleaseRepository(appStatus: _fakeAppStatus);

  // Build 1.1: handover photos (fakes start empty).
  static final FakeHandoverPhotosRepository _fakeHandoverPhotos =
      FakeHandoverPhotosRepository();

  // Build 1.2: push settings (fakes keep them for the session).
  static final FakePushRepository _fakePush = FakePushRepository();

  // Builds 1.3 to 1.5: one fake each for the whole app session. The ones existing screens read in the
  // background (payment options, delivery card, unread chat count) answer without latency.
  static final FakeGatewayPaymentRepository _fakeGateway =
      FakeGatewayPaymentRepository(store: _bookingStore);
  static final FakeDeliveryRepository _fakeDelivery =
      FakeDeliveryRepository(store: _bookingStore);
  static final FakeAutoAcceptRepository _fakeAutoAccept =
      FakeAutoAcceptRepository(
    listingIds: () => [
      for (final i in _fakeListings.items)
        (id: i.id, title: i.title, status: i.status.wire),
    ],
    latency: _fakeLatency,
  );
  static final FakeChatRepository _fakeChat =
      FakeChatRepository(store: _bookingStore);
  static final FakeTrustRepository _fakeTrust = FakeTrustRepository();
  static final FakeAgreementRepository _fakeAgreement =
      FakeAgreementRepository(store: _bookingStore);
  static final FakeAdminModerationRepository _fakeModeration =
      FakeAdminModerationRepository(latency: _fakeLatency);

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

  // ---------------------------------------------------------------- Phase 4
  static NotificationRepository notifications() {
    final client = _client;
    return client == null
        ? _fakeNotifications
        : SupabaseNotificationRepository(client);
  }

  static ReviewRepository reviews() {
    final client = _client;
    return client == null ? _fakeReviews : SupabaseReviewRepository(client);
  }

  static ReportRepository reports() {
    final client = _client;
    return client == null ? _fakeReports : SupabaseReportRepository(client);
  }

  static FavouriteRepository favourites() {
    final client = _client;
    return client == null
        ? _fakeFavourites
        : SupabaseFavouriteRepository(client);
  }

  static AccountRepository account() {
    final client = _client;
    return client == null
        ? FakeAccountRepository(
            identity: _identity,
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseAccountRepository(client);
  }

  static AdminOverviewRepository adminOverview() {
    final client = _client;
    return client == null
        ? FakeAdminOverviewRepository(
            store: _bookingStore,
            identity: _identity,
            jobs: _fakeJobs,
            latency: _fakeLatency,
          )
        : SupabaseAdminOverviewRepository(client);
  }

  static AdminAnalyticsRepository adminAnalytics() {
    final client = _client;
    return client == null
        ? FakeAdminAnalyticsRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseAdminAnalyticsRepository(client);
  }

  static AdminAuditRepository adminAudit() {
    final client = _client;
    return client == null
        ? FakeAdminAuditRepository(latency: _fakeLatency)
        : SupabaseAdminAuditRepository(client);
  }

  static AdminReportRepository adminReports() {
    final client = _client;
    return client == null
        ? _fakeAdminReports
        : SupabaseAdminReportRepository(client);
  }

  // ---------------------------------------------------------------- Phase 5
  static AppStatusRepository appStatus() {
    final client = _client;
    return client == null
        ? _fakeAppStatus
        : SupabaseAppStatusRepository(client);
  }

  static TermsHistoryRepository termsHistory() {
    final client = _client;
    return client == null
        ? FakeTermsHistoryRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseTermsHistoryRepository(client);
  }

  static AdminReleaseRepository adminRelease() {
    final client = _client;
    return client == null
        ? _fakeAdminRelease
        : SupabaseAdminReleaseRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.1
  static HandoverPhotosRepository handoverPhotos() {
    final client = _client;
    return client == null
        ? _fakeHandoverPhotos
        : SupabaseHandoverPhotosRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.2
  static PushRepository push() {
    final client = _client;
    return client == null ? _fakePush : SupabasePushRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.3
  static GatewayPaymentRepository gatewayPayments() {
    final client = _client;
    return client == null
        ? _fakeGateway
        : SupabaseGatewayPaymentRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.4
  static DeliveryRepository delivery() {
    final client = _client;
    return client == null ? _fakeDelivery : SupabaseDeliveryRepository(client);
  }

  static AutoAcceptRepository autoAccept() {
    final client = _client;
    return client == null
        ? _fakeAutoAccept
        : SupabaseAutoAcceptRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.5
  static ChatRepository chat() {
    final client = _client;
    return client == null ? _fakeChat : SupabaseChatRepository(client);
  }

  static TrustRepository trust() {
    final client = _client;
    return client == null ? _fakeTrust : SupabaseTrustRepository(client);
  }

  static AdminModerationRepository adminModeration() {
    final client = _client;
    return client == null
        ? _fakeModeration
        : SupabaseAdminModerationRepository(client);
  }

  // ---------------------------------------------------------------- Build 1.7
  static AgreementRepository agreement() {
    final client = _client;
    return client == null
        ? _fakeAgreement
        : SupabaseAgreementRepository(client);
  }
}
