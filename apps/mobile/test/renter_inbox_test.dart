import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/renter_inbox/application/inbox_providers.dart';
import 'package:rental/features/renter_inbox/presentation/renter_inbox_screen.dart';
import 'package:rental_data/rental_data.dart';

void main() {
  testWidgets('accepting needs the terms tick and moves the booking on', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final store = FakeBookingStore();
    final bookings = FakeBookingRepository(
      items: FakeItemRepository(),
      settings: FakeSettingsRepository(),
      clock: () => DateTime(2026, 11, 1),
      store: store,
    );
    final request = await bookings.createBookingRequest(
      itemId: 'item-1',
      startDate: DateTime(2026, 11, 20),
      endDate: DateTime(2026, 11, 22),
      idempotencyKey: 'k',
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          renterBookingRepositoryProvider.overrideWithValue(
            FakeRenterBookingRepository(store: store),
          ),
        ],
        child: const MaterialApp(home: RenterInboxScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sony Alpha A7 III Camera'), findsWidgets);
    expect(find.text('From Bikash'), findsWidgets);

    await tester.tap(find.text('Accept').first);
    await tester.pumpAndSettle();
    final accept = find.widgetWithText(ElevatedButton, 'Accept request');
    expect(tester.widget<ElevatedButton>(accept).onPressed, isNull);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(accept);
    await tester.pumpAndSettle();

    expect(store.byId(request.id).status, BookingStatus.renterAccepted);
  });
}
