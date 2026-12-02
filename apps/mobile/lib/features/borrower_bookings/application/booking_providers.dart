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
