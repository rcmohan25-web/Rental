import '../borrower_handover_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

/// In-memory Borrower receipt and settlement on the shared [FakeBookingStore].
/// Owner: Smaran (drafted with the Phase 3 data seam).
class FakeBorrowerHandoverRepository implements BorrowerHandoverRepository {
  FakeBorrowerHandoverRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  @override
  Future<ReceiptRecord?> receipt(String bookingId) async {
    await Future<void>.delayed(latency);
    final row = store.receipts[bookingId];
    if (row == null) return null;
    return ReceiptRecord.fromJson(row.toJson());
  }

  @override
  Future<void> confirmReceipt({
    required String bookingId,
    required bool ok,
    String? note,
  }) async {
    await Future<void>.delayed(latency);
    store.confirmReceipt(bookingId, actorId: currentUserId, ok: ok, note: note);
  }

  @override
  Future<SettlementView> settlement(String bookingId) async {
    await Future<void>.delayed(latency);
    return SettlementView.fromJson(
      store.settlementFor(bookingId, currentUserId),
    );
  }
}
