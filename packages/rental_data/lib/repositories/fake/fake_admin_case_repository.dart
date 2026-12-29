import 'package:rental_core/rental_core.dart' show ListPage;
import '../admin_case_repository.dart';
import 'fake_booking_store.dart';

/// In-memory admin case work on the shared [FakeBookingStore]. Evidence URLs are placeholder
/// images.
class FakeAdminCaseRepository implements AdminCaseRepository {
  FakeAdminCaseRepository({
    FakeBookingStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store
      ..ensureSeeded(DateTime.now())
      ..ensureAdminDemo(DateTime.now())
      ..ensureCaseDemo(DateTime.now());
  }

  final FakeBookingStore store;
  final Duration latency;

  @override
  Future<ListPage<AdminCase>> listCases(
    CaseQueue queue, {
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    return ListPage.part(
      [for (final row in store.listCases(queue.wire)) AdminCase.fromJson(row)],
      after,
      limit,
    );
  }

  @override
  Future<AdminCaseDetail> getCase(String bookingId) async {
    await Future<void>.delayed(latency);
    return AdminCaseDetail.fromJson(store.getCase(bookingId), (path) => path);
  }

  @override
  Future<void> settle(String bookingId) async {
    await Future<void>.delayed(latency);
    store.settle(bookingId);
  }

  @override
  Future<void> resolve({
    required String bookingId,
    required CaseDecision decision,
    required String note,
    int? deductionAmount,
  }) async {
    await Future<void>.delayed(latency);
    store.resolve(
      bookingId,
      decision: decision.wire,
      note: note,
      deduction: deductionAmount,
    );
  }

  @override
  Future<void> resetHandoverCode(
    String bookingId, {
    required String reason,
  }) async {
    await Future<void>.delayed(latency);
    store.resetCode(bookingId, reason: reason);
  }
}
