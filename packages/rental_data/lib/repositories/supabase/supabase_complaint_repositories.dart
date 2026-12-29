import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../complaint_repository.dart';
import 'supabase_helpers.dart';

class SupabaseComplaintRepository implements ComplaintRepository {
  SupabaseComplaintRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Complaint> submit({
    required ComplaintCategory category,
    required String description,
    String? bookingId,
  }) =>
      guarded(() async {
        final result = await _client.rpc(
          'submit_complaint',
          params: {
            'p_category': category.wire,
            'p_description': description,
            'p_booking_id': bookingId,
          },
        );
        return Complaint.fromJson(asRow(result));
      });

  @override
  Future<List<Complaint>> mine() => guarded(() async {
        final result = await _client.rpc('list_my_complaints');
        return [
          for (final row in result as List) Complaint.fromJson(asRow(row)),
        ];
      });
}

class SupabaseAdminComplaintRepository implements AdminComplaintRepository {
  SupabaseAdminComplaintRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminComplaint>> list({
    bool open = true,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_complaints',
          params: {
            'p_open': open,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminComplaint.fromJson);
      });

  Future<void> _update(String id, ComplaintStatus status, String? answer) =>
      guarded(() async {
        await _client.rpc(
          'admin_update_complaint',
          params: {
            'p_complaint_id': id,
            'p_status': status.wire,
            'p_answer': answer,
          },
        );
      });

  @override
  Future<void> startReview(String id) =>
      _update(id, ComplaintStatus.inReview, null);

  @override
  Future<void> close(
    String id, {
    required bool upheld,
    required String answer,
  }) =>
      _update(
        id,
        upheld ? ComplaintStatus.resolved : ComplaintStatus.rejected,
        answer,
      );
}
