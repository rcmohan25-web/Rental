import 'package:supabase_flutter/supabase_flutter.dart';

import '../borrower_handover_repository.dart';
import 'supabase_helpers.dart';

/// Borrower receipt (`confirm_receipt`, table `receipt_confirmations`, readable by the booking
/// parties) and settlement (`get_booking_settlement`).
class SupabaseBorrowerHandoverRepository implements BorrowerHandoverRepository {
  SupabaseBorrowerHandoverRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ReceiptRecord?> receipt(String bookingId) => guarded(() async {
        final row = await _client
            .from('receipt_confirmations')
            .select('condition_ok, note, confirmed_at')
            .eq('booking_id', bookingId)
            .maybeSingle();
        return row == null ? null : ReceiptRecord.fromJson(asRow(row));
      });

  @override
  Future<void> confirmReceipt({
    required String bookingId,
    required bool ok,
    String? note,
  }) =>
      guarded(() async {
        await _client.rpc(
          'confirm_receipt',
          params: {
            'p_booking_id': bookingId,
            'p_ok': ok,
            'p_note':
                (note == null || note.trim().isEmpty) ? null : note.trim(),
          },
        );
      });

  @override
  Future<SettlementView> settlement(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_booking_settlement',
          params: {'p_booking_id': bookingId},
        );
        return SettlementView.fromJson(asRow(result));
      });
}
