import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/chat/application/chat_providers.dart';
import 'package:rental/features/chat/presentation/chat_screen.dart';
import 'package:rental/features/gateway_payment/application/gateway_providers.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Builds 1.3 to 1.5 on the phone: the eSewa form page and the chat with masking.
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

/// The fake chat answers through Future.delayed and an async* stream: give the timers, the stream and the
/// provider a few frames (pumpAndSettle would wait on the loading spinner).
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

void main() {
  test('the eSewa page posts every signed field, escaped', () {
    const checkout = GatewayCheckout(
      intentId: 'i1',
      bookingId: 'b1',
      amount: 6000,
      transactionUuid: 'RNT-1',
      formUrl: 'https://rc-epay.esewa.com.np/api/epay/main/v2/form',
      fields: {'total_amount': '6000', 'signature': 'a"b<c>'},
      successUrl: 'https://rental.sapati.com/esewa/success',
      failureUrl: 'https://rental.sapati.com/esewa/failure',
      testMode: true,
    );
    final html = esewaFormHtml(checkout);
    expect(html, contains('name="total_amount" value="6000"'));
    expect(html, contains('value="a&quot;b&lt;c&gt;"'));
    expect(html, contains('action="https://rc-epay.esewa.com.np'));
  });

  testWidgets('chat: masked before payment, message shown', (tester) async {
    final store = FakeBookingStore()
      ..add(_booking('b1', BookingStatus.requested));
    final repo = FakeChatRepository(store: store);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [chatRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(home: ChatScreen(bookingId: 'b1')),
      ),
    );
    await _settle(tester);
    expect(find.text(HonestyTexts.chatMasking), findsOneWidget);
    expect(find.text('No messages yet'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Call me 9812345678');
    await tester.tap(find.byTooltip('Send'));
    await _settle(tester);
    expect(find.text('Call me [number hidden]'), findsOneWidget);
  });
}
