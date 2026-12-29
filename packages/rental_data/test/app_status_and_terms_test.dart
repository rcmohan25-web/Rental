import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException, SettingKeys;
import 'package:rental_data/rental_data.dart';

/// Release models, fakes and factories.
Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  group('app versions', () {
    test('compareAppVersions orders major, minor, patch and ignores +build',
        () {
      expect(compareAppVersions('1.0.0', '1.0.0'), 0);
      expect(compareAppVersions('1.0.0+7', '1.0.0'), 0);
      expect(compareAppVersions('0.9.9', '1.0.0'), lessThan(0));
      expect(compareAppVersions('1.10.0', '1.9.3'), greaterThan(0));
      expect(compareAppVersions('1.0', '1.0.1'), lessThan(0));
      expect(compareAppVersions('2.0.0', '1.99.99'), greaterThan(0));
    });

    test('needsUpdate only when a minimum is set and the build is older', () {
      expect(AppStatus.none.needsUpdate('0.0.1'), isFalse);
      const s = AppStatus(minAppVersion: '1.1.0');
      expect(s.needsUpdate('1.0.9+4'), isTrue);
      expect(s.needsUpdate('1.1.0+1'), isFalse);
      expect(s.needsUpdate('1.2.0'), isFalse);
    });

    test('AppStatus.fromJson treats blanks as unset', () {
      expect(
        AppStatus.fromJson(
          {'min_app_version': '1.0.0', 'service_notice': '  '},
        ),
        const AppStatus(minAppVersion: '1.0.0'),
      );
      expect(
        AppStatus.fromJson({'min_app_version': null, 'service_notice': null}),
        AppStatus.none,
      );
    });
  });

  group('json', () {
    test('AcceptedTerms reads get_my_terms_acceptances rows', () {
      final a = AcceptedTerms.fromJson({
        'acceptance_id': 'a1',
        'booking_id': 'b1',
        'item_title': 'Tent',
        'start_date': '2026-12-10',
        'end_date': '2026-12-12',
        'role': 'renter',
        'accepted_at': '2026-12-04T10:00:00Z',
        'app_version': '1.0.0+1',
        'terms': {
          'id': 't1',
          'audience': 'renter',
          'title': 'renter terms',
          'version': '1',
          'content': 'Prototype terms.',
          'status': 'archived',
          'created_at': '2026-11-01T00:00:00Z',
          'published_at': '2026-11-01T00:00:00Z',
          'archived': true,
        },
      });
      expect(a.asRenter, isTrue);
      expect(a.terms.audience, TermsAudience.renter);
      expect(a.terms.body, 'Prototype terms.');
      expect(a.archived, isTrue);
      expect(a.endDate, DateTime(2026, 12, 12));
    });

    test('ReleaseStatus reads admin_release_status', () {
      final s = ReleaseStatus.fromJson({
        'generated_at': '2026-12-04T10:00:00Z',
        'checks': [
          {'key': 'rls', 'label': 'RLS', 'level': 'ok', 'detail': 'fine'},
          {'key': 'jobs', 'label': 'Jobs', 'level': 'warn', 'detail': 'x'},
          {
            'key': 'buckets',
            'label': 'Buckets',
            'level': 'fail',
            'detail': 'y',
          },
        ],
        'terms': [
          {
            'id': 't',
            'audience': 'general',
            'version': '2',
            'published_at': '2026-11-01T00:00:00Z',
            'reviewed_at': null,
          },
        ],
        'app': {'min_app_version': '1.0.0', 'service_notice': null},
      });
      expect(s.count(ReleaseLevel.ok), 1);
      expect(s.count(ReleaseLevel.warn), 1);
      expect(s.readyForDemo, isFalse);
      expect(s.terms.single.reviewed, isFalse);
      expect(s.app.minAppVersion, '1.0.0');
      expect(ReleaseLevel.fromWire('unknown'), ReleaseLevel.warn);
    });
  });

  group('fakes', () {
    test('admin release: review, version and notice rules', () async {
      final status = FakeAppStatusRepository();
      final admin = FakeAdminReleaseRepository(appStatus: status);
      final before = await admin.status();
      expect(before.readyForDemo, isTrue);
      expect(
        before.checks.firstWhere((c) => c.key == 'terms_reviewed').level,
        ReleaseLevel.warn,
      );

      await expectLater(
        admin.recordTermsReview(termsId: 'fake-terms-general', note: ' '),
        _code('NOTE_REQUIRED'),
      );
      await expectLater(
        admin.recordTermsReview(termsId: 'nope', note: 'ok'),
        _code('NOT_FOUND'),
      );
      for (final a in TermsAudience.values) {
        await admin.recordTermsReview(
          termsId: 'fake-terms-${a.wire}',
          note: 'Sapati legal, memo 12',
        );
      }
      final after = await admin.status();
      expect(after.terms.every((t) => t.reviewed), isTrue);
      expect(
        after.checks.firstWhere((c) => c.key == 'terms_reviewed').level,
        ReleaseLevel.ok,
      );

      await expectLater(admin.setMinAppVersion('1.0'), _code('INVALID_VALUE'));
      await admin.setMinAppVersion('1.2.0');
      expect((await status.status()).needsUpdate('1.1.9'), isTrue);

      await expectLater(
        admin.setServiceNotice('x' * 281),
        _code('INVALID_VALUE'),
      );
      await admin.setServiceNotice('  Payments checked 9 to 6.  ');
      expect((await status.status()).serviceNotice, 'Payments checked 9 to 6.');
      await admin.setServiceNotice('');
      expect((await status.status()).serviceNotice, isNull);
      expect((await status.status()).minAppVersion, '1.2.0');
    });

    test('terms history: the Borrower ticks at payment, the Renter at accept',
        () async {
      final store = FakeBookingStore();
      final borrower = FakeTermsHistoryRepository(
        store: store,
        currentUserId: FakeData.otherBorrowerId,
      );
      final renter = FakeTermsHistoryRepository(
        store: store,
        currentUserId: FakeData.lenderPrasantaId,
      );
      final stranger = FakeTermsHistoryRepository(store: store);

      final mine = await borrower.myAcceptedTerms();
      expect(mine, isNotEmpty);
      for (final a in mine) {
        final b = store.byId(a.bookingId);
        expect(b.borrowerId, FakeData.otherBorrowerId);
        expect(
          b.status.index,
          greaterThanOrEqualTo(BookingStatus.paymentSubmitted.index),
        );
        expect(a.role, 'borrower');
      }
      expect(
        mine.map((a) => a.terms.audience).toSet(),
        {TermsAudience.borrower},
      );
      for (var i = 1; i < mine.length; i++) {
        expect(mine[i - 1].acceptedAt.isBefore(mine[i].acceptedAt), isFalse);
      }

      final theirs = await renter.myAcceptedTerms();
      expect(theirs, isNotEmpty);
      expect(theirs.every((a) => a.asRenter), isTrue);

      expect(await stranger.myAcceptedTerms(), isEmpty);
      await expectLater(
        stranger.myAcceptedTerms(bookingId: mine.first.bookingId),
        _code('NOT_ALLOWED'),
      );
      expect(
        await borrower.myAcceptedTerms(bookingId: mine.first.bookingId),
        everyElement(
          isA<AcceptedTerms>()
              .having((a) => a.bookingId, 'booking', mine.first.bookingId),
        ),
      );
    });

    test('legal info: missing details stay null, never a placeholder', () {
      final empty = LegalInfo.fromJson(const {
        'company': {'company_name': null, 'support_phone': ''},
        'privacy': null,
      });
      expect(empty, const LegalInfo());
      expect(empty.company.hasRegistration, isFalse);

      final full = LegalInfo.fromJson(const {
        'company': {
          'company_name': 'Example Pvt. Ltd.',
          'company_registration_number': '1/2',
        },
        'privacy': {
          'version': '3',
          'content': 'Text',
          'published_at': '2026-12-29T00:00:00Z',
          'reviewed': true,
        },
      });
      expect(full.company.hasRegistration, isTrue);
      expect(full.privacy!.version, '3');
      expect(full.privacy!.reviewed, isTrue);
    });

    test('what the admin saves is what everyone reads', () async {
      final settings = FakeAdminSettingsRepository();
      final terms = FakeAdminTermsRepository();
      final legal = FakeLegalInfoRepository(settings: settings, terms: terms);
      expect((await legal.info()).company, const CompanyDetails());

      await settings.update(SettingKeys.companyName, 'Example Pvt. Ltd.');
      await terms.publish(audience: TermsAudience.privacy, body: 'Version two');
      final info = await legal.info();
      expect(info.company.name, 'Example Pvt. Ltd.');
      expect(info.privacy!.version, '2');
      expect(info.privacy!.body, 'Version two');
      expect(info.privacy!.reviewed, isFalse);
    });

    test('backend factories serve the fakes before initialize', () async {
      expect(RentalBackend.isLive, isFalse);
      expect(RentalBackend.appStatus(), isA<FakeAppStatusRepository>());
      expect(RentalBackend.termsHistory(), isA<FakeTermsHistoryRepository>());
      expect(RentalBackend.adminRelease(), isA<FakeAdminReleaseRepository>());
      // One shared status: what the admin fake writes, the app fake reads.
      await RentalBackend.adminRelease().setServiceNotice('Shared notice');
      expect(
        (await RentalBackend.appStatus().status()).serviceNotice,
        'Shared notice',
      );
      await RentalBackend.adminRelease().setServiceNotice('');
    });
  });
}
