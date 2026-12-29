import 'package:rental_core/rental_core.dart' show AppException, HonestyTexts;

import '../../models/models.dart';
import '../release_repositories.dart';
import 'fake_admin_settings_repository.dart';
import 'fake_admin_terms_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

// Fakes. Same rules as the SQL in 20261217010000_phase5_release.sql.

Never _fail(String code) => throw AppException(code, code: code);

final RegExp _version = RegExp(r'^\d{1,3}\.\d{1,3}\.\d{1,3}$');

/// Mutable app status shared by the fake admin repository (writes) and the apps (reads).
class FakeAppStatusRepository implements AppStatusRepository {
  FakeAppStatusRepository({
    this.current = const AppStatus(minAppVersion: '1.0.0'),
  });

  AppStatus current;

  @override
  Future<AppStatus> status() async => current;
}

/// Reads what the fake admin panel saved, like the database does. No review is
/// ever recorded here, so the policy stays labelled as a draft.
class FakeLegalInfoRepository implements LegalInfoRepository {
  FakeLegalInfoRepository({
    FakeAdminSettingsRepository? settings,
    FakeAdminTermsRepository? terms,
  })  : settings = settings ?? FakeAdminSettingsRepository(),
        terms = terms ?? FakeAdminTermsRepository();

  final FakeAdminSettingsRepository settings;
  final FakeAdminTermsRepository terms;

  @override
  Future<LegalInfo> info() async {
    final policy = terms.active(TermsAudience.privacy);
    return LegalInfo(
      company: CompanyDetails.fromJson(settings.values),
      privacy: policy == null
          ? null
          : PrivacyPolicy(
              version: policy.version,
              body: policy.body,
              publishedAt: policy.publishedAt ?? policy.createdAt,
              reviewed: false,
            ),
    );
  }
}

/// Builds the accepted terms from the shared fake bookings: the Owner ticked when the booking reached
/// renter_accepted, the Renter when the payment proof was sent.
class FakeTermsHistoryRepository implements TermsHistoryRepository {
  FakeTermsHistoryRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.renterId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  static const Set<BookingStatus> _ownerTicked = {
    BookingStatus.ownerAccepted,
    BookingStatus.awaitingPayment,
    BookingStatus.paymentSubmitted,
    BookingStatus.paymentVerified,
    BookingStatus.handedOver,
    BookingStatus.returned,
    BookingStatus.completed,
    BookingStatus.disputed,
  };

  static const Set<BookingStatus> _renterTicked = {
    BookingStatus.paymentSubmitted,
    BookingStatus.paymentVerified,
    BookingStatus.handedOver,
    BookingStatus.returned,
    BookingStatus.completed,
    BookingStatus.disputed,
  };

  static String _clause(TermsAudience audience) => switch (audience) {
        TermsAudience.owner =>
          'You describe the item honestly and hand it over '
              'only against the handover code.',
        TermsAudience.renter =>
          'You return the item on time and in the condition you received it.',
        TermsAudience.general =>
          'Sapati operates the Rental platform. Payments '
              'are manual and verified by an admin.',
        TermsAudience.privacy => HonestyTexts.privacySummary,
        TermsAudience.peerToPeer =>
          'Owner and Renter arrange everything themselves. Sapati takes no '
              'payment and holds no deposit.',
      };

  /// The fake text of one audience (the same wording the other fakes show at the tick).
  static TermsDocument termsFor(TermsAudience audience) => TermsDocument(
        id: 'fake-terms-${audience.wire}',
        title: '${audience.wire} terms',
        version: '1',
        body: '${HonestyTexts.termsTemplate}\n\n${_clause(audience)}\n\n'
            '${HonestyTexts.idMisuseWarning}',
        status: TermsStatus.published,
        audience: audience,
        createdAt: DateTime.utc(2026, 11, 1),
        publishedAt: DateTime.utc(2026, 11, 1),
      );

