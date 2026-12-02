import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../image_upload.dart';
import '../renter_handover_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

/// In-memory Renter handover, return, damage and earnings on the shared [FakeBookingStore].
/// The fake Renter is Prasanta (items 1, 3, 8 and 11). Owner: Srijan (drafted with the Phase 3
/// data seam).
class FakeRenterHandoverRepository implements RenterHandoverRepository {
  FakeRenterHandoverRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.lenderPrasantaId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store
      ..ensureSeeded(DateTime.now())
      ..ensureCaseDemo(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;
  int _uploads = 0;

  @override
  Future<HandoverCheck> handoverCheck(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    if (b.lenderId != currentUserId) {
      throw const AppException('NOT_ALLOWED', code: 'NOT_ALLOWED');
    }
    if (b.status != BookingStatus.paymentVerified &&
        b.status != BookingStatus.handedOver) {
      throw const AppException('INVALID_STATE', code: 'INVALID_STATE');
    }
    final state = store.codeState(bookingId);
    return HandoverCheck(
      bookingId: b.id,
      itemTitle: store.itemTitle(b.itemId),
      borrowerName: 'Bikash Thapa',
      borrowerVerified: true,
      attemptsLeft: state.attempts >= 5 ? 0 : 5 - state.attempts,
      locked: state.lockedAt != null,
      used: state.usedAt != null,
    );
  }

  @override
  Future<String> uploadEvidence(
    String bookingId,
    ImageUpload photo,
    EvidenceKind kind,
  ) async {
    await Future<void>.delayed(latency);
    if (photo.bytes.isEmpty) {
      throw const AppException('Empty photo.', code: 'UPLOAD_FAILED');
    }
    _uploads += 1;
    return 'https://picsum.photos/seed/$bookingId-${kind.prefix}-$_uploads/600/400';
  }

  @override
  Future<void> recordHandover({
    required String bookingId,
    required String code,
    required List<String> itemPhotoPaths,
    required Map<String, bool> checklist,
    required String borrowerFacePath,
    required String borrowerIdPhotoPath,
  }) async {
    await Future<void>.delayed(latency);
    store.recordHandover(
      bookingId,
      actorId: currentUserId,
      code: code,
      itemPhotos: itemPhotoPaths,
      checklist: checklist,
      facePath: borrowerFacePath,
      idPath: borrowerIdPhotoPath,
    );
  }

  @override
  Future<void> recordReturn({
    required String bookingId,
    required List<String> photoPaths,
    required bool noIssues,
    String? note,
  }) async {
    await Future<void>.delayed(latency);
    store.recordReturn(
      bookingId,
      actorId: currentUserId,
      photos: photoPaths,
      noIssues: noIssues,
      note: note,
    );
  }

  @override
  Future<void> reportDamage({
    required String bookingId,
    required String description,
    required List<String> photoPaths,
    required int claimedAmount,
  }) async {
    await Future<void>.delayed(latency);
    store.reportDamage(
      bookingId,
      actorId: currentUserId,
      description: description,
      photos: photoPaths,
      claimedAmount: claimedAmount,
    );
  }

  @override
  Future<List<EarningLine>> earnings() async {
    await Future<void>.delayed(latency);
    final rows = [
      for (final row in store.earningsFor(currentUserId))
        EarningLine.fromJson(row),
    ]..sort((a, b) => b.endDate.compareTo(a.endDate));
    return rows;
  }
}
