import 'package:equatable/equatable.dart';

/// The item photos recorded at one handover stage, as short-lived URLs.
class HandoverPhotoSet extends Equatable {
  const HandoverPhotoSet({
    required this.stage,
    required this.recordedAt,
    required this.urls,
  });

  /// `pickup` or `return`.
  final String stage;
  final DateTime recordedAt;

  /// Signed URLs (about one hour) in the live app, asset-free placeholders in
  /// the fakes.
  final List<String> urls;

  bool get isPickup => stage == 'pickup';

  @override
  List<Object?> get props => [stage, recordedAt, urls];
}

/// Build 1.1: both parties see the item photos taken at pickup and at return
/// (`get_handover_photos` plus the `handover_party_read_item_photos` storage
/// policy). The Borrower's face and ID photos are never included.
/// Owner: Srijan (built by Mohan).
abstract class HandoverPhotosRepository {
  /// Empty before the handover. NOT_ALLOWED for anyone but the two parties
  /// and admins.
  Future<List<HandoverPhotoSet>> photos(String bookingId);
}
