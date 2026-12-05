import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/agreement/application/agreement_providers.dart';
import 'package:rental/features/agreement/presentation/agreement_screen.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.7 on the phone: the rental agreement screen.
Booking _booking(String id, BookingStatus status) {
  final now = DateTime.utc(2026, 12, 6, 9);
  return Booking(
    id: id,
    itemId: 'item-1',
    lenderId: FakeData.lenderAayushId,
    borrowerId: FakeData.borrowerId,
    startDate: DateTime(2026, 12, 10),
    endDate: DateTime(2026, 12, 11),
    status: status,
    days: 2,
    dailyPrice: 1000,
    declaredValue: 20000,
    rentalFee: 2000,
    deposit: 4000,
    commissionRateBps: 1000,
    depositRateBps: 2000,
    commissionAmount: 200,
    renterEarning: 1800,
    termsVersionIds: const ['g', 'b', 'r'],
    createdAt: now,
    updatedAt: now,
  );
}

Future<void> _pump(WidgetTester tester, FakeAgreementRepository repo) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [agreementRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: AppTheme.light,
        home: const AgreementScreen(bookingId: 'b1'),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  test('the agreement exists from payment verified on', () {
    expect(agreementAvailable(BookingStatus.awaitingPayment), isFalse);
    expect(agreementAvailable(BookingStatus.paymentSubmitted), isFalse);
    expect(agreementAvailable(BookingStatus.paymentVerified), isTrue);
    expect(agreementAvailable(BookingStatus.completed), isTrue);
  });

  testWidgets('not ready before payment', (tester) async {
    final store = FakeBookingStore()
      ..add(_booking('b1', BookingStatus.awaitingPayment));
    await _pump(tester, FakeAgreementRepository(store: store));
    expect(find.text('Not ready yet'), findsOneWidget);
  });

  testWidgets('shows both parties, the total and the PDF actions', (
    tester,
  ) async {
    final store = FakeBookingStore()
      ..add(_booking('b1', BookingStatus.paymentVerified));
    await _pump(tester, FakeAgreementRepository(store: store));
    expect(find.text('Demo Renter Shrestha'), findsOneWidget);
    expect(find.text('Demo Borrower'), findsOneWidget);
    expect(find.text(Formatters.npr(6000)), findsOneWidget);
    expect(find.text('Print or save PDF'), findsOneWidget);
    expect(find.text('Share PDF'), findsOneWidget);
    expect(find.text('Check a printed copy'), findsOneWidget);
  });
}
