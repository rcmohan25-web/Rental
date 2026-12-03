import '../../models/models.dart';
import '../admin_ledger_repository.dart';
import '../image_upload.dart';
import 'fake_booking_store.dart';

/// In-memory ledger on the shared [FakeBookingStore]. Owner: Mohan.
class FakeAdminLedgerRepository implements AdminLedgerRepository {
  FakeAdminLedgerRepository({
    FakeBookingStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store
      ..ensureSeeded(DateTime.now())
      ..ensureCaseDemo(DateTime.now());
  }

  final FakeBookingStore store;
  final Duration latency;

  @override
  Future<List<AdminLedgerRow>> listLedger({LedgerStatus? status}) async {
    await Future<void>.delayed(latency);
    return [
      for (final row in store.ledgerRows(status: status?.wire))
        AdminLedgerRow.fromJson(row),
    ];
  }

  @override
  Future<void> markPaid({
    required String entryId,
    required String reference,
    ImageUpload? proof,
  }) async {
    await Future<void>.delayed(latency);
    // The fake keeps no files: a proof is accepted and dropped.
    store.markPaid(entryId, reference: reference);
  }
}
