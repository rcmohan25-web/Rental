import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/borrower_bookings/application/booking_providers.dart';
import 'package:rental/features/borrower_bookings/application/next_step.dart';
import 'package:rental/features/borrower_bookings/presentation/widgets/handover_cards.dart';
import 'package:rental_data/rental_data.dart';

/// Build 0.6 (Smaran): receipt confirmation, refund status and the Phase 3 next steps.
Booking _mine(BookingStatus status) {
  final seed = FakeData.seedBookings(DateTime.now()).first;
  return Booking.fromJson({
    ...seed.toJson(),
    'id': 'b-phase3',
    'borrower_id': FakeData.borrowerId,
    'status': status.wire,
  });
}

SettlementView _settled({required String status, int amount = 32000}) =>
    SettlementView.fromJson({
      'status': 'completed',
      'deposit_amount': 32000,
      'decision': amount == 32000 ? null : 'deduct',
      'deduction_amount': amount == 32000 ? null : 32000 - amount,
      'entries': [
        {
          'id': 'l1',
          'kind': 'deposit_refund',
          'amount': amount,
          'status': status,
          'reference': status == 'paid' ? 'ESW-7' : null,
        },
      ],
    });

void main() {
  test('handed over: confirm receipt first, then return by the end date', () {
    final b = _mine(BookingStatus.handedOver);
    expect(nextStepFor(b).action, NextAction.confirmReceipt);
    final after = nextStepFor(
      b,
      receipt: ReceiptRecord(conditionOk: true, confirmedAt: DateTime.now()),
    );
    expect(after.action, NextAction.none);
    expect(after.title, 'Item with you');
  });

  test('completed: refund due, refunded, or nothing left after a deduction',
      () {
    final b = _mine(BookingStatus.completed);
    expect(
      nextStepFor(b, settlement: _settled(status: 'due')).title,
      'Refund on the way',
    );
    final paid = nextStepFor(b, settlement: _settled(status: 'paid'));
    expect(paid.title, 'Deposit refunded');
    expect(paid.message, contains('ESW-7'));
    final kept =
        nextStepFor(b, settlement: _settled(status: 'paid', amount: 0));
    expect(kept.message, contains('No refund is due'));
    expect(kept.message, contains('deducted'));
  });

  testWidgets('the Borrower reports a problem at receipt', (tester) async {
    final store = FakeBookingStore()
      ..ensureSeeded(DateTime.now())
      ..add(_mine(BookingStatus.handedOver));
    final repo = FakeBorrowerHandoverRepository(store: store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [borrowerHandoverRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: ReceiptCard(booking: store.byId('b-phase3')),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Item is fine'), findsOneWidget);

    await tester.tap(find.text('Report a problem'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Charger missing');
    await tester.tap(find.text('Send report'));
    await tester.pumpAndSettle();

    expect(find.text('You reported a problem'), findsOneWidget);
    expect(store.receipts['b-phase3']!.ok, isFalse);
    expect(store.receipts['b-phase3']!.note, 'Charger missing');
  });
}
