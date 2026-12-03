import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import 'ledger_kind.dart';

int _int(Object? value) => nprOrNull(value) ?? 0;

double? _double(Object? value) => value is num
    ? value.toDouble()
    : value is String
        ? double.tryParse(value)
        : null;

Map<String, dynamic> _map(Object? value) =>
    value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

List<Map<String, dynamic>> _rows(Object? value) => [
      for (final row in (value is List ? value : const []))
        Map<String, dynamic>.from(row as Map),
    ];

// ------------------------------------------------------------------ overview

/// The last run of one scheduled job (`rental_private.job_runs`).
class JobRun extends Equatable {
  const JobRun({
    required this.job,
    required this.startedAt,
    this.finishedAt,
    this.changed,
    this.error,
  });

  factory JobRun.fromJson(Map<String, dynamic> json) => JobRun(
        job: json['job'] as String,
        startedAt: parseTimestamp(json['started_at']),
        finishedAt: parseTimestampOrNull(json['finished_at']),
        changed: nprOrNull(json['changed']),
        error: json['error'] as String?,
      );

  final String job;
  final DateTime startedAt;
  final DateTime? finishedAt;

  /// Rows changed or notifications sent. Null while running or after an error.
  final int? changed;
  final String? error;

  bool get failed => error != null;

  @override
  List<Object?> get props => [job, startedAt, finishedAt, changed, error];
}

/// Counts for the admin overview (`admin_overview`).
class AdminOverview extends Equatable {
  const AdminOverview({
    required this.counts,
    required this.jobs,
    required this.scheduler,
    required this.generatedAt,
  });

  factory AdminOverview.fromJson(Map<String, dynamic> json) {
    final raw = _map(json['counts']);
    return AdminOverview(
      counts: {for (final e in raw.entries) e.key: _int(e.value)},
      jobs: [for (final row in _rows(json['jobs'])) JobRun.fromJson(row)],
      scheduler: (json['scheduler'] as String?) ?? 'manual',
      generatedAt:
          parseTimestampOrNull(json['generated_at']) ?? DateTime.now().toUtc(),
    );
  }

  /// Keys: kyc_pending, orders_to_approve, payments_to_verify, handovers_waiting, returned_to_settle,
  /// open_disputes, overdue, escalation_due, codes_locked, payouts_due, payouts_due_amount,
  /// open_reports, users_total, users_suspended, listings_active.
  final Map<String, int> counts;
  final List<JobRun> jobs;

  /// `pg_cron` when the jobs run on their own, `manual` when only "Run checks now" runs them.
  final String scheduler;
  final DateTime generatedAt;

  int count(String key) => counts[key] ?? 0;

  bool get scheduled => scheduler == 'pg_cron';

  @override
  List<Object?> get props => [counts, jobs, scheduler, generatedAt];
}

/// Admin overview and the "Run checks now" button (RPCs `admin_overview`, `admin_run_jobs`).
/// Owner: Mohan (Build 0.7).
abstract class AdminOverviewRepository {
  Future<AdminOverview> overview();

  /// Runs every scheduled job now. Returns rows changed per job (-1 = the job failed, see its log).
  Future<Map<String, int>> runJobsNow();
}

// ------------------------------------------------------------------ analytics

class DailyPoint extends Equatable {
  const DailyPoint({
    required this.day,
    required this.requests,
    required this.paid,
    required this.rentalValue,
  });

  factory DailyPoint.fromJson(Map<String, dynamic> json) => DailyPoint(
        day: parseDate(json['day']),
        requests: _int(json['requests']),
        paid: _int(json['paid']),
        rentalValue: _int(json['rental_value']),
      );

  final DateTime day;
  final int requests;
  final int paid;
  final int rentalValue;

  @override
  List<Object?> get props => [day, requests, paid, rentalValue];
}

class CategoryPoint extends Equatable {
  const CategoryPoint({
    required this.category,
    required this.bookings,
    required this.rentalValue,
  });

  factory CategoryPoint.fromJson(Map<String, dynamic> json) => CategoryPoint(
        category: (json['category'] as String?) ?? 'other',
        bookings: _int(json['bookings']),
        rentalValue: _int(json['rental_value']),
      );

