import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// The filter chips of the Orders screen.
enum OrderFilter {
  needsApproval('Needs approval', [BookingStatus.renterAccepted]),
  requested('Requested', [BookingStatus.requested]),
  awaitingPayment('Awaiting payment', [BookingStatus.awaitingPayment]),
  paymentSubmitted('Payment submitted', [BookingStatus.paymentSubmitted]),
  inProgress('In progress', [
    BookingStatus.paymentVerified,
    BookingStatus.handedOver,
    BookingStatus.returned,
    BookingStatus.disputed,
  ]),
  closed('Closed', [
    BookingStatus.completed,
    BookingStatus.declined,
    BookingStatus.expired,
    BookingStatus.cancelled,
  ]);

  const OrderFilter(this.label, this.statuses);

  final String label;
  final List<BookingStatus> statuses;
}

/// Orders for one filter, oldest first. Invalidate to reload.
final adminOrdersProvider =
    FutureProvider.autoDispose.family<List<AdminOrder>, OrderFilter>(
  (ref, filter) => ref
      .watch(adminOrderRepositoryProvider)
      .listOrders(statuses: filter.statuses),
);
