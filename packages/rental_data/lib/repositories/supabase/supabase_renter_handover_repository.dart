import 'package:rental_core/rental_core.dart' show AppException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../image_upload.dart';
import '../renter_handover_repository.dart';
import 'supabase_helpers.dart';

/// Renter handover, return, damage and earnings. Evidence goes to the private `handover` bucket
/// under `<renter id>/<booking id>/`, the path the storage policy and the RPCs both check.
class SupabaseRenterHandoverRepository implements RenterHandoverRepository {
  SupabaseRenterHandoverRepository(this._client);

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
  Future<HandoverCheck> handoverCheck(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_handover_check',
          params: {'p_booking_id': bookingId},
        );
        return HandoverCheck.fromJson(asRow(result));
      });

  @override
  Future<String> uploadEvidence(
    String bookingId,
    ImageUpload photo,
    EvidenceKind kind,
  ) =>
      guarded(() async {
        final path = '${_userId()}/$bookingId/'
            '${kind.prefix}-${randomId()}.${extensionFor(photo)}';
        await _client.storage.from('handover').uploadBinary(
              path,
              photo.bytes,
              fileOptions: FileOptions(contentType: photo.contentType),
            );
        return path;
      });

  @override
  Future<void> recordHandover({
    required String bookingId,
    required String code,
    required List<String> itemPhotoPaths,
    required Map<String, bool> checklist,
    required String borrowerFacePath,
    required String borrowerIdPhotoPath,
  }) =>
      guarded(() async {
        final result = asRow(
          await _client.rpc(
            'record_handover',
            params: {
              'p_booking_id': bookingId,
              'p_code': code.trim(),
              'p_item_photo_paths': itemPhotoPaths,
              'p_checklist': checklist,
              'p_borrower_face_path': borrowerFacePath,
              'p_borrower_id_photo_path': borrowerIdPhotoPath,
            },
          ),
        );
        // A wrong code is returned (not raised) so the server keeps the attempt counter.
        final error = result['error'] as String?;
        if (error != null) {
          final left = result['attempts_left'];
          throw HandoverCodeRejected(
            attemptsLeft: left is num ? left.toInt() : 0,
            locked: error == 'CODE_LOCKED',
          );
        }
      });

  @override
  Future<void> recordReturn({
    required String bookingId,
    required List<String> photoPaths,
    required bool noIssues,
    String? note,
  }) =>
      guarded(() async {
        await _client.rpc(
          'record_return',
          params: {
            'p_booking_id': bookingId,
            'p_return_photo_paths': photoPaths,
            'p_no_issues': noIssues,
            'p_note':
                (note == null || note.trim().isEmpty) ? null : note.trim(),
          },
        );
      });

  @override
  Future<void> reportDamage({
    required String bookingId,
    required String description,
    required List<String> photoPaths,
    required int claimedAmount,
  }) =>
      guarded(() async {
        await _client.rpc(
          'report_damage',
          params: {
            'p_booking_id': bookingId,
            'p_description': description.trim(),
            'p_photo_paths': photoPaths,
            'p_claimed_amount': claimedAmount,
          },
        );
      });

  @override
  Future<List<EarningLine>> earnings() => guarded(() async {
        final result = await _client.rpc('list_my_earnings');
        return [
          for (final row in (result as List)) EarningLine.fromJson(asRow(row)),
        ];
      });
}
