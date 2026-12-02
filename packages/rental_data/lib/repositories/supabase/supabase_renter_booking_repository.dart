import 'package:rental_core/rental_core.dart' show AppException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../renter_booking_repository.dart';
import 'supabase_helpers.dart';

/// Renter inbox. The list comes from `list_renter_inbox`, because the Renter may not read the
/// Borrower's profile (only the first name is returned).
class SupabaseRenterBookingRepository implements RenterBookingRepository {
  SupabaseRenterBookingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<IncomingRequest>> listIncoming() => guarded(() async {
        final result = await _client.rpc('list_renter_inbox');
        return [
          for (final row in (result as List))
            IncomingRequest.fromJson(asRow(row)),
        ];
      });

  @override
  Future<TermsDocument> renterTerms(String bookingId) => guarded(() async {
        final link = await _client
            .from('booking_terms')
            .select('terms_document_id')
            .eq('booking_id', bookingId)
            .eq('audience', 'renter')
            .maybeSingle();
        if (link == null) {
          throw const AppException(
            'Terms unavailable.',
            code: 'TERMS_UNAVAILABLE',
          );
        }
        final doc = await _client
            .from('terms_documents')
            .select()
            .eq('id', link['terms_document_id'] as String)
            .single();
        return TermsDocument.fromJson(asRow(doc));
      });

  @override
  Future<void> accept({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
  }) =>
      guarded(() async {
        await _client.rpc(
          'renter_decide_booking',
          params: {
            'p_booking_id': bookingId,
            'p_accept': true,
            'p_terms_accepted': termsAccepted,
            'p_terms_id': termsId,
            'p_app_version': appVersion,
          },
        );
      });

  @override
  Future<void> decline(String bookingId, {String? reason}) => guarded(() async {
        await _client.rpc(
          'renter_decide_booking',
          params: {
            'p_booking_id': bookingId,
            'p_accept': false,
            'p_terms_accepted': false,
            'p_reason': reason,
          },
        );
      });
}
