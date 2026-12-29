import 'package:rental_data/rental_data.dart';

/// What one notification says and where tapping it goes.
class NotificationCopy {
  const NotificationCopy(this.title, this.body, {this.route});

  final String title;
  final String body;

  /// Screen to open, or null when there is nothing to open.
  final String? route;
}

/// Turns the event code of a notification into text. Unknown events still get a readable line, so a
/// new server event never shows a raw code.
NotificationCopy notificationCopy(AppNotification n) {
  final item = n.itemTitle ?? 'your booking';
  final renter = n.role == NotificationRole.renter;
  final booking = n.bookingId;
  final borrowerRoute = booking == null ? null : '/bookings/$booking';
  final renterHandover = booking == null ? null : '/handover/$booking';
  final ownRoute = renter ? '/handover' : borrowerRoute;

  switch (n.event) {
    case 'welcome':
      return const NotificationCopy(
        'Welcome to Rental',
        'Submit your ID once, then you can borrow and lend.',
        route: '/profile',
      );
    case 'booking_requested':
      return renter
          ? NotificationCopy(
              'New request',
              'Someone wants to rent $item. Accept or decline it.',
              route: '/inbox',
            )
          : NotificationCopy(
              'Request sent',
              'The Renter of $item must accept before anything is confirmed.',
              route: borrowerRoute,
            );
    case 'booking_declined':
      return NotificationCopy(
        'Request declined',
        'The request for $item was declined. Nothing was charged.',
        route: ownRoute,
      );
    case 'booking_expired':
      return NotificationCopy(
        'Request expired',
        'Nobody answered the request for $item in time. Nothing was charged.',
        route: ownRoute,
      );
    case 'booking_cancelled':
      return NotificationCopy(
        'Booking cancelled',
        'The booking for $item was cancelled.',
        route: renter ? '/inbox' : borrowerRoute,
      );
    case 'booking_renter_accepted':
      return renter
          ? NotificationCopy(
              'You accepted',
              'Sapati checks both IDs, then the Borrower can pay for $item.',
              route: '/inbox',
            )
          : NotificationCopy(
              'Request accepted',
              'The Renter accepted $item. Sapati checks the order next.',
              route: borrowerRoute,
            );
    case 'booking_awaiting_payment':
      return renter
          ? NotificationCopy(
              'Waiting for payment',
              'The Borrower can now pay for $item.',
              route: '/inbox',
            )
          : NotificationCopy(
              'Pay now',
              'Your booking for $item is approved. Pay Sapati and upload proof.',
              route: booking == null ? null : '/bookings/$booking/pay',
            );
    case 'booking_payment_submitted':
      return NotificationCopy(
        'Payment sent for checking',
        'Sapati is checking the payment for $item.',
        route: renter ? '/inbox' : borrowerRoute,
      );
    case 'booking_payment_verified':
      return renter
          ? NotificationCopy(
              'Payment verified',
              'Hand over $item. Ask the Borrower for the 6-digit code.',
              route: renterHandover,
            )
          : NotificationCopy(
              'Payment verified',
              'Show your handover code when you pick up $item.',
              route: borrowerRoute,
            );
    case 'booking_handed_over':
      return NotificationCopy(
        'Item handed over',
        renter
            ? '$item is with the Borrower now.'
            : 'Confirm you received $item in good condition.',
        route: ownRoute,
      );
    case 'booking_returned':
      return NotificationCopy(
        'Item returned',
        'The return of $item is recorded. Sapati settles the booking next.',
        route: ownRoute,
      );
    case 'booking_completed':
      return NotificationCopy(
        'Booking completed',
        renter
            ? 'Your earning for $item is due. You can rate the Borrower.'
            : 'Your deposit refund for $item is due. You can rate the Renter.',
        route: booking == null ? null : '/reviews/$booking',
      );
    case 'booking_disputed':
      return NotificationCopy(
        'Sapati is reviewing this booking',
        'An issue with $item is open. Sapati will decide; check the booking.',
        route: ownRoute,
      );
    case 'payout_paid':
      return NotificationCopy(
        'Earning paid',
        'Sapati recorded the payout for $item.',
        route: '/earnings',
      );
    case 'refund_paid':
      return NotificationCopy(
        'Deposit refunded',
        'Sapati recorded your deposit refund for $item.',
        route: borrowerRoute,
      );
    case 'reminder_return_tomorrow':
      return NotificationCopy(
        'Return due tomorrow',
        renter
            ? '$item should come back tomorrow.'
            : 'Please return $item tomorrow.',
        route: ownRoute,
      );
    case 'reminder_return_today':
      return NotificationCopy(
        'Return due today',
        renter
            ? '$item should come back today. Record the return with photos.'
            : 'Please return $item today.',
        route: ownRoute,
      );
    case 'reminder_pickup_today':
      return NotificationCopy(
        'Pickup day',
        renter
            ? 'Hand over $item with the Borrower\'s code and ID check.'
            : 'Pick up $item and show your handover code.',
        route: ownRoute,
      );
    case 'reminder_pay_now':
      return NotificationCopy(
        'Payment still open',
        'Pay for $item soon, or the Renter may give the dates to someone else.',
        route: booking == null ? null : '/bookings/$booking/pay',
      );
    case 'reminder_request_expiring':
      return NotificationCopy(
        'Request expires soon',
        'Answer the request for $item before it expires.',
        route: '/inbox',
      );
    case 'review_received':
      return NotificationCopy(
        'New rating',
        'You were rated for $item.',
        route: booking == null ? null : '/reviews/$booking',
      );
    case 'report_reviewed':
      return const NotificationCopy(
        'Report reviewed',
        'Sapati reviewed the report you sent. Thank you.',
      );
    case 'chat_message':
      return NotificationCopy(
        'New message',
        'You have a new message about $item.',
        route: booking == null ? null : '/chat/$booking',
      );
    case 'review_hidden':
      return const NotificationCopy(
        'Review removed',
        'Sapati removed a review you wrote because it broke the terms.',
      );
    case 'gateway_refund_due':
      return NotificationCopy(
        'eSewa payment to refund',
        'An eSewa payment for $item could not be used. Refund it by hand.',
      );
    case 'message_reported':
      return NotificationCopy(
        'Chat message reported',
        'A chat message about $item was reported. Check it in Moderation.',
      );
    case 'complaint_received':
      return const NotificationCopy(
        'Complaint received',
        'Sapati received your complaint. Open it to see its number and the '
            'date of the answer.',
        route: '/complaints',
      );
    case 'complaint_in_review':
      return const NotificationCopy(
        'Complaint in review',
        'An admin is looking at your complaint.',
        route: '/complaints',
      );
    case 'complaint_answered':
      return const NotificationCopy(
        'Complaint answered',
        'Sapati answered your complaint. Open it to read the answer.',
        route: '/complaints',
      );
    case 'complaint_submitted':
      return const NotificationCopy(
        'New complaint',
        'A user sent a complaint. Answer it in the admin panel, Complaints.',
      );
    default:
      return NotificationCopy(
        'Update',
        'There is an update on $item.',
        route: ownRoute,
      );
  }
}