  final String category;
  final int bookings;
  final int rentalValue;

  @override
  List<Object?> get props => [category, bookings, rentalValue];
}

/// `admin_analytics(p_days)`. Money is whole NPR. Every number comes from the database; nothing is
/// estimated in the app.
class AnalyticsReport extends Equatable {
  const AnalyticsReport({
    required this.days,
    required this.from,
    required this.to,
    required this.totals,
    required this.daily,
    required this.statusCounts,
    required this.byCategory,
    required this.byArea,
    required this.people,
    this.conversionPercent,
    this.averageRating,
  });

  factory AnalyticsReport.fromJson(Map<String, dynamic> json) {
    final totals = _map(json['totals']);
    final people = _map(json['people']);
    return AnalyticsReport(
      days: _int(json['days']),
      from: parseDate(json['from']),
      to: parseDate(json['to']),
      totals: {
        for (final e in totals.entries)
          if (e.key != 'conversion_percent') e.key: _int(e.value),
      },
      conversionPercent: _double(totals['conversion_percent']),
      daily: [for (final row in _rows(json['daily'])) DailyPoint.fromJson(row)],
      statusCounts: {
        for (final e in _map(json['status_counts']).entries)
          e.key: _int(e.value),
      },
      byCategory: [
        for (final row in _rows(json['by_category']))
          CategoryPoint.fromJson(row),
      ],
      byArea: {
        for (final row in _rows(json['by_area']))
          ((row['area'] as String?) ?? 'other'): _int(row['bookings']),
      },
      people: {
        for (final e in people.entries)
          if (e.key != 'average_rating') e.key: _int(e.value),
      },
      averageRating: _double(people['average_rating']),
    );
  }

  final int days;
  final DateTime from;
  final DateTime to;

  /// requests, paid_bookings, completed, rental_value, commission, deductions, paid_out.
  final Map<String, int> totals;

  /// Share of requests in the period that reached payment verified or later (null: no requests).
  final double? conversionPercent;
  final List<DailyPoint> daily;

  /// Every booking now, by status wire value.
  final Map<String, int> statusCounts;
  final List<CategoryPoint> byCategory;

  /// kathmandu, lalitpur, bhaktapur, other.
  final Map<String, int> byArea;

  /// new_users, verified_users, active_listings.
  final Map<String, int> people;
  final double? averageRating;

  int total(String key) => totals[key] ?? 0;

  @override
  List<Object?> get props => [
        days,
        from,
        to,
        totals,
        conversionPercent,
        daily,
        statusCounts,
        byCategory,
        byArea,
        people,
        averageRating,
      ];
}

/// Analytics (RPC `admin_analytics`). Owner: Mohan (Build 0.7, drafted for Smaran's analytics feature).
abstract class AdminAnalyticsRepository {
  /// [days] 7 to 365.
  Future<AnalyticsReport> analytics({int days = 30});
}

// ------------------------------------------------------------------ audit log

class AuditEntry extends Equatable {
  const AuditEntry({
    required this.id,
    required this.createdAt,
    required this.action,
    required this.targetId,
    this.actorId,
    this.actorName,
    this.actorRole,
    this.before,
    this.after,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> json) => AuditEntry(
        id: _int(json['id']),
        createdAt: parseTimestamp(json['created_at']),
        action: json['action'] as String,
        targetId: '${json['target_id'] ?? ''}',
        actorId: json['actor_id'] as String?,
        actorName: json['actor_name'] as String?,
        actorRole: json['actor_role'] as String?,
        before: json['before_value'],
        after: json['after_value'],
      );

  final int id;
  final DateTime createdAt;
  final String action;
  final String targetId;
  final String? actorId;
  final String? actorName;
  final String? actorRole;

  /// Raw JSON values as stored (maps, lists, strings or numbers).
  final Object? before;
  final Object? after;

  @override
  List<Object?> get props =>
      [id, createdAt, action, targetId, actorId, actorName, actorRole];
}

class AuditPage extends Equatable {
  const AuditPage({required this.entries, required this.actions});

  factory AuditPage.fromJson(Map<String, dynamic> json) => AuditPage(
        entries: [
          for (final row in _rows(json['entries'])) AuditEntry.fromJson(row),
        ],
        actions: [
          for (final a in (json['actions'] as List? ?? const [])) '$a',
        ],
      );

