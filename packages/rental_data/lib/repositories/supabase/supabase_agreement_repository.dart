import 'package:supabase_flutter/supabase_flutter.dart';

import '../agreement_repository.dart';
import 'supabase_helpers.dart';

/// The rental agreement through `get_rental_agreement` and `verify_rental_agreement` (Build 1.7).
class SupabaseAgreementRepository implements AgreementRepository {
  SupabaseAgreementRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<RentalAgreement> agreement(String bookingId) => guarded(() async {
        return RentalAgreement.fromJson(
          asRow(
            await _client.rpc(
              'get_rental_agreement',
              params: {'p_booking_id': bookingId},
            ),
          ),
        );
      });

  @override
  Future<bool> verify(String bookingId, String fingerprint) =>
      guarded(() async {
        final row = asRow(
          await _client.rpc(
            'verify_rental_agreement',
            params: {
              'p_booking_id': bookingId,
              'p_fingerprint': fingerprint.replaceAll(RegExp(r'\s'), ''),
            },
          ),
        );
        return (row['matches'] as bool?) ?? false;
      });
}