  @override
  Future<List<AcceptedTerms>> myAcceptedTerms({String? bookingId}) async {
    await Future<void>.delayed(latency);
    if (bookingId != null) {
      final b = store.byId(bookingId);
      if (b.renterId != currentUserId && b.ownerId != currentUserId) {
        _fail('NOT_ALLOWED');
      }
    }
    final out = <AcceptedTerms>[];
    for (final b in store.bookings) {
      if (bookingId != null && b.id != bookingId) continue;
      final asOwner =
          b.ownerId == currentUserId && _ownerTicked.contains(b.status);
      final asRenter =
          b.renterId == currentUserId && _renterTicked.contains(b.status);
      if (!asOwner && !asRenter) continue;
      final role = asOwner ? 'renter' : 'borrower';
      final at = b.createdAt.add(Duration(hours: asOwner ? 2 : 6));
      // Like the database: one row per tick, for the role's own terms.
      final audience = asOwner ? TermsAudience.owner : TermsAudience.renter;
      out.add(
        AcceptedTerms(
          acceptanceId: 'acc-${b.id}-${audience.wire}',
          bookingId: b.id,
          itemTitle: store.itemTitle(b.itemId),
          startDate: b.startDate,
          endDate: b.endDate,
          role: role,
          acceptedAt: at,
          appVersion: '1.0.0+1',
          terms: termsFor(audience),
          archived: false,
        ),
      );
    }
    out.sort((a, b) => b.acceptedAt.compareTo(a.acceptedAt));
    return out;
  }
}

/// Go-live checklist with the typical prototype state: everything set, terms not yet reviewed by
/// Sapati legal, no pg_cron and no Vault (as on a local machine).
class FakeAdminReleaseRepository implements AdminReleaseRepository {
  FakeAdminReleaseRepository({
    FakeAppStatusRepository? appStatus,
    this.latency = Duration.zero,
  }) : appStatus = appStatus ?? FakeAppStatusRepository();

  final FakeAppStatusRepository appStatus;
  final Duration latency;
  final Map<TermsAudience, (DateTime, String)> _reviews = {};

