import 'package:rental_core/rental_core.dart' show AppException, ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../gateway_payment_repository.dart';
import 'supabase_helpers.dart';

final RegExp _code = RegExp(r'^[A-Z][A-Z0-9_]+$');

/// eSewa through the Edge Function `esewa` (start, verify) and the reads `get_gateway_payment`,
/// `admin_list_gateway_payments`. The merchant secret lives only in the function.
class SupabaseGatewayPaymentRepository implements GatewayPaymentRepository {
  SupabaseGatewayPaymentRepository(this._client);

  final SupabaseClient _client;

  Future<Map<String, dynamic>> _invoke(Map<String, dynamic> body) async {
    try {
      final response = await _client.functions.invoke('esewa', body: body);
      return asRow(response.data);
    } on FunctionException catch (e) {
      final details = e.details;
      final code = details is Map ? '${details['error'] ?? ''}' : '';
      if (_code.hasMatch(code)) throw AppException(code, code: code);
      if (e.status == 404) {
        throw const AppException(
          'Online payment is not set up on this server yet.',
          code: 'FUNCTION_MISSING',
        );
      }
      throw mapError(e);
    } catch (e) {
      throw mapError(e);
    }
  }

  @override
  Future<PaymentOptions> options() => guarded(() async {
        return PaymentOptions.fromJson(
          asRow(await _client.rpc('get_public_settings')),
        );
      });

  @override
  Future<GatewayCheckout> start({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
    String? idempotencyKey,
  }) async =>
      GatewayCheckout.fromJson(
        await _invoke({
          'action': 'start',
          'booking_id': bookingId,
          'terms_id': termsId,
          'terms_accepted': termsAccepted,
          'app_version': appVersion,
          'idempotency_key': idempotencyKey,
        }),
      );

  @override
  Future<GatewayVerification> verify(
    String intentId, {
    String? callbackData,
  }) async =>
      GatewayVerification.fromJson(
        await _invoke({
          'action': 'verify',
          'intent_id': intentId,
          if (callbackData != null) 'data': callbackData,
        }),
      );

  @override
  Future<GatewayPayment?> latest(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_gateway_payment',
          params: {'p_booking_id': bookingId},
        );
        return result == null ? null : GatewayPayment.fromJson(asRow(result));
      });

  @override
  Future<ListPage<GatewayPayment>> adminList({
    String? status,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_gateway_payments',
          params: {
            'p_status': status,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, GatewayPayment.fromJson);
      });
}
