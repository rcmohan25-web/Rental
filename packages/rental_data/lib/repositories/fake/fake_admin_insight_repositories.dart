import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../../models/models.dart';
import '../admin_insight_repositories.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';
import 'fake_identity_store.dart';

Never _fail(String code) => throw AppException(code, code: code);

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// The job log of the fakes, shared by the overview and the audit fakes.
class FakeJobLog {
  final List<JobRun> runs = [];

  static const List<String> jobs = [
    'escalation_due',
    'expire_requests',
    'flag_overdue',
    'send_reminders',
  ];
}

/// Overview counts computed from the shared fake stores. "Run checks now" logs four runs that change
/// nothing (the fakes have no clock-driven jobs).
class FakeAdminOverviewRepository implements AdminOverviewRepository {
  FakeAdminOverviewRepository({
    FakeBookingStore? store,
    FakeIdentityStore? identity,
    FakeJobLog? jobs,
    this.openReports = 2,
    this.latency = Duration.zero,
  })  : store = store ?? FakeBookingStore(),
        identity = identity ?? FakeIdentityStore(),
        jobLog = jobs ?? FakeJobLog() {
    final now = DateTime.now();
    this.store
      ..ensureSeeded(now)
      ..ensureAdminDemo(now)
      ..ensureCaseDemo(now);
  }

  final FakeBookingStore store;
  final FakeIdentityStore identity;
  final FakeJobLog jobLog;

  /// Open reports shown on the overview (the fake reports live in [FakeAdminReportRepository]).
  int openReports;
  final Duration latency;

  int _status(BookingStatus s) =>
      store.bookings.where((b) => b.status == s).length;

