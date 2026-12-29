import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../explore/application/catalog_providers.dart';

/// Booking id plus status. The status is part of the key so that contact details and the
/// payment record are fetched again when the booking moves on (for example to payment_verified).
typedef BookingKey = ({String id, BookingStatus status});

final renterPaymentRepositoryProvider = Provider<RenterPaymentRepository>(
  (ref) => RentalBackend.renterPayments(),
);

/// How many of the newest bookings "My bookings" follows. "Show more" makes it larger.
class MyBookingsLimit extends Notifier<int> {
  @override
  int build() => ListPage.size;

  void more() => state += ListPage.size;
}

final myBookingsLimitProvider =
    NotifierProvider.autoDispose<MyBookingsLimit, int>(MyBookingsLimit.new);

/// The Renter's bookings, newest first, pushed again whenever one changes.
final myBookingsProvider = StreamProvider.autoDispose<ListPage<Booking>>(
  (ref) => ref
      .watch(bookingRepositoryProvider)
      .watchMyBookings(limit: ref.watch(myBookingsLimitProvider)),
);

/// One booking of the Renter, however old it is, pushed again whenever it changes. Null when there is
/// none with this id.
final myBookingProvider = StreamProvider.autoDispose.family<Booking?, String>(
  (ref, id) => ref.watch(bookingRepositoryProvider).watchMyBooking(id),
);

final latestPaymentProvider =
    FutureProvider.autoDispose.family<PaymentRecord?, BookingKey>(
  (ref, key) =>
      ref.watch(renterPaymentRepositoryProvider).latestPayment(key.id),
);

final bookingContactProvider =
    FutureProvider.autoDispose.family<BookingContact, BookingKey>(
  (ref, key) => ref.watch(renterPaymentRepositoryProvider).contact(key.id),
);

/// The renter terms version snapshotted on the booking.
final renterTermsProvider =
    FutureProvider.autoDispose.family<TermsDocument, String>(
  (ref, bookingId) => ref
      .watch(renterPaymentRepositoryProvider)
      .bookingTerms(bookingId, TermsAudience.renter),
);

/// Fetched only when the Renter taps "Show handover code".
final handoverCodeProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, bookingId) =>
      ref.watch(renterPaymentRepositoryProvider).handoverCode(bookingId),
);

// ---------------------------------------------------------------- Handover, return and settlement
final renterHandoverRepositoryProvider = Provider<RenterHandoverRepository>(
  (ref) => RentalBackend.renterHandover(),
);

/// The Renter's receipt confirmation, null until confirmed.
final receiptProvider =
    FutureProvider.autoDispose.family<ReceiptRecord?, BookingKey>(
  (ref, key) => ref.watch(renterHandoverRepositoryProvider).receipt(key.id),
);

/// Deposit, refund row and Sapati's decision for a returned, disputed or completed booking.
final settlementProvider =
    FutureProvider.autoDispose.family<SettlementView, BookingKey>(
  (ref, key) => ref.watch(renterHandoverRepositoryProvider).settlement(key.id),
);

/// The item name for a booking card. Falls back to "Item" when the item is not public any more.
final itemTitleProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, itemId) async {
    try {
      return (await ref.read(itemRepositoryProvider).getItem(itemId)).title;
    } catch (_) {
      return 'Item';
    }
  },
);