  final List<AuditEntry> entries;

  /// Every action name in the log, for the filter.
  final List<String> actions;

  @override
  List<Object?> get props => [entries, actions];
}

/// Audit log viewer (RPC `admin_list_audit_log`). Owner: Mohan (Build 0.7, drafted for Smaran's
/// audit_log feature).
abstract class AdminAuditRepository {
  /// Newest first. [beforeId] loads the next page (entries with a smaller id).
  Future<AuditPage> list({String? action, int limit = 100, int? beforeId});
}

// ------------------------------------------------------------------ reports

enum ReportStatus {
  open('open'),
  dismissed('dismissed'),
  actioned('actioned');

  const ReportStatus(this.wire);
  final String wire;

  static ReportStatus fromWire(String? value) => values.firstWhere(
        (e) => e.wire == value,
        orElse: () => ReportStatus.open,
      );
}

/// One report in the admin Reports screen (`admin_list_reports`).
class AdminReportRow extends Equatable {
  const AdminReportRow({
    required this.id,
    required this.createdAt,
    required this.reason,
    required this.status,
    required this.reporterId,
    required this.reporterName,
    this.itemId,
    this.itemTitle,
    this.itemStatus,
    this.itemDeleted = false,
    this.targetUserId,
    this.targetUserName,
    this.targetUserStatus,
    this.resolutionNote,
    this.resolvedAt,
    this.resolverName,
    this.otherOpenReports = 0,
  });

  factory AdminReportRow.fromJson(Map<String, dynamic> json) => AdminReportRow(
        id: json['id'] as String,
        createdAt: parseTimestamp(json['created_at']),
        reason: (json['reason'] as String?) ?? '',
        status: ReportStatus.fromWire(json['status'] as String?),
        reporterId: json['reporter_id'] as String,
        reporterName: (json['reporter_name'] as String?) ?? 'Unnamed user',
        itemId: json['item_id'] as String?,
        itemTitle: json['item_title'] as String?,
        itemStatus: json['item_status'] as String?,
        itemDeleted: json['item_deleted'] == true,
        targetUserId: json['target_user_id'] as String?,
        targetUserName: json['target_user_name'] as String?,
        targetUserStatus: json['target_user_status'] as String?,
        resolutionNote: json['resolution_note'] as String?,
        resolvedAt: parseTimestampOrNull(json['resolved_at']),
        resolverName: json['resolver_name'] as String?,
        otherOpenReports: _int(json['other_open_reports']),
      );

  final String id;
  final DateTime createdAt;
  final String reason;
  final ReportStatus status;
  final String reporterId;
  final String reporterName;

  /// Set for a listing report. The listing owner is then [targetUserId].
  final String? itemId;
  final String? itemTitle;
  final String? itemStatus;
  final bool itemDeleted;
  final String? targetUserId;
  final String? targetUserName;
  final String? targetUserStatus;
  final String? resolutionNote;
  final DateTime? resolvedAt;
  final String? resolverName;

  /// Other open reports about the same listing or person.
  final int otherOpenReports;

  bool get isItemReport => itemId != null;

  @override
  List<Object?> get props => [
        id,
        createdAt,
        reason,
        status,
        reporterId,
        reporterName,
        itemId,
        itemTitle,
        itemStatus,
        itemDeleted,
        targetUserId,
        targetUserName,
        targetUserStatus,
        resolutionNote,
        resolvedAt,
        resolverName,
        otherOpenReports,
      ];
}

/// Reports screen (RPCs `admin_list_reports`, `admin_resolve_report`). Owner: Mohan (Build 0.7).
abstract class AdminReportRepository {
  /// Null [status] lists every report.
  Future<List<AdminReportRow>> list({ReportStatus? status = ReportStatus.open});

  /// [outcome] dismissed or actioned; [note] required (NOTE_REQUIRED). [pauseItem] pauses the reported
  /// listing (item reports with outcome actioned only).
  Future<void> resolve({
    required String reportId,
    required ReportStatus outcome,
    required String note,
    bool pauseItem = false,
  });
}
