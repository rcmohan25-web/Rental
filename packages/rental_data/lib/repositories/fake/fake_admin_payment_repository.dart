import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../../models/models.dart';
import '../admin_payment_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

class FakeAdminPaymentRepository implements AdminPaymentRepository {
  FakeAdminPaymentRepository({
    FakeBookingStore? store,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store
      ..ensureSeeded(DateTime.now())
      ..ensureAdminDemo(DateTime.now());
  }

  final FakeBookingStore store;
  final Duration latency;

  @override
  Future<ListPage<PendingPayment>> listPending({
    String? after,
    int limit = 20,
  }) async {
    await Future<void>.delayed(latency);
    final list = store.bookings
        .where((b) => b.status == BookingStatus.paymentSubmitted)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return ListPage.part(
      [
        for (final b in list)
          PendingPayment(
            bookingId: b.id,
            itemTitle: _title(b.itemId),
            renterName: 'Bikash Thapa',
            channel: store.payments[b.id]?.channel,
            reference: store.payments[b.id]?.reference ?? '',
            proofUrl: 'https://picsum.photos/seed/proof-${b.id}/600/800',
            expectedAmount: b.renterPays,
            submittedAt:
                store.payments[b.id]?.submittedAt ?? DateTime.now().toUtc(),
          ),
      ],
      after,
      limit,
    );
  }

  String _title(String itemId) {
    final matches = FakeData.items.where((i) => i.id == itemId);
    return matches.isEmpty ? 'Item' : matches.first.title;
  }

  Booking _waiting(String bookingId) {
    final b = store.byId(bookingId);
    if (b.status != BookingStatus.paymentSubmitted) {
      throw const AppException('Already changed.', code: 'INVALID_STATE');
    }
    return b;
  }

  @override
  Future<void> verify({
    required String bookingId,
    required int amountReceived,
  }) async {
    await Future<void>.delayed(latency);
    final b = _waiting(bookingId);
    if (amountReceived != b.renterPays) {
      throw const AppException('Wrong amount.', code: 'AMOUNT_MISMATCH');
    }
    final row = store.payments[bookingId];
    if (row != null) {
      row
        ..status = PaymentStatus.verified
        ..amountReceived = amountReceived;
    }
    store.handoverCodes[bookingId] = store.codeFor(bookingId);
    store.replace(b.copyWith(status: BookingStatus.paymentVerified));
  }

  @override
  Future<void> reject({
    required String bookingId,
    required String reason,
  }) async {
    await Future<void>.delayed(latency);
    if (reason.trim().isEmpty) {
      throw const AppException('Reason needed.', code: 'REASON_REQUIRED');
    }
    final b = _waiting(bookingId);
    store.payments[bookingId]
      ?..status = PaymentStatus.rejected
      ..reason = reason.trim();
    store.replace(b.copyWith(status: BookingStatus.awaitingPayment));
  }
}
