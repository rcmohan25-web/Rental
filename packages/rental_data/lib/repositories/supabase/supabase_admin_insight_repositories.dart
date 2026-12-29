import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin_insight_repositories.dart';
import 'supabase_helpers.dart';

/// Overview through `admin_overview` and `admin_run_jobs`.
class SupabaseAdminOverviewRepository implements AdminOverviewRepository {
  SupabaseAdminOverviewRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AdminOverview> overview() => guarded(() async {
        final result = await _client.rpc('admin_overview');
        return AdminOverview.fromJson(asRow(result));
      });

  @override
  Future<Map<String, int>> runJobsNow() => guarded(() async {
        final result = asRow(await _client.rpc('admin_run_jobs'));
        return {
          for (final e in result.entries)
            e.key: (e.value as num?)?.toInt() ?? 0,
        };
      });
}

/// Analytics through `admin_analytics`.
class SupabaseAdminAnalyticsRepository implements AdminAnalyticsRepository {
  SupabaseAdminAnalyticsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AnalyticsReport> analytics({int days = 30}) => guarded(() async {
        final result = await _client.rpc(
          'admin_analytics',
          params: {'p_days': days},
        );
        return AnalyticsReport.fromJson(asRow(result));
      });
}

/// Audit log through `admin_list_audit_log`.
class SupabaseAdminAuditRepository implements AdminAuditRepository {
  SupabaseAdminAuditRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AuditPage> list({String? action, int limit = 100, int? beforeId}) =>
      guarded(() async {
        final result = await _client.rpc(
          'admin_list_audit_log',
          params: {
            'p_action': action,
            'p_limit': limit,
            'p_before_id': beforeId,
          },
        );
        return AuditPage.fromJson(asRow(result));
      });
}

/// Reports through `admin_list_reports` and `admin_resolve_report`.
class SupabaseAdminReportRepository implements AdminReportRepository {
  SupabaseAdminReportRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminReportRow>> list({
    ReportStatus? status = ReportStatus.open,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_reports',
          params: {
            'p_status': status?.wire ?? 'all',
            'p_newest': status != ReportStatus.open,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminReportRow.fromJson);
      });

  @override
  Future<void> resolve({
    required String reportId,
    required ReportStatus outcome,
    required String note,
    bool pauseItem = false,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_resolve_report',
          params: {
            'p_report_id': reportId,
            'p_outcome': outcome.wire,
            'p_note': note,
            'p_pause_item': pauseItem,
          },
        );
      });
}
