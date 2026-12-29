import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

/// JSON parsing (shapes of the SQL RPCs) and the in-memory fakes.
Matcher _code(String code) =>
    isA<AppException>().having((e) => e.code, 'code', code);

Booking _booking(String id, BookingStatus status) {
  final seed = FakeData.seedBookings(DateTime.now()).first;
  return Booking.fromJson({
    ...seed.toJson(),
    'id': id,
    'borrower_id': FakeData.renterId,
    'status': status.wire,
  });
}

void main() {
  group('JSON from the engagement and admin RPCs', () {
    test('a notification row', () {
      final n = AppNotification.fromJson({
        'id': 'n1',
        'event': 'reminder_return_tomorrow',
        'booking_id': 'b1',
        'item_title': 'Tent',
        'created_at': '2026-12-10T08:00:00Z',
        'read_at': null,
        'role': 'renter',
      });
      expect(n.isUnread, isTrue);
      expect(n.role, NotificationRole.owner);
      expect(n.markedRead(DateTime.utc(2026, 12, 10)).isUnread, isFalse);
      expect(
        AppNotification.fromJson({
          'id': 'n2',
          'event': 'report_reviewed',
          'created_at': '2026-12-10T08:00:00Z',
        }).role,
        NotificationRole.none,
      );
    });

    test('booking reviews and item reviews', () {
      final r = BookingReviews.fromJson({
        'booking_id': 'b1',
        'can_review': false,
        'mine': {
          'rating': 5,
          'comment': 'Great',
          'created_at': '2026-12-10T08:00:00Z',
          'reviewer_role': 'borrower',
        },
        'theirs': null,
      });
      expect(r.mine!.rating, 5);
      expect(r.mine!.reviewerRole, ReviewerRole.renter);
      expect(r.theirs, isNull);

      final item = ItemReviews.fromJson({
        'average': 4.5,
        'count': 2,
        'reviews': [
          {
            'rating': 4,
            'comment': null,
            'reviewer_first_name': 'Bikash',
            'created_at': '2026-12-10T08:00:00Z',
          },
        ],
      });
      expect(item.summary.average, 4.5);
      expect(item.summary.count, 2);
      expect(item.reviews.single.reviewerFirstName, 'Bikash');
      expect(
        RatingSummary.fromJson({'average': null, 'count': 0}).average,
        isNull,
      );
      expect(RatingSummary.fromJson({'average': '4.0', 'count': '3'}).count, 3);
    });

    test('overview, analytics and audit pages', () {
      final o = AdminOverview.fromJson({
        'counts': {'kyc_pending': 2, 'payouts_due_amount': '9450'},
        'jobs': [
          {
            'job': 'send_reminders',
            'started_at': '2026-12-10T08:00:00Z',
            'finished_at': '2026-12-10T08:00:01Z',
            'changed': 3,
            'error': null,
          },
        ],
        'scheduler': 'pg_cron',
        'generated_at': '2026-12-10T08:00:02Z',
      });
      expect(o.count('kyc_pending'), 2);
      expect(o.count('payouts_due_amount'), 9450);
      expect(o.count('missing'), 0);
      expect(o.scheduled, isTrue);
      expect(o.jobs.single.changed, 3);

      final a = AnalyticsReport.fromJson({
        'days': 7,
        'from': '2026-12-04',
        'to': '2026-12-10',
        'totals': {
          'requests': 5,
          'commission': 1050,
          'conversion_percent': 40.0,
        },
        'daily': [
          {
            'day': '2026-12-10',
            'requests': 2,
            'paid': 1,
            'rental_value': 10500,
          },
        ],
        'status_counts': {'completed': 1},
        'by_category': [
          {'category': 'camera', 'bookings': 2, 'rental_value': 10500},
        ],
        'by_area': [
          {'area': 'lalitpur', 'bookings': 2},
        ],
        'people': {'new_users': 1, 'average_rating': 4.5},
      });
      expect(a.total('requests'), 5);
      expect(a.conversionPercent, 40.0);
      expect(a.daily.single.day, DateTime(2026, 12, 10));
      expect(a.byArea['lalitpur'], 2);
      expect(a.averageRating, 4.5);
      expect(a.people.containsKey('average_rating'), isFalse);

      final page = AuditPage.fromJson({
        'entries': [
          {
            'id': 7,
            'created_at': '2026-12-10T08:00:00Z',
            'action': 'run_jobs',
            'target_id': 'scheduled_jobs',
            'actor_name': 'Admin',
            'after_value': {'send_reminders': 2},
          },
        ],
        'actions': ['run_jobs'],
      });
      expect(page.entries.single.id, 7);
      expect(page.actions, ['run_jobs']);
    });
  });

  group('fakes', () {
    test('notifications: one per booking of the user, mark read', () async {
      final store = FakeBookingStore()..ensureSeeded(DateTime.now());
      final repo = FakeNotificationRepository(store: store);
      final all = await repo.list();
      expect(all.items, isNotEmpty);
      final unread = await repo.unreadCount();
      expect(unread, all.items.length);
      expect(await repo.markRead(ids: [all.items.first.id]), 1);
      expect(await repo.unreadCount(), unread - 1);
      expect(await repo.markRead(), unread - 1);
      expect(await repo.unreadCount(), 0);
      expect(await repo.watchUnreadCount().first, 0);
    });

    test('reviews: only completed bookings, once each', () async {
      final store = FakeBookingStore()
        ..ensureSeeded(
          DateTime.now(),
          seed: [
            _booking('done', BookingStatus.completed),
            _booking('open', BookingStatus.handedOver),
          ],
        );
      final repo = FakeReviewRepository(store: store);
      expect((await repo.bookingReviews('done')).canReview, isTrue);
      await expectLater(
        repo.submit(bookingId: 'open', rating: 5),
        throwsA(_code('INVALID_STATE')),
      );
      await expectLater(
        repo.submit(bookingId: 'done', rating: 6),
        throwsA(_code('INVALID_VALUE')),
      );
      await repo.submit(bookingId: 'done', rating: 4, comment: '  Fine  ');
      final after = await repo.bookingReviews('done');
      expect(after.canReview, isFalse);
      expect(after.mine!.comment, 'Fine');
      await expectLater(
        repo.submit(bookingId: 'done', rating: 4),
        throwsA(_code('ALREADY_REVIEWED')),
      );
    });

    test('reports: reason rules, own listing and duplicates refused', () async {
      final repo = FakeReportRepository();
      final item = FakeData.items.first;
      await expectLater(
        repo.reportItem(itemId: item.id, reason: ' '),
        throwsA(_code('REASON_REQUIRED')),
      );
      await expectLater(
        repo.reportItem(itemId: item.id, reason: 'bad'),
        throwsA(_code('INVALID_VALUE')),
      );
      await repo.reportItem(itemId: item.id, reason: 'Copied photos');
      await expectLater(
        repo.reportItem(itemId: item.id, reason: 'Copied photos again'),
        throwsA(_code('ALREADY_REPORTED')),
      );
      await expectLater(
        repo.reportUser(userId: FakeData.renterId, reason: 'Myself here'),
        throwsA(_code('NOT_ALLOWED')),
      );
      await expectLater(
        repo.reportUser(
          userId: FakeIdentityStore.adminId,
          reason: 'Rude admin',
        ),
        throwsA(_code('CANNOT_TARGET_ADMIN')),
      );
    });

    test('favourites toggle', () async {
      final repo = FakeFavouriteRepository();
      final id =
          FakeData.items.firstWhere((i) => i.status == ItemStatus.active).id;
      expect(await repo.toggle(id), isTrue);
      expect(await repo.myFavouriteIds(), {id});
      expect((await repo.myFavourites()).single.id, id);
      expect(await repo.toggle(id), isFalse);
      expect(await repo.myFavourites(), isEmpty);
      await expectLater(
        repo.toggle('missing'),
        throwsA(_code('ITEM_UNAVAILABLE')),
      );
    });

    test('account deletion is refused while a booking is in progress',
        () async {
      final identity = FakeIdentityStore(
        accounts: [
          FakeAccount(
            id: 'u1',
            email: 'u1@example.test',
            password: 'longenough',
            fullName: 'User One',
          ),
        ],
        currentUserId: 'u1',
      );
      final busy = FakeBookingStore()
        ..ensureSeeded(
          DateTime.now(),
          seed: [_booking('b', BookingStatus.handedOver)],
        );
      await expectLater(
        FakeAccountRepository(identity: identity, store: busy)
            .deleteMyAccount(),
        throwsA(_code('ACTIVE_BOOKINGS_EXIST')),
      );
      final free = FakeBookingStore()
        ..ensureSeeded(
          DateTime.now(),
          seed: [_booking('c', BookingStatus.completed)],
        );
      await FakeAccountRepository(identity: identity, store: free)
          .deleteMyAccount();
      expect(identity.currentUserId, isNull);
      expect(identity.accounts, isEmpty);
    });

    test('admin reports: note required, pause only for actioned item reports',
        () async {
      final repo = FakeAdminReportRepository();
      final open = await repo.list();
      expect(open.items, hasLength(2));
      final itemReport = open.items.firstWhere((r) => r.isItemReport);
      final userReport = open.items.firstWhere((r) => !r.isItemReport);
      await expectLater(
        repo.resolve(
          reportId: itemReport.id,
          outcome: ReportStatus.actioned,
          note: ' ',
        ),
        throwsA(_code('NOTE_REQUIRED')),
      );
      await expectLater(
        repo.resolve(
          reportId: userReport.id,
          outcome: ReportStatus.actioned,
          note: 'Checked',
          pauseItem: true,
        ),
        throwsA(_code('INVALID_VALUE')),
      );
      await repo.resolve(
        reportId: itemReport.id,
        outcome: ReportStatus.actioned,
        note: 'Photos copied',
        pauseItem: true,
      );
      expect((await repo.list()).items.single.id, userReport.id);
      expect(
        (await repo.list(status: ReportStatus.actioned))
            .items
            .single
            .itemStatus,
        'paused',
      );
      await expectLater(
        repo.resolve(
          reportId: itemReport.id,
          outcome: ReportStatus.dismissed,
          note: 'again',
        ),
        throwsA(_code('INVALID_STATE')),
      );
    });

    test('overview runs the checks; analytics have one row per day', () async {
      final store = FakeBookingStore();
      final overview = FakeAdminOverviewRepository(store: store);
      expect((await overview.overview()).jobs, isEmpty);
      final run = await overview.runJobsNow();
      expect(run.keys, containsAll(['expire_requests', 'send_reminders']));
      expect((await overview.overview()).jobs, hasLength(4));

      final report =
          await FakeAdminAnalyticsRepository(store: store).analytics(days: 7);
      expect(report.days, 7);
      expect(report.daily, hasLength(7));
      expect(
        (await FakeAdminAnalyticsRepository(store: store).analytics(days: 1))
            .days,
        7,
      );
    });

    test('audit fake filters by action', () async {
      final repo = FakeAdminAuditRepository();
      final all = await repo.list();
      expect(all.entries.length, greaterThan(3));
      final one = await repo.list(action: 'run_jobs');
      expect(one.entries.every((e) => e.action == 'run_jobs'), isTrue);
      expect(all.actions, contains('resolve_report'));
    });
  });
}
