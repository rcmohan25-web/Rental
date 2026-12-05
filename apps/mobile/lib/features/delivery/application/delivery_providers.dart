import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.4: delivery by the Renter. The one place this feature picks its repositories.
/// Owner: Smaran (Borrower side) and Srijan (Renter side), built by Mohan.
final deliveryRepositoryProvider = Provider<DeliveryRepository>(
  (ref) => RentalBackend.delivery(),
);

/// The Borrower's saved address (null when none).
final myAddressProvider = FutureProvider.autoDispose<DeliveryAddress?>(
  (ref) => ref.watch(deliveryRepositoryProvider).myAddress(),
);

/// Delivery details of one booking. Keyed by id and status so it is read again when the booking
/// moves on (the Renter sees the address from payment_verified).
final bookingDeliveryProvider = FutureProvider.autoDispose
    .family<BookingDelivery, ({String id, BookingStatus status})>(
  (ref, key) => ref.watch(deliveryRepositoryProvider).bookingDelivery(key.id),
);

/// Statuses in which the Borrower may still change the delivery address.
bool deliveryAddressEditable(BookingStatus status) =>
    status == BookingStatus.requested ||
    status == BookingStatus.renterAccepted ||
    status == BookingStatus.awaitingPayment;

/// Statuses in which the Renter delivers or collects the item.
bool renterSeesDelivery(BookingStatus status) =>
    status == BookingStatus.paymentVerified ||
    status == BookingStatus.handedOver ||
    status == BookingStatus.returned ||
    status == BookingStatus.disputed;

/// Kathmandu Durbar Square: where the map opens when nothing is pinned yet.
const double kathmanduLat = 27.7043;
const double kathmanduLng = 85.3070;
