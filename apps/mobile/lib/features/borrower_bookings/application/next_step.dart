import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

enum NextAction { none, pay, confirmReceipt }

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

/// [receipt] and [settlement] are the handover facts of the booking when they are loaded (null
/// otherwise; the step then falls back to the plain status text).
NextStep nextStepFor(
  Booking b, {
  PaymentRecord? payment,
  ReceiptRecord? receipt,
  SettlementView? settlement,
}) {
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
      if (receipt == null) {
        return NextStep(
          'Confirm receipt',
          'Check the item now. Confirm it is fine, or report a problem so '
              'Sapati knows before you use it. Return it by '
              '${Formatters.date(b.endDate)}.',
          StatusTone.warning,
          action: NextAction.confirmReceipt,
        );
      }
      return NextStep(
        'Item with you',
        'Return it to the Renter by ${Formatters.date(b.endDate)}. The Renter '
            'records the return with photos.',
        StatusTone.info,
      );
    case BookingStatus.returned:
      return NextStep(
        'Return recorded',
        'Sapati checks the return, then your deposit refund of '
            '${Formatters.npr(b.deposit)} becomes due.',
        StatusTone.info,
      );
    case BookingStatus.completed:
      final refund = settlement?.refund;
      final deducted = settlement?.deductionAmount ?? 0;
      if (refund == null) {
        return const NextStep(
          'Completed',
          'This booking is finished.',
          StatusTone.success,
        );
      }
      final deductionText = deducted > 0
          ? ' Sapati deducted ${Formatters.npr(deducted)} from your deposit '
              'after checking the return.'
          : '';
      if (refund.amount == 0) {
        return NextStep(
          'Completed',
          'No refund is due.$deductionText',
          StatusTone.neutral,
        );
      }
      if (refund.status == LedgerStatus.paid) {
        return NextStep(
          'Deposit refunded',
          'Sapati refunded ${Formatters.npr(refund.amount)}'
              '${refund.reference == null ? '' : ' (reference ${refund.reference})'}.'
              '$deductionText',
          StatusTone.success,
        );
      }
      return NextStep(
        'Refund on the way',
        'Sapati owes you ${Formatters.npr(refund.amount)}. It is paid outside '
            'the app (eSewa, Khalti or bank).$deductionText',
        StatusTone.info,
      );
    case BookingStatus.disputed:
      if (settlement?.isOverdue == true && settlement?.returnedAt == null) {
        return const NextStep(
          'Item overdue',
          'The return date has passed. Return the item to the Renter now. '
              'Sapati holds your deposit until this is settled.',
          StatusTone.danger,
        );
      }
      return const NextStep(
        'In dispute',
        'Sapati is checking this booking. Your deposit is held until a '
            'decision.',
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
