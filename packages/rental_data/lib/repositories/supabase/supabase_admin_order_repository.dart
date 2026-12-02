import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_order_repository.dart';
import 'supabase_helpers.dart';

/// Admin order queue through `admin_list_bookings`, `admin_approve_order`.
class SupabaseAdminOrderRepository implements AdminOrderRepository {
  SupabaseAdminOrderRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AdminOrder>> listOrders({List<BookingStatus>? statuses}) =>
      guarded(() async {
        final result = await _client.rpc(
          'admin_list_bookings',
          params: {'p_statuses': statuses?.map((s) => s.wire).toList()},
        );
        return [
          for (final row in (result as List)) AdminOrder.fromJson(asRow(row)),
        ];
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
