import 'package:supabase_flutter/supabase_flutter.dart';

import 'fake/fakes.dart';
import 'repositories.dart';
import 'supabase/supabase_repositories.dart';

/// The one seam between the apps and the data layer. Apps never import
/// Supabase: they call these factories (from a Riverpod provider) and get the
/// Supabase repositories after [initialize], or the in-memory fakes before it
/// (no keys: the app still runs offline).
abstract final class RentalBackend {
  static const Duration _fakeLatency = Duration(milliseconds: 300);
  static final FakeIdentityStore _identity = FakeIdentityStore();
  static final FakeListingRepository _fakeListings = FakeListingRepository(
    latency: _fakeLatency,
    prohibited: _fakeProhibited,
  );

  /// One shared in-memory booking "database" for every fake.
  static final FakeBookingStore _bookingStore = FakeBookingStore();
  static final FakeAdminSettingsRepository _fakeAdminSettings =
      FakeAdminSettingsRepository(latency: _fakeLatency);
  static final FakeProhibitedItemsRepository _fakeProhibited =
      FakeProhibitedItemsRepository(
    settings: _fakeAdminSettings,
    latency: _fakeLatency,
  );
  static final FakeAdminTermsRepository _fakeAdminTerms =
      FakeAdminTermsRepository(latency: _fakeLatency);

  static final FakeMarketplaceRepository _fakeMarketplace =
      FakeMarketplaceRepository(store: _bookingStore, terms: _fakeAdminTerms);

  // Fakes that keep state for the whole app session. The ones that existing screens read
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
  static final FakeComplaintStore _fakeComplaints = FakeComplaintStore();
  static final FakeAdminReportRepository _fakeAdminReports =
      FakeAdminReportRepository(latency: _fakeLatency);

  // One app status shared by the admin fake (writes) and the apps (reads).
  static final FakeAppStatusRepository _fakeAppStatus =
      FakeAppStatusRepository();
  static final FakeAdminReleaseRepository _fakeAdminRelease =
      FakeAdminReleaseRepository(appStatus: _fakeAppStatus);

  // Handover photos (fakes start empty).
  static final FakeHandoverPhotosRepository _fakeHandoverPhotos =
      FakeHandoverPhotosRepository();

  // Push settings (fakes keep them for the session).
  static final FakePushRepository _fakePush = FakePushRepository();

  // One fake each for the whole app session. The ones existing screens read in the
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
  static final FakeConversationRepository _fakeConversations =
      FakeConversationRepository(
    items: items(),
    store: _bookingStore,
    terms: _fakeAdminTerms,
  );
  static final FakeTrustRepository _fakeTrust = FakeTrustRepository();
  static final FakeAgreementRepository _fakeAgreement =
      FakeAgreementRepository(store: _bookingStore);
  static final FakeAdminModerationRepository _fakeModeration =
      FakeAdminModerationRepository(latency: _fakeLatency);

  static final FakeTwoStepRepository _fakeTwoStep =
      FakeTwoStepRepository(latency: _fakeLatency);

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

  /// The second sign-in step of an admin.
  static TwoStepRepository twoStep() {
    final client = _client;
    return client == null ? _fakeTwoStep : SupabaseTwoStepRepository(client);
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

  // Bookings and payments.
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

  static RenterPaymentRepository renterPayments() {
    final client = _client;
    return client == null
        ? FakeRenterPaymentRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseRenterPaymentRepository(client);
  }

  static OwnerBookingRepository ownerBookings() {
    final client = _client;
    return client == null
        ? FakeOwnerBookingRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseOwnerBookingRepository(client);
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

  // Handover, return, settlement and users.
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

  static RenterHandoverRepository renterHandover() {
    final client = _client;
    return client == null
        ? FakeRenterHandoverRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseRenterHandoverRepository(client);
  }

  static OwnerHandoverRepository ownerHandover() {
    final client = _client;
    return client == null
        ? FakeOwnerHandoverRepository(
            store: _bookingStore,
            latency: _fakeLatency,
          )
        : SupabaseOwnerHandoverRepository(client);
  }

  // Notifications, reviews, safety, account and admin insight.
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

  // App status, accepted terms and release checks.
  static AppStatusRepository appStatus() {
    final client = _client;
    return client == null
        ? _fakeAppStatus
        : SupabaseAppStatusRepository(client);
  }

  // The marketplace mode: Managed Rental or Peer-to-Peer.
  static MarketplaceRepository marketplace() {
    final client = _client;
    return client == null
        ? _fakeMarketplace
        : SupabaseMarketplaceRepository(client);
  }

  static ProhibitedItemsRepository prohibitedItems() {
    final client = _client;
    return client == null
        ? _fakeProhibited
        : SupabaseProhibitedItemsRepository(client);
  }

  // Complaints to Sapati.
  static ComplaintRepository complaints() {
    final client = _client;
    return client == null
        ? FakeComplaintRepository(store: _fakeComplaints, latency: _fakeLatency)
        : SupabaseComplaintRepository(client);
  }

  static AdminComplaintRepository adminComplaints() {
    final client = _client;
    return client == null
        ? FakeAdminComplaintRepository(
            store: _fakeComplaints,
            latency: _fakeLatency,
          )
        : SupabaseAdminComplaintRepository(client);
  }

  static LegalInfoRepository legalInfo() {
    final client = _client;
    return client == null
        ? FakeLegalInfoRepository(
            settings: _fakeAdminSettings,
            terms: _fakeAdminTerms,
          )
        : SupabaseLegalInfoRepository(client);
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

  static HandoverPhotosRepository handoverPhotos() {
    final client = _client;
    return client == null
        ? _fakeHandoverPhotos
        : SupabaseHandoverPhotosRepository(client);
  }

  static PushRepository push() {
    final client = _client;
    return client == null ? _fakePush : SupabasePushRepository(client);
  }

  // Online payment, delivery and instant booking.
  static GatewayPaymentRepository gatewayPayments() {
    final client = _client;
    return client == null
        ? _fakeGateway
        : SupabaseGatewayPaymentRepository(client);
  }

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

  // Chat, trust and moderation.
  static ChatRepository chat() {
    final client = _client;
    return client == null ? _fakeChat : SupabaseChatRepository(client);
  }

  static ConversationRepository conversations() {
    final client = _client;
    return client == null
        ? _fakeConversations
        : SupabaseConversationRepository(client);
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

  // Rental agreement.
  static AgreementRepository agreement() {
    final client = _client;
    return client == null
        ? _fakeAgreement
        : SupabaseAgreementRepository(client);
  }
}
