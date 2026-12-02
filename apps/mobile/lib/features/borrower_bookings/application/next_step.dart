import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

enum NextAction { none, pay }

/// What the Borrower should do next, in plain words. Pure logic, unit tested.
class NextStep {
  const NextStep(
    this.title,
    this.message,
    this.tone, {
    this.action = NextAction.none,
  });

  final String title;
  final String message;
  final StatusTone tone;
  final NextAction action;
}

NextStep nextStepFor(Booking b, {PaymentRecord? payment}) {
  switch (b.status) {
    case BookingStatus.requested:
      return const NextStep(
        'Waiting for the Renter',
        'The Renter must accept first. Nothing has been charged.',
        StatusTone.info,
      );
    case BookingStatus.renterAccepted:
      return const NextStep(
        'Waiting for Sapati',
        'An admin checks both IDs, then payment opens here.',
        StatusTone.info,
      );
    case BookingStatus.awaitingPayment:
      if (payment != null && payment.status == PaymentStatus.rejected) {
        return NextStep(
          'Payment was not accepted',
          'Reason: ${payment.reason ?? 'see Sapati support'}. '
              'Pay again and upload a correct proof.',
          StatusTone.danger,
          action: NextAction.pay,
        );
      }
      return NextStep(
        'Pay now',
        'Pay ${Formatters.npr(b.borrowerPays)} (fee plus refundable deposit) '
            'to Sapati and upload your proof.',
        StatusTone.warning,
        action: NextAction.pay,
      );
    case BookingStatus.paymentSubmitted:
      return const NextStep(
        'Payment under review',
        'An admin is checking your payment. You will be notified.',
        StatusTone.info,
      );
    case BookingStatus.paymentVerified:
      return const NextStep(
        'Collect the item',
        'Meet the Renter. Show your handover code only when you receive the item.',
        StatusTone.success,
      );
    case BookingStatus.handedOver:
      return const NextStep(
        'Item with you',
        'Return it on time. Receipt confirmation opens in the next build.',
        StatusTone.info,
      );
    case BookingStatus.returned:
      return const NextStep(
        'Return recorded',
        'Sapati checks the return, then your deposit is settled.',
        StatusTone.info,
      );
    case BookingStatus.completed:
      return const NextStep(
        'Completed',
        'This booking is finished.',
        StatusTone.success,
      );
    case BookingStatus.disputed:
      return const NextStep(
        'In dispute',
        'Sapati is looking at this booking.',
        StatusTone.danger,
      );
    case BookingStatus.declined:
      return NextStep(
        'Declined',
        b.declineReason == 'dates_taken'
            ? 'Another request for these dates was accepted first.'
            : (b.declineReason ?? 'The Renter declined this request.'),
        StatusTone.danger,
      );
    case BookingStatus.cancelled:
      return NextStep(
        'Cancelled',
        b.declineReason ?? 'This booking was cancelled.',
        StatusTone.neutral,
      );
    case BookingStatus.expired:
      return const NextStep(
        'Expired',
        'The Renter did not answer in time. You can send a new request.',
        StatusTone.neutral,
      );
  }
}

/// Position of a status on the happy path, or -1 for a status that ended the booking.
int timelineIndex(BookingStatus s) => switch (s) {
      BookingStatus.requested => 0,
      BookingStatus.renterAccepted => 1,
      BookingStatus.awaitingPayment => 2,
      BookingStatus.paymentSubmitted => 3,
      BookingStatus.paymentVerified => 4,
      BookingStatus.handedOver => 5,
      BookingStatus.returned || BookingStatus.disputed => 6,
      BookingStatus.completed => 7,
      BookingStatus.declined ||
      BookingStatus.cancelled ||
      BookingStatus.expired =>
        -1,
    };

const List<String> timelineLabels = [
  'Requested',
  'Renter accepted',
  'Payment open',
  'Payment submitted',
  'Payment verified',
  'Handed over',
  'Returned',
  'Completed',
];