  @override
  Future<ReleaseStatus> status() async {
    await Future<void>.delayed(latency);
    final unreviewed = [
      for (final a in TermsAudience.values)
        if (!_reviews.containsKey(a)) a.wire,
    ];
    final min = appStatus.current.minAppVersion;
    return ReleaseStatus(
      generatedAt: DateTime.now().toUtc(),
      checks: [
        const ReleaseCheck(
          key: 'settings',
          label: 'Platform settings complete',
          level: ReleaseLevel.ok,
          detail: 'All 10 settings are set.',
        ),
        const ReleaseCheck(
          key: 'terms_active',
          label: 'Active terms for all three audiences',
          level: ReleaseLevel.ok,
          detail: 'General, renter and owner terms are published.',
        ),
        ReleaseCheck(
          key: 'terms_reviewed',
          label: 'Terms reviewed by Sapati legal',
          level: unreviewed.isEmpty ? ReleaseLevel.ok : ReleaseLevel.warn,
          detail: unreviewed.isEmpty
              ? 'Every active version has a recorded review.'
              : 'Not reviewed yet: ${unreviewed.join(', ')}. '
                  'Fine for the prototype; required before real users.',
        ),
        const ReleaseCheck(
          key: 'privacy_policy',
          label: 'Privacy policy published',
          level: ReleaseLevel.ok,
          detail: 'Shown at sign-up and in Profile. '
              'The line above says whether it was reviewed.',
        ),
        const ReleaseCheck(
          key: 'company_details',
          label: 'Company details shown to users',
          level: ReleaseLevel.warn,
          detail: 'Not filled in: company name, company registration number. '
              'Required before real users.',
        ),
        const ReleaseCheck(
          key: 'prohibited_items',
          label: 'Prohibited items list',
          level: ReleaseLevel.warn,
          detail: '2 group(s) switched on. The list is a draft: approve it in '
              'Settings after a legal check.',
        ),
        const ReleaseCheck(
          key: 'marketplace_mode',
          label: 'Marketplace mode',
          level: ReleaseLevel.ok,
          detail: 'Managed Rental is active (version 1). '
              '1 admin(s) may switch it.',
        ),
        ReleaseCheck(
          key: 'peer_terms',
          label: 'Peer-to-Peer terms',
          level: _reviews.containsKey(TermsAudience.peerToPeer)
              ? ReleaseLevel.ok
              : ReleaseLevel.warn,
          detail: _reviews.containsKey(TermsAudience.peerToPeer)
              ? 'Published and reviewed.'
              : 'Published, but no review is recorded.',
        ),
        const ReleaseCheck(
          key: 'admins',
          label: 'Admin accounts',
          level: ReleaseLevel.ok,
          detail: '1 active admin account(s). The plan expects one or two.',
        ),
        const ReleaseCheck(
          key: 'admin_two_step',
          label: 'Two-step sign-in for admins',
          level: ReleaseLevel.warn,
          detail: 'Not required yet: turn it on in Settings. '
              'Every admin has set it up.',
        ),
        const ReleaseCheck(
          key: 'buckets',
          label: 'Storage buckets',
          level: ReleaseLevel.ok,
          detail:
              'Item photos are public; ID, handover and payment proof buckets are private.',
        ),
        const ReleaseCheck(
          key: 'rls',
          label: 'Row level security on every table',
          level: ReleaseLevel.ok,
          detail: 'Enabled on every table in public.',
        ),
        const ReleaseCheck(
          key: 'definer_path',
          label: 'Security-definer functions pin search_path',
          level: ReleaseLevel.ok,
          detail: 'Every security-definer function has a fixed search_path.',
        ),
        const ReleaseCheck(
          key: 'anon_surface',
          label: 'Signed-out access is minimal',
          level: ReleaseLevel.ok,
          detail:
              'Signed-out users can call only item_is_public, get_app_status and get_legal_info.',
        ),
        const ReleaseCheck(
          key: 'jobs',
          label: 'Scheduled jobs',
          level: ReleaseLevel.warn,
          detail:
              'pg_cron is not available here: use "Run checks now". No successful run yet.',
        ),
        const ReleaseCheck(
          key: 'code_secret',
          label: 'Handover code secret in Vault',
          level: ReleaseLevel.warn,
          detail:
              'Vault not available: the secret is in a private table (no client access).',
        ),
        ReleaseCheck(
          key: 'app_version',
          label: 'Minimum app version',
          level: min == null ? ReleaseLevel.warn : ReleaseLevel.ok,
          detail: min == null
              ? 'Not set: old app versions are never asked to update.'
              : 'Apps older than $min are asked to update.',
        ),
      ],
      terms: [
        for (final a in TermsAudience.values)
          ReleaseTerms(
            id: 'fake-terms-${a.wire}',
            audience: a,
            version: '1',
            publishedAt: DateTime.utc(2026, 11, 1),
            reviewedAt: _reviews[a]?.$1,
            reviewNote: _reviews[a]?.$2,
            reviewedByName: _reviews.containsKey(a) ? 'Sapati Admin' : null,
          ),
      ],
      app: appStatus.current,
    );
  }

  @override
  Future<void> recordTermsReview({
    required String termsId,
    required String note,
  }) async {
    await Future<void>.delayed(latency);
    final text = note.trim();
    if (text.isEmpty) _fail('NOTE_REQUIRED');
    if (text.length > 500) _fail('INVALID_VALUE');
    final matches =
        TermsAudience.values.where((a) => 'fake-terms-${a.wire}' == termsId);
    if (matches.isEmpty) _fail('NOT_FOUND');
    _reviews[matches.first] = (DateTime.now().toUtc(), text);
  }

  @override
  Future<void> setMinAppVersion(String version) async {
    await Future<void>.delayed(latency);
    final v = version.trim();
    if (!_version.hasMatch(v)) _fail('INVALID_VALUE');
    appStatus.current = AppStatus(
      minAppVersion: v,
      serviceNotice: appStatus.current.serviceNotice,
    );
  }

  @override
  Future<void> setServiceNotice(String notice) async {
    await Future<void>.delayed(latency);
    final n = notice.trim();
    if (n.length > 280) _fail('INVALID_VALUE');
    appStatus.current = AppStatus(
      minAppVersion: appStatus.current.minAppVersion,
      serviceNotice: n.isEmpty ? null : n,
    );
  }
}
