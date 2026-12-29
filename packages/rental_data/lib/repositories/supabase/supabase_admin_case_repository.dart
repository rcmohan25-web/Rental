import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin_case_repository.dart';
import 'supabase_helpers.dart';

/// Admin case work through `admin_list_cases`, `admin_get_case`, `settle_booking`,
/// `admin_resolve_case` and `admin_reset_handover_code`. Evidence photos are private: they are
/// read through short-lived signed URLs (the `handover` bucket has an admin read policy).
class SupabaseAdminCaseRepository implements AdminCaseRepository {
  SupabaseAdminCaseRepository(this._client);

  final SupabaseClient _client;

  static const int _signedUrlSeconds = 600;

  @override
  Future<ListPage<AdminCase>> listCases(
    CaseQueue queue, {
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_cases',
          params: {
            'p_queue': queue.wire,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminCase.fromJson);
      });

  @override
  Future<AdminCaseDetail> getCase(String bookingId) => guarded(() async {
        final json = asRow(
          await _client.rpc(
            'admin_get_case',
            params: {'p_booking_id': bookingId},
          ),
        );
        final bucket = _client.storage.from('handover');
        final paths = AdminCaseDetail.storagePaths(json).toSet().toList();
        final urls = await Future.wait([
          for (final p in paths) bucket.createSignedUrl(p, _signedUrlSeconds),
        ]);
        final byPath = {
          for (var i = 0; i < paths.length; i++) paths[i]: urls[i],
        };
        return AdminCaseDetail.fromJson(json, (path) => byPath[path] ?? '');
      });

  @override
  Future<void> settle(String bookingId) => guarded(() async {
        await _client.rpc(
          'settle_booking',
          params: {'p_booking_id': bookingId},
        );
      });

  @override
  Future<void> resolve({
    required String bookingId,
    required CaseDecision decision,
    required String note,
    int? deductionAmount,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_resolve_case',
          params: {
            'p_booking_id': bookingId,
            'p_decision': decision.wire,
            'p_deduction_amount': deductionAmount,
            'p_note': note,
          },
        );
      });

  @override
  Future<void> resetHandoverCode(
    String bookingId, {
    required String reason,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_reset_handover_code',
          params: {'p_booking_id': bookingId, 'p_reason': reason},
        );
      });
}
