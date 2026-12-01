import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_admin/features/orders/presentation/orders_screen.dart';
import 'package:rental_admin/features/payments/presentation/payments_screen.dart';
import 'package:rental_admin/features/shell/application/admin_providers.dart';
import 'package:rental_data/rental_data.dart';

void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
}

Future<void> _pump(
  WidgetTester tester,
  Widget screen,
  List<Override> overrides,
) async {
  _tall(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: screen)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('approving an order moves it to awaiting payment', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(tester, const OrdersScreen(), [
      adminOrderRepositoryProvider.overrideWithValue(
        FakeAdminOrderRepository(store: store),
      ),
    ]);
    expect(find.text('Canon EOS 90D with 18-135mm lens'), findsOneWidget);

    await tester.tap(find.text('Approve order'));
    await tester.pumpAndSettle();

    expect(find.text('No orders here'), findsOneWidget);
    expect(store.byId('demo-accepted').status, BookingStatus.awaitingPayment);
  });

  testWidgets('verifying a payment creates the handover code', (tester) async {
    final store = FakeBookingStore();
    await _pump(tester, const PaymentsScreen(), [
      adminPaymentRepositoryProvider.overrideWithValue(
        FakeAdminPaymentRepository(store: store),
      ),
    ]);
    expect(find.text('Epson Full HD Projector'), findsOneWidget);

    await tester.tap(find.text('Verify payment'));
    await tester.pumpAndSettle();

    expect(find.text('No payments waiting'), findsOneWidget);
    expect(store.byId('demo-paid').status, BookingStatus.paymentVerified);
    expect(store.handoverCodes['demo-paid'], matches(r'^\d{6}$'));
  });

  test('the admin fakes refuse a wrong amount and an empty reason', () async {
    final store = FakeBookingStore();
    final repo = FakeAdminPaymentRepository(store: store);
    await expectLater(
      repo.verify(bookingId: 'demo-paid', amountReceived: 1),
      throwsA(isA<Exception>()),
    );
    await expectLater(
      repo.reject(bookingId: 'demo-paid', reason: ' '),
      throwsA(isA<Exception>()),
    );
    expect(store.byId('demo-paid').status, BookingStatus.paymentSubmitted);
  });
}
