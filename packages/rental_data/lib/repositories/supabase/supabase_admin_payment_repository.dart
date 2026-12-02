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
  Future<List<PendingPayment>> listPending() => guarded(() async {
        final result = await _client.rpc(
          'admin_list_bookings',
          params: {
            'p_statuses': [BookingStatus.paymentSubmitted.wire],
          },
        );
        final bucket = _client.storage.from('payment-proof');
        final pending = <PendingPayment>[];
        for (final row in (result as List)) {
          final order = AdminOrder.fromJson(asRow(row));
          final payment = order.payment;
          final path = payment?.proofPath;
          if (payment == null || path == null) continue;
          pending.add(
            PendingPayment(
              bookingId: order.booking.id,
              itemTitle: order.itemTitle,
              borrowerName: order.borrowerName,
              channel: payment.channel,
              reference: payment.reference,
              proofUrl: await bucket.createSignedUrl(path, _signedUrlSeconds),
              expectedAmount: order.booking.borrowerPays,
              submittedAt: payment.submittedAt,
            ),
          );
        }
        return pending;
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
