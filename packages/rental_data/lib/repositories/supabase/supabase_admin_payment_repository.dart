import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_order_repository.dart';
import '../admin_payment_repository.dart';
import 'supabase_helpers.dart';

/// Manual payment check. Proof images are private: the admin reads them through short-lived
/// signed URLs (the `payment-proof` bucket has an admin read policy).
class SupabaseAdminPaymentRepository implements AdminPaymentRepository {
  SupabaseAdminPaymentRepository(this._client);

  final SupabaseClient _client;

  static const int _signedUrlSeconds = 300;

  @override
  Future<ListPage<PendingPayment>> listPending({
    String? after,
    int limit = 20,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_bookings',
          params: {
            'p_statuses': [BookingStatus.paymentSubmitted.wire],
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        final page = ListPage.fromRows(rows, limit, AdminOrder.fromJson);
        final bucket = _client.storage.from('payment-proof');
        final pending = await Future.wait([
          for (final order in page.items)
            if (order.payment case final payment?)
              if (payment.proofPath case final path?)
                () async {
                  return PendingPayment(
                    bookingId: order.booking.id,
                    itemTitle: order.itemTitle,
                    renterName: order.renterName,
                    channel: payment.channel,
                    reference: payment.reference,
                    proofUrl:
                        await bucket.createSignedUrl(path, _signedUrlSeconds),
                    expectedAmount: order.booking.renterPays,
                    submittedAt: payment.submittedAt,
                  );
                }(),
        ]);
        return ListPage(pending, next: page.next);
      });

  @override
  Future<void> verify({
    required String bookingId,
    required int amountReceived,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_verify_payment',
          params: {
            'p_booking_id': bookingId,
            'p_approve': true,
            'p_amount_received': amountReceived,
          },
        );
      });

  @override
  Future<void> reject({required String bookingId, required String reason}) =>
      guarded(() async {
        await _client.rpc(
          'admin_verify_payment',
          params: {
            'p_booking_id': bookingId,
            'p_approve': false,
            'p_reason': reason,
          },
        );
      });
}
