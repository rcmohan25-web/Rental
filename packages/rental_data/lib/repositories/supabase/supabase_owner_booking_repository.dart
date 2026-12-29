import 'package:rental_core/rental_core.dart' show AppException, ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../owner_booking_repository.dart';
import 'supabase_helpers.dart';

/// Owner inbox. The list comes from `list_renter_inbox`, because the Owner may not read the
/// Renter's profile (only the first name is returned).
class SupabaseOwnerBookingRepository implements OwnerBookingRepository {
  SupabaseOwnerBookingRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<IncomingRequest>> listIncoming({
    Set<BookingStatus>? statuses,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'list_renter_inbox',
          params: {
            'p_statuses': statuses?.map((s) => s.wire).toList(),
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, IncomingRequest.fromJson);
      });

  @override
  Future<IncomingRequest?> incoming(String bookingId) => guarded(() async {
        final rows = await _client.rpc(
          'list_renter_inbox',
          params: {'p_booking_id': bookingId},
        ) as List;
        return rows.isEmpty
            ? null
            : IncomingRequest.fromJson(asRow(rows.first));
      });

  @override
  Future<TermsDocument> ownerTerms(String bookingId) => guarded(() async {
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
