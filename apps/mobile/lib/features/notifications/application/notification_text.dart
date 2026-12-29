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
  final owner = n.role == NotificationRole.owner;
  final booking = n.bookingId;
  final renterRoute = booking == null ? null : '/bookings/$booking';
  final ownerHandover = booking == null ? null : '/handover/$booking';
  final ownRoute = owner ? '/handover' : renterRoute;

  switch (n.event) {
    case 'welcome':
      return const NotificationCopy(
        'Welcome to Rental',
        'Submit your ID once, then you can borrow and lend.',
        route: '/profile',
      );
    case 'booking_requested':
      return owner
          ? NotificationCopy(
              'New request',
              'Someone wants to rent $item. Accept or decline it.',
              route: '/inbox',
            )
          : NotificationCopy(
              'Request sent',
              'The Owner of $item must accept before anything is confirmed.',
              route: renterRoute,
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
        route: owner ? '/inbox' : renterRoute,
      );
    case 'booking_renter_accepted':
      return owner
          ? NotificationCopy(
              'You accepted',
              'Sapati checks both IDs, then the Renter can pay for $item.',
              route: '/inbox',
            )
          : NotificationCopy(
              'Request accepted',
              'The Owner accepted $item. Sapati checks the order next.',
              route: renterRoute,
            );
    case 'booking_awaiting_payment':
      return owner
          ? NotificationCopy(
              'Waiting for payment',
              'The Renter can now pay for $item.',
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
        route: owner ? '/inbox' : renterRoute,
      );
    case 'booking_payment_verified':
      return owner
          ? NotificationCopy(
              'Payment verified',
              'Hand over $item. Ask the Renter for the 6-digit code.',
              route: ownerHandover,
            )
          : NotificationCopy(
              'Payment verified',
              'Show your handover code when you pick up $item.',
              route: renterRoute,
            );
    case 'booking_handed_over':
      return NotificationCopy(
        'Item handed over',
        owner
            ? '$item is with the Renter now.'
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
        owner
            ? 'Your earning for $item is due. You can rate the Renter.'
            : 'Your deposit refund for $item is due. You can rate the Owner.',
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
        route: renterRoute,
      );
    case 'reminder_return_tomorrow':
      return NotificationCopy(
        'Return due tomorrow',
        owner
            ? '$item should come back tomorrow.'
            : 'Please return $item tomorrow.',
        route: ownRoute,
      );
    case 'reminder_return_today':
      return NotificationCopy(
        'Return due today',
        owner
            ? '$item should come back today. Record the return with photos.'
            : 'Please return $item today.',
        route: ownRoute,
      );
    case 'reminder_pickup_today':
      return NotificationCopy(
        'Pickup day',
        owner
            ? 'Hand over $item with the Renter\'s code and ID check.'
            : 'Pick up $item and show your handover code.',
        route: ownRoute,
      );
    case 'reminder_pay_now':
      return NotificationCopy(
        'Payment still open',
        'Pay for $item soon, or the Owner may give the dates to someone else.',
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
    case 'conversation_message':
      return NotificationCopy(
        'New message',
        'You have a new message about ${n.itemTitle ?? 'a listing'}.',
        route: n.conversationId == null
            ? '/messages'
            : '/conversation/${n.conversationId}',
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
