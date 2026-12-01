import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../admin_order_repository.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

class FakeAdminOrderRepository implements AdminOrderRepository {
  FakeAdminOrderRepository({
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
  Future<List<AdminOrder>> listOrders({List<BookingStatus>? statuses}) async {
    await Future<void>.delayed(latency);
    final list = store.bookings
        .where((b) => statuses == null || statuses.contains(b.status))
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return [for (final b in list) _toOrder(b)];
  }

  AdminOrder _toOrder(Booking b) {
    final matches = FakeData.items.where((i) => i.id == b.itemId);
    final item = matches.isEmpty ? null : matches.first;
    final row = store.payments[b.id];
    return AdminOrder(
      booking: b,
      itemTitle: item?.title ?? 'Item',
      lenderName: item?.lenderFirstName ?? 'Renter',
      borrowerName: 'Bikash Thapa',
      lenderKyc: KycStatus.verified,
      borrowerKyc: KycStatus.verified,
      payment: row == null
          ? null
          : AdminPaymentInfo(
              status: row.status,
              channel: row.channel,
              reference: row.reference,
              proofPath: 'fake/proof.jpg',
              amountReceived: row.amountReceived,
              reason: row.reason,
              submittedAt: row.submittedAt,
            ),
    );
  }

  @override
  Future<void> approve(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    if (b.status != BookingStatus.renterAccepted) {
      throw const AppException('Already changed.', code: 'INVALID_STATE');
    }
    store.replace(b.copyWith(status: BookingStatus.awaitingPayment));
  }

  @override
  Future<void> decline(String bookingId, {required String reason}) async {
    await Future<void>.delayed(latency);
    if (reason.trim().isEmpty) {
      throw const AppException('Reason needed.', code: 'REASON_REQUIRED');
    }
    final b = store.byId(bookingId);
    if (b.status != BookingStatus.renterAccepted) {
      throw const AppException('Already changed.', code: 'INVALID_STATE');
    }
    store.replace(
      b.copyWith(status: BookingStatus.cancelled, declineReason: reason.trim()),
    );
  }
}
