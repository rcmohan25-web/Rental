import 'package:flutter_test/flutter_test.dart';
import 'package:rental/features/borrower_bookings/application/next_step.dart';
import 'package:rental_data/rental_data.dart';

Booking _with(BookingStatus status, {String? reason}) {
  final seed = FakeData.seedBookings(DateTime(2026, 11, 1)).first;
  return seed.copyWith(status: status, declineReason: reason);
}

void main() {
  test('every status has a next step and only awaiting payment offers Pay', () {
    for (final s in BookingStatus.values) {
      final step = nextStepFor(_with(s));
      expect(step.title, isNotEmpty);
      expect(
        step.action == NextAction.pay,
        s == BookingStatus.awaitingPayment,
        reason: s.wire,
      );
    }
  });

  test('a rejected payment explains why and offers to pay again', () {
    final step = nextStepFor(
      _with(BookingStatus.awaitingPayment),
      payment: PaymentRecord(
        status: PaymentStatus.rejected,
        reference: 'R',
        reason: 'Amount not received',
        submittedAt: DateTime.utc(2026, 11, 2),
      ),
    );
    expect(step.title, 'Payment was not accepted');
    expect(step.message, contains('Amount not received'));
    expect(step.action, NextAction.pay);
  });

  test('an auto-declined request says the dates went to someone else', () {
    final step = nextStepFor(
      _with(BookingStatus.declined, reason: 'dates_taken'),
    );
    expect(step.message, contains('Another request'));
  });

  test('timeline index follows the happy path and ends at -1 for dead ends',
      () {
    expect(timelineIndex(BookingStatus.requested), 0);
    expect(timelineIndex(BookingStatus.paymentVerified), 4);
    expect(timelineIndex(BookingStatus.completed), timelineLabels.length - 1);
    expect(timelineIndex(BookingStatus.cancelled), -1);
  });
}
