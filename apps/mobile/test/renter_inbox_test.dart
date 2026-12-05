import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/profile_kyc/application/profile_providers.dart';
import 'package:rental/features/renter_inbox/application/inbox_providers.dart';
import 'package:rental/features/renter_inbox/presentation/renter_inbox_screen.dart';
import 'package:rental_data/rental_data.dart';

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
  fail(
    'Timed out after ${maxPumps * interval.inMilliseconds} ms '
    'waiting for $description.',
  );
}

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
    final request = await tester.runAsync(
      () => bookings.createBookingRequest(
        itemId: 'item-1',
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 22),
        idempotencyKey: 'k',
      ),
    );
    if (request == null) {
      fail('Timed out creating the booking for this test.');
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          renterBookingRepositoryProvider.overrideWithValue(
            FakeRenterBookingRepository(store: store),
          ),
          profileRepositoryProvider.overrideWithValue(
            _VerifiedProfileRepository(),
          ),
        ],
        child: const MaterialApp(home: RenterInboxScreen()),
      ),
    );

    await _pumpUntil(
      tester,
      () => find.text('Sony Alpha A7 III Camera').evaluate().isNotEmpty,
      description: 'the renter inbox request',
    );
    expect(find.text('Sony Alpha A7 III Camera'), findsWidgets);
    expect(find.text('From Bikash'), findsWidgets);

    await tester.tap(find.text('Accept').first);
    await _pumpUntil(
      tester,
      () => find.text('Accept request').evaluate().isNotEmpty,
      description: 'the accept terms sheet',
    );

    final accept = find.widgetWithText(ElevatedButton, 'Accept request');
    expect(accept, findsOneWidget);
    expect(tester.widget<ElevatedButton>(accept).onPressed, isNull);

    final checkbox = find.byType(Checkbox);
    tester.widget<Checkbox>(checkbox).onChanged!(true);
    await _pumpUntil(
      tester,
      () => tester.widget<ElevatedButton>(accept).onPressed != null,
      description: 'the enabled Accept request button',
    );

    tester.widget<ElevatedButton>(accept).onPressed!();
    await _pumpUntil(
      tester,
      () => store.byId(request.id).status == BookingStatus.renterAccepted,
      description: 'the booking to move to renterAccepted',
    );

    expect(store.byId(request.id).status, BookingStatus.renterAccepted);
  });
}

class _VerifiedProfileRepository implements ProfileRepository {
  @override
  Future<Profile> getMyProfile() async => Profile(
        id: 'renter-test',
        fullName: 'Prasanta Renter',
        firstName: 'Prasanta',
        phone: '9800000000',
        role: UserRole.user,
        kycStatus: KycStatus.verified,
        createdAt: DateTime(2024),
      );

  @override
  Future<Profile> updateMyProfile({
    required String fullName,
    String? phone,
    Area? area,
  }) async =>
      throw UnimplementedError();

  @override
  Future<String> setMyPhone(String phone) async => throw UnimplementedError();
}
