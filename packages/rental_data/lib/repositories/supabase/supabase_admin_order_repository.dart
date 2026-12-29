import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_order_repository.dart';
import 'supabase_helpers.dart';

/// Admin order queue through `admin_list_bookings`, `admin_approve_order`.
class SupabaseAdminOrderRepository implements AdminOrderRepository {
  SupabaseAdminOrderRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminOrder>> listOrders({
    List<BookingStatus>? statuses,
    bool newestFirst = false,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_bookings',
          params: {
            'p_statuses': statuses?.map((s) => s.wire).toList(),
            'p_newest': newestFirst,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminOrder.fromJson);
      });

  @override
  Future<void> approve(String bookingId) => guarded(() async {
        await _client.rpc(
          'admin_approve_order',
          params: {'p_booking_id': bookingId, 'p_approve': true},
        );
      });

  @override
  Future<void> decline(String bookingId, {required String reason}) =>
      guarded(() async {
        await _client.rpc(
          'admin_approve_order',
          params: {
            'p_booking_id': bookingId,
            'p_approve': false,
            'p_reason': reason,
          },
        );
      });
}
