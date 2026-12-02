import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/borrower_bookings/application/booking_providers.dart';
import 'package:rental/features/borrower_bookings/presentation/payment_screen.dart';
import 'package:rental/features/explore/application/catalog_providers.dart';
import 'package:rental/shared/image_selector.dart';
import 'package:rental_data/rental_data.dart';

/// A valid 1x1 PNG, so Image.memory has something real to decode.
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _FakeSelector implements ImageSelector {
  @override
  Future<ImageUpload?> pick(
    PhotoSource source, {
    bool frontCamera = false,
  }) async =>
      ImageUpload(bytes: _png);
}

Future<void> _pumpUntil(
  WidgetTester tester,
  bool Function() condition, {
  required String description,
}) async {
  const interval = Duration(milliseconds: 50);
  const maxPumps = 100;
  for (var i = 0; i < maxPumps; i++) {
    if (condition()) return;
    await tester.pump(interval);
  }
  if (!condition()) {
    fail(
      'Timed out after ${maxPumps * interval.inMilliseconds} ms '
      'waiting for $description.',
    );
  }
}

void main() {
  testWidgets('submit stays off until reference, photo and tick are done', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = FakeBookingStore();
    final items = FakeItemRepository();
    final settings = FakeSettingsRepository();
    final bookings = FakeBookingRepository(
      items: items,
      settings: settings,
      clock: () => DateTime(2026, 11, 1),
      store: store,
    );
    final payments = FakeBorrowerPaymentRepository(store: store);
    final b = await tester.runAsync(
      () => bookings.createBookingRequest(
        itemId: 'item-2',
        startDate: DateTime(2026, 11, 10),
        endDate: DateTime(2026, 11, 11),
        idempotencyKey: 'k',
      ),
    );
    if (b == null) fail('Timed out creating the booking for this test.');
    store.replace(b.copyWith(status: BookingStatus.awaitingPayment));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bookingRepositoryProvider.overrideWithValue(bookings),
          borrowerPaymentRepositoryProvider.overrideWithValue(payments),
          imageSelectorProvider.overrideWithValue(_FakeSelector()),
        ],
        child: MaterialApp(home: PaymentScreen(bookingId: b.id)),
      ),
    );

    await _pumpUntil(
      tester,
      () => find.text('Manual payment (prototype)').evaluate().isNotEmpty,
      description: 'the payment form',
    );
    expect(find.text('Manual payment (prototype)'), findsOneWidget);
    await _pumpUntil(
      tester,
      () => find.byType(Checkbox).evaluate().isNotEmpty,
      description: 'the borrower terms checkbox',
    );
    ElevatedButton button() =>
        tester.widget<ElevatedButton>(find.byType(ElevatedButton).last);
    expect(button().onPressed, isNull);

    await tester.enterText(find.byType(TextField), 'ESW-123');
    await tester.tap(find.text('Payment screenshot (tap to add)'));
    final galleryOption = find.text('Choose from gallery');
    await _pumpUntil(
      tester,
      () => galleryOption.hitTestable().evaluate().isNotEmpty,
      description: 'the tappable gallery option',
    );
    await tester.tap(galleryOption);
    await _pumpUntil(
      tester,
      () =>
          find.text('Screenshot added. Tap to replace.').evaluate().isNotEmpty,
      description: 'the selected payment screenshot',
    );
    expect(button().onPressed, isNull, reason: 'terms not ticked yet');

    await tester.tap(find.byType(Checkbox));
    await _pumpUntil(
      tester,
      () => button().onPressed != null,
      description: 'the enabled submit button',
    );
    expect(button().onPressed, isNotNull);

    await tester.tap(find.text('Submit payment proof'));
    await _pumpUntil(
      tester,
      () => find.text('Payment is not open').evaluate().isNotEmpty,
      description: 'the updated booking payment state',
    );
    expect(store.byId(b.id).status, BookingStatus.paymentSubmitted);
  });
}
