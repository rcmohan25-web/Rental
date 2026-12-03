import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/renter_earnings/presentation/renter_earnings_screen.dart';
import 'package:rental/features/renter_handover_return/application/handover_providers.dart';
import 'package:rental/features/renter_handover_return/presentation/handover_screen.dart';
import 'package:rental/shared/image_selector.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Build 0.6 (Srijan): handover with evidence and code, and the earnings screen (fake data).
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeSelector implements ImageSelector {
  @override
  Future<ImageUpload?> pick(
    PhotoSource source, {
    bool frontCamera = false,
  }) async =>
      ImageUpload(bytes: _png);
}

Future<void> _pump(WidgetTester tester, Widget screen, FakeBookingStore store) {
  tester.view.physicalSize = const Size(800, 5000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  return tester.pumpWidget(
    ProviderScope(
      overrides: [
        renterHandoverRepositoryProvider.overrideWithValue(
          FakeRenterHandoverRepository(store: store),
        ),
        imageSelectorProvider.overrideWithValue(_FakeSelector()),
      ],
      child: MaterialApp(home: screen),
    ),
  );
}

void main() {
  testWidgets('handover needs photos, checklist and the right code', (
    tester,
  ) async {
    final store = FakeBookingStore();
    await _pump(
      tester,
      const HandoverScreen(bookingId: 'seed-booking-1'),
      store,
    );
    await tester.pumpAndSettle();
    expect(find.text('ID checked by Sapati'), findsOneWidget);

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Take photo').at(0)); // item
    await tap(find.text('Take photo').at(1)); // face
    await tap(find.text('Take photo').at(1)); // ID (the face button is gone)
    for (var i = 0; i < HandoverChecklist.items.length; i++) {
      await tap(find.byType(CheckboxListTile).at(i));
    }

    final right = store.codeFor('seed-booking-1');
    final wrong = right == '111111' ? '222222' : '111111';
    await tester.enterText(find.byType(TextField), wrong);
    await tester.pump();
    await tap(find.text('Record handover'));
    expect(find.text('Wrong code. 4 tries left.'), findsOneWidget);
    expect(store.byId('seed-booking-1').status, BookingStatus.paymentVerified);

    await tester.enterText(find.byType(TextField), right);
    await tester.pump();
    await tap(find.text('Record handover'));
    expect(store.byId('seed-booking-1').status, BookingStatus.handedOver);
    expect(
      store.pickups['seed-booking-1']!.checklist!.values.every((v) => v),
      isTrue,
    );
    expect(find.text('Already handed over'), findsOneWidget);
  });

  testWidgets('earnings show on hold, due and paid totals', (tester) async {
    final store = FakeBookingStore();
    await _pump(tester, const RenterEarningsScreen(), store);
    await tester.pumpAndSettle();
    expect(find.text('Due to you'), findsOneWidget);
    expect(
      find.text(Formatters.npr(store.byId('demo-settled').renterEarning)),
      findsWidgets,
    );
    expect(find.text('Sony Alpha A7 III Camera'), findsOneWidget);
  });
}