  @override
  Future<AdminOverview> overview() async {
    await Future<void>.delayed(latency);
    final due = store.ledger.where((e) => e.status == 'due');
    final latest = <String, JobRun>{};
    for (final run in jobLog.runs) {
      final seen = latest[run.job];
      if (seen == null || run.startedAt.isAfter(seen.startedAt)) {
        latest[run.job] = run;
      }
    }
    return AdminOverview(
      counts: {
        'kyc_pending':
            identity.accounts.where((a) => a.kyc == KycStatus.pending).length,
        'orders_to_approve': _status(BookingStatus.ownerAccepted),
        'payments_to_verify': _status(BookingStatus.paymentSubmitted),
        'handovers_waiting': _status(BookingStatus.paymentVerified),
        'returned_to_settle': _status(BookingStatus.returned),
        'open_disputes': _status(BookingStatus.disputed),
        'overdue': store.overdue.length,
        'escalation_due': 0,
        'codes_locked':
            store.codeStates.values.where((c) => c.lockedAt != null).length,
        'payouts_due': due.length,
        'payouts_due_amount': due.fold<int>(0, (sum, e) => sum + e.amount),
        'open_reports': openReports,
        'users_total':
            identity.accounts.where((a) => a.role == UserRole.user).length + 4,
        'users_suspended': 0,
        'listings_active':
            FakeData.items.where((i) => i.status == ItemStatus.active).length,
      },
      jobs: [
        for (final job in FakeJobLog.jobs)
          if (latest[job] != null) latest[job]!,
      ],
      scheduler: 'manual',
      generatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<Map<String, int>> runJobsNow() async {
    await Future<void>.delayed(latency);
    final now = DateTime.now().toUtc();
    for (final job in FakeJobLog.jobs) {
      jobLog.runs.add(
        JobRun(job: job, startedAt: now, finishedAt: now, changed: 0),
      );
    }
    return {for (final job in FakeJobLog.jobs) job: 0};
  }
}

/// Analytics computed from the bookings of the shared [FakeBookingStore].
class FakeAdminAnalyticsRepository implements AdminAnalyticsRepository {
  FakeAdminAnalyticsRepository({
    FakeBookingStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    final now = DateTime.now();
    this.store
      ..ensureSeeded(now)
      ..ensureAdminDemo(now)
      ..ensureCaseDemo(now);
  }

  final FakeBookingStore store;
  final Duration latency;

  static const Set<BookingStatus> _paid = {
    BookingStatus.paymentVerified,
    BookingStatus.handedOver,
    BookingStatus.returned,
    BookingStatus.completed,
    BookingStatus.disputed,
  };

  @override
  Future<AnalyticsReport> analytics({int days = 30}) async {
    await Future<void>.delayed(latency);
    final span = days.clamp(7, 365);
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day);
    final from = to.subtract(Duration(days: span - 1));
    final inWindow = store.bookings
        .where((b) => !b.createdAt.toLocal().isBefore(from))
        .toList();
    final paid = inWindow.where((b) => _paid.contains(b.status)).toList();
    final daily = <Map<String, dynamic>>[];
    for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
      bool same(Booking b) {
        final c = b.createdAt.toLocal();
        return c.year == d.year && c.month == d.month && c.day == d.day;
      }

      daily.add({
        'day': _day(d),
        'requests': inWindow.where(same).length,
        'paid': paid.where(same).length,
        'rental_value':
            paid.where(same).fold<int>(0, (sum, b) => sum + b.rentalFee),
      });
    }
    final status = <String, int>{};
    for (final b in store.bookings) {
      status[b.status.wire] = (status[b.status.wire] ?? 0) + 1;
    }
    final categories = <String, (int, int)>{};
    final areas = <String, int>{};
    for (final b in inWindow) {
      final item = FakeData.items.where((i) => i.id == b.itemId);
      final category = item.isEmpty ? 'other' : item.first.category;
      final (n, value) = categories[category] ?? (0, 0);
      categories[category] = (n + 1, value + b.rentalFee);
      final area =
          item.isEmpty ? null : Area.fromText(item.first.pickupArea)?.wire;
      areas[area ?? 'other'] = (areas[area ?? 'other'] ?? 0) + 1;
    }
    final completed =
        inWindow.where((b) => b.status == BookingStatus.completed).toList();
    return AnalyticsReport.fromJson({
      'days': span,
      'from': _day(from),
      'to': _day(to),
      'totals': {
        'requests': inWindow.length,
        'paid_bookings': paid.length,
        'completed': completed.length,
        'rental_value': paid.fold<int>(0, (sum, b) => sum + b.rentalFee),
        'commission':
            completed.fold<int>(0, (sum, b) => sum + b.commissionAmount),
        'deductions': 0,
        'paid_out': store.ledger
            .where((e) => e.status == 'paid' && e.reference != 'NOTHING_DUE')
            .fold<int>(0, (sum, e) => sum + e.amount),
        'conversion_percent': inWindow.isEmpty
            ? null
            : (1000 * paid.length / inWindow.length).round() / 10,
      },
      'daily': daily,
      'status_counts': status,
      'by_category': [
        for (final e in categories.entries)
          {
            'category': e.key,
            'bookings': e.value.$1,
            'rental_value': e.value.$2,
          },
      ],
      'by_area': [
        for (final e in areas.entries) {'area': e.key, 'bookings': e.value},
      ],
      'people': {
        'new_users': 3,
        'verified_users': 4,
        'active_listings':
            FakeData.items.where((i) => i.status == ItemStatus.active).length,
        'average_rating': 4.5,
      },
    });
  }
}

/// Demo audit log (fake data only).
class FakeAdminAuditRepository implements AdminAuditRepository {
  FakeAdminAuditRepository({this.latency = Duration.zero});

  final Duration latency;

  static final List<AuditEntry> _demo = () {
    final now = DateTime.now().toUtc();
    AuditEntry e(
      int id,
      int hoursAgo,
      String action,
      String target,
      Object? before,
      Object? after,
    ) =>
        AuditEntry(
          id: id,
          createdAt: now.subtract(Duration(hours: hoursAgo)),
          action: action,
          targetId: target,
          actorId: FakeIdentityStore.adminId,
          actorName: 'Sapati Admin',
          actorRole: 'admin',
          before: before,
          after: after,
        );
    return [
      e(
        8,
        1,
        'run_jobs',
        'scheduled_jobs',
        null,
        {'expire_requests': 0, 'flag_overdue': 0, 'send_reminders': 2},
      ),
      e(7, 3, 'resolve_report', 'report-1', {
        'status': 'open',
      }, {
        'status': 'actioned',
        'note': 'Photos replaced',
        'item_paused': true,
      }),
      e(
        6,
        6,
        'mark_ledger_paid',
        'ledger-1',
        {'status': 'due'},
        {'status': 'paid', 'reference': 'ESW-48211', 'amount': 9450},
      ),
      e(
        5,
        9,
        'settle_booking',
        'booking-1',
        {'status': 'returned'},
        {'status': 'completed'},
      ),
      e(
        4,
        26,
        'verify_payment',
        'booking-1',
        {'status': 'payment_submitted'},
        {'status': 'payment_verified'},
      ),
      e(3, 30, 'update_setting', 'commission_rate', 0.1, 0.1),
      e(
        2,
        50,
        'review_kyc',
        'user-renter-1',
        {'kyc_status': 'pending'},
        {'kyc_status': 'verified'},
      ),
      e(1, 72, 'publish_terms', 'borrower', null, {'version': 1}),
    ];
  }();

