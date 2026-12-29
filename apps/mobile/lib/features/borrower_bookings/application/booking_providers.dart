import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../explore/application/catalog_providers.dart';

/// Booking id plus status. The status is part of the key so that contact details and the
/// payment record are fetched again when the booking moves on (for example to payment_verified).
typedef BookingKey = ({String id, BookingStatus status});

final borrowerPaymentRepositoryProvider = Provider<BorrowerPaymentRepository>(
  (ref) => RentalBackend.borrowerPayments(),
);

/// The Borrower's bookings, newest first, pushed again whenever one changes.
final myBookingsProvider = StreamProvider.autoDispose<List<Booking>>(
  (ref) => ref.watch(bookingRepositoryProvider).watchMyBookings(),
);

final latestPaymentProvider =
    FutureProvider.autoDispose.family<PaymentRecord?, BookingKey>(
  (ref, key) =>
      ref.watch(borrowerPaymentRepositoryProvider).latestPayment(key.id),
);

final bookingContactProvider =
    FutureProvider.autoDispose.family<BookingContact, BookingKey>(
  (ref, key) => ref.watch(borrowerPaymentRepositoryProvider).contact(key.id),
);

/// The borrower terms version snapshotted on the booking.
final borrowerTermsProvider =
    FutureProvider.autoDispose.family<TermsDocument, String>(
  (ref, bookingId) => ref
      .watch(borrowerPaymentRepositoryProvider)
      .bookingTerms(bookingId, TermsAudience.borrower),
);

/// Fetched only when the Borrower taps "Show handover code".
final handoverCodeProvider = FutureProvider.autoDispose.family<String, String>(
  (ref, bookingId) =>
      ref.watch(borrowerPaymentRepositoryProvider).handoverCode(bookingId),
);

// ---------------------------------------------------------------- Handover, return and settlement
final borrowerHandoverRepositoryProvider = Provider<BorrowerHandoverRepository>(
  (ref) => RentalBackend.borrowerHandover(),
);

/// The Borrower's receipt confirmation, null until confirmed.
final receiptProvider =
    FutureProvider.autoDispose.family<ReceiptRecord?, BookingKey>(
  (ref, key) => ref.watch(borrowerHandoverRepositoryProvider).receipt(key.id),
);

/// Deposit, refund row and Sapati's decision for a returned, disputed or completed booking.
final settlementProvider =
    FutureProvider.autoDispose.family<SettlementView, BookingKey>(
  (ref, key) =>
      ref.watch(borrowerHandoverRepositoryProvider).settlement(key.id),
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
