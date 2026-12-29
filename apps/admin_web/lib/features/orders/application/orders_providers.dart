import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// The filter chips of the Orders screen.
enum OrderFilter {
  needsApproval('Needs approval', [BookingStatus.ownerAccepted]),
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

/// Orders for one filter: what waits longest first, closed ones newest first. Invalidate to
/// reload.
final adminOrdersProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AdminOrder>, ListPage<AdminOrder>, OrderFilter>(
  (filter) => PagedNotifier((ref) {
    final repo = ref.watch(adminOrderRepositoryProvider);
    return (after) => repo.listOrders(
          statuses: filter.statuses,
          newestFirst: filter == OrderFilter.closed,
          after: after,
        );
  }),
);
