import 'package:rental_core/rental_core.dart' show AppException, PaymentChannel;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../borrower_payment_repository.dart';
import '../image_upload.dart';
import 'supabase_helpers.dart';

/// Borrower payment calls. The proof goes to the private `payment-proof` bucket under
/// `<user id>/<booking id>/`, which is the path the storage policy and the RPC both check.
class SupabaseBorrowerPaymentRepository implements BorrowerPaymentRepository {
  SupabaseBorrowerPaymentRepository(this._client);

  final SupabaseClient _client;

  String _userId() {
    final id = _client.auth.currentUser?.id;
    if (id == null) {
      throw const AppException(
        'Please sign in to continue.',
        code: 'NOT_AUTHENTICATED',
      );
    }
    return id;
  }

  @override
  Future<TermsDocument> bookingTerms(
    String bookingId,
    TermsAudience audience,
  ) =>
      guarded(() async {
        final link = await _client
            .from('booking_terms')
            .select('terms_document_id')
            .eq('booking_id', bookingId)
            .eq('audience', audience.wire)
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
  Future<PaymentRecord?> latestPayment(String bookingId) => guarded(() async {
        final rows = await _client
            .from('booking_payments')
            .select()
            .eq('booking_id', bookingId)
            .order('submitted_at', ascending: false)
            .limit(1);
        if (rows.isEmpty) return null;
        return PaymentRecord.fromJson(asRow(rows.first));
      });

  @override
  Future<void> submitPaymentProof({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required PaymentChannel channel,
    required String reference,
    required ImageUpload proof,
    required String appVersion,
    String? idempotencyKey,
  }) =>
      guarded(() async {
        final path =
            '${_userId()}/$bookingId/proof-${randomId()}.${extensionFor(proof)}';
        await _client.storage.from('payment-proof').uploadBinary(
              path,
              proof.bytes,
              fileOptions: FileOptions(contentType: proof.contentType),
            );
        await _client.rpc(
          'submit_payment_proof',
          params: {
            'p_booking_id': bookingId,
            'p_terms_accepted': termsAccepted,
            'p_terms_id': termsId,
            'p_proof_path': path,
            'p_reference': reference,
            'p_channel': channel.name,
            'p_app_version': appVersion,
            if (idempotencyKey != null) 'p_idempotency_key': idempotencyKey,
          },
        );
      });

  @override
  Future<String> handoverCode(String bookingId) => guarded(() async {
        final result = asRow(
          await _client.rpc(
            'get_handover_code',
            params: {'p_booking_id': bookingId},
          ),
        );
        return result['code'] as String;
      });

  @override
  Future<BookingContact> contact(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_booking_contact',
          params: {'p_booking_id': bookingId},
        );
        return BookingContact.fromJson(asRow(result));
      });
}
