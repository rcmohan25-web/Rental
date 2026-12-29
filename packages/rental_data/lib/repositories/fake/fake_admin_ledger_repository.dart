import 'package:rental_core/rental_core.dart' show ListPage;
import '../../models/models.dart';
import '../admin_ledger_repository.dart';
import '../image_upload.dart';
import 'fake_booking_store.dart';

/// In-memory ledger on the shared [FakeBookingStore].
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
  Future<ListPage<AdminLedgerRow>> listLedger({
    LedgerStatus? status,
    bool newestFirst = false,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    DateTime at(AdminLedgerRow r) => r.paidAt ?? r.createdAt;
    final rows = [
      for (final row in store.ledgerRows(status: status?.wire))
        AdminLedgerRow.fromJson(row),
    ]..sort(
        (a, b) => newestFirst ? at(b).compareTo(at(a)) : at(a).compareTo(at(b)),
      );
    return ListPage.part(rows, after, limit);
  }

  @override
  Future<LedgerTotals> totals(LedgerStatus status) async {
    await Future<void>.delayed(latency);
    final rows = store.ledgerRows(status: status.wire);
    int sum(String kind) => rows
        .where((r) => r['kind'] == kind)
        .fold(0, (total, r) => total + (r['amount'] as num).toInt());
    return LedgerTotals(
      rows: rows.length,
      earnings: sum('lender_earning'),
      refunds: sum('deposit_refund'),
    );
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
