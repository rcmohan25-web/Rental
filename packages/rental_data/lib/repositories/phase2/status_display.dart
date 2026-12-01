import 'package:rental_core/rental_core.dart' show StatusTone;

import '../../models/models.dart';

/// One label and tone per booking status, shared by the mobile app and the admin panel.
extension BookingStatusDisplay on BookingStatus {
  String get label => switch (this) {
        BookingStatus.requested => 'Requested',
        BookingStatus.declined => 'Declined',
        BookingStatus.expired => 'Expired',
        BookingStatus.cancelled => 'Cancelled',
        BookingStatus.renterAccepted => 'Accepted, waiting for Sapati',
        BookingStatus.awaitingPayment => 'Awaiting payment',
        BookingStatus.paymentSubmitted => 'Payment submitted',
        BookingStatus.paymentVerified => 'Payment verified',
        BookingStatus.handedOver => 'Handed over',
        BookingStatus.returned => 'Returned',
        BookingStatus.completed => 'Completed',
        BookingStatus.disputed => 'In dispute',
      };

  StatusTone get tone => switch (this) {
        BookingStatus.requested ||
        BookingStatus.renterAccepted ||
        BookingStatus.paymentSubmitted =>
          StatusTone.warning,
        BookingStatus.awaitingPayment ||
        BookingStatus.handedOver ||
        BookingStatus.returned =>
          StatusTone.info,
        BookingStatus.paymentVerified ||
        BookingStatus.completed =>
          StatusTone.success,
        BookingStatus.declined ||
        BookingStatus.cancelled ||
        BookingStatus.disputed =>
          StatusTone.danger,
        BookingStatus.expired => StatusTone.neutral,
      };
}