  @override
  Future<AuditPage> list({
    String? action,
    int limit = 100,
    int? beforeId,
  }) async {
    await Future<void>.delayed(latency);
    final rows = _demo
        .where((e) => action == null || e.action == action)
        .where((e) => beforeId == null || e.id < beforeId)
        .take(limit.clamp(1, 200))
        .toList();
    final actions = {for (final e in _demo) e.action}.toList()..sort();
    return AuditPage(entries: rows, actions: actions);
  }
}

/// Two demo reports (one listing, one person) with the same rules as `admin_resolve_report`.
class FakeAdminReportRepository implements AdminReportRepository {
  FakeAdminReportRepository({this.latency = Duration.zero}) {
    final now = DateTime.now().toUtc();
    final item = FakeData.items.first;
    _rows.addAll([
      AdminReportRow(
        id: 'report-demo-1',
        createdAt: now.subtract(const Duration(hours: 5)),
        reason: 'The photos look copied from an online shop.',
        status: ReportStatus.open,
        reporterId: FakeData.otherRenterId,
        reporterName: 'Bikash Thapa',
        itemId: item.id,
        itemTitle: item.title,
        itemStatus: item.status.wire,
        targetUserId: item.ownerId,
        targetUserName: item.ownerFirstName ?? 'Owner',
        targetUserStatus: 'active',
      ),
      AdminReportRow(
        id: 'report-demo-2',
        createdAt: now.subtract(const Duration(days: 1)),
        reason: 'Asked me to pay him directly instead of through Sapati.',
        status: ReportStatus.open,
        reporterId: FakeData.renterId,
        reporterName: 'Demo Renter',
        targetUserId: FakeData.ownerAayushId,
        targetUserName: 'Aayush Karki',
        targetUserStatus: 'active',
      ),
    ]);
  }

  final Duration latency;
  final List<AdminReportRow> _rows = [];

  @override
  Future<ListPage<AdminReportRow>> list({
    ReportStatus? status = ReportStatus.open,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    final rows =
        _rows.where((r) => status == null || r.status == status).toList()
          ..sort(
            (a, b) => status == ReportStatus.open
                ? a.createdAt.compareTo(b.createdAt)
                : b.createdAt.compareTo(a.createdAt),
          );
    return ListPage.part(rows, after, limit);
  }

  @override
  Future<void> resolve({
    required String reportId,
    required ReportStatus outcome,
    required String note,
    bool pauseItem = false,
  }) async {
    await Future<void>.delayed(latency);
    if (outcome == ReportStatus.open) _fail('INVALID_VALUE');
    if (note.trim().isEmpty) _fail('NOTE_REQUIRED');
    final index = _rows.indexWhere((r) => r.id == reportId);
    if (index < 0 || _rows[index].status != ReportStatus.open) {
      _fail('INVALID_STATE');
    }
    final r = _rows[index];
    if (pauseItem && (!r.isItemReport || outcome != ReportStatus.actioned)) {
      _fail('INVALID_VALUE');
    }
    _rows[index] = AdminReportRow(
      id: r.id,
      createdAt: r.createdAt,
      reason: r.reason,
      status: outcome,
      reporterId: r.reporterId,
      reporterName: r.reporterName,
      itemId: r.itemId,
      itemTitle: r.itemTitle,
      itemStatus: pauseItem ? 'paused' : r.itemStatus,
      itemDeleted: r.itemDeleted,
      targetUserId: r.targetUserId,
      targetUserName: r.targetUserName,
      targetUserStatus: r.targetUserStatus,
      resolutionNote: note.trim(),
      resolvedAt: DateTime.now().toUtc(),
      resolverName: 'Sapati Admin',
    );
  }
}
