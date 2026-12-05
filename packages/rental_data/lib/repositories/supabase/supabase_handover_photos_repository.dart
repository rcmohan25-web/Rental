import 'package:supabase_flutter/supabase_flutter.dart';

import '../handover_photos_repository.dart';
import 'supabase_helpers.dart';

/// `get_handover_photos`, then signed URLs from the private `handover` bucket
/// (readable for these paths only, through the Build 1.1 storage policy).
class SupabaseHandoverPhotosRepository implements HandoverPhotosRepository {
  SupabaseHandoverPhotosRepository(this._client);

  final SupabaseClient _client;
  static const int _signedUrlSeconds = 3600;

  @override
  Future<List<HandoverPhotoSet>> photos(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'get_handover_photos',
          params: {'p_booking_id': bookingId},
        );
        final bucket = _client.storage.from('handover');
        final sets = <HandoverPhotoSet>[];
        for (final raw in (result is List ? result : const [])) {
          final row = asRow(raw);
          final paths = [
            for (final p in (row['paths'] as List? ?? const [])) p as String,
          ];
          final urls = await Future.wait([
            for (final p in paths) bucket.createSignedUrl(p, _signedUrlSeconds),
          ]);
          sets.add(
            HandoverPhotoSet(
              stage: row['stage'] as String,
              recordedAt: DateTime.parse(row['recorded_at'] as String),
              urls: urls,
            ),
          );
        }
        return sets;
      });
}
