import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/explore/application/catalog_providers.dart';
import 'package:rental/features/notifications/application/notification_providers.dart';
import 'package:rental/features/owner_earnings/application/earnings_providers.dart';
import 'package:rental/features/owner_handover_return/application/handover_providers.dart';
import 'package:rental/features/renter_bookings/application/booking_providers.dart';
import 'package:rental/features/renter_bookings/presentation/booking_detail_screen.dart';
import 'package:rental/features/renter_bookings/presentation/renter_bookings_screen.dart';
import 'package:rental/shared/retry.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

/// People with a long history: old rows stay in reach.
Booking _booking(int n, BookingStatus status) => Booking.fromJson({
      ...FakeData.seedBookings(DateTime(2026, 6)).first.toJson(),
      'id': 'many-$n',
      'borrower_id': FakeData.renterId,
      'lender_id': FakeData.ownerPrasantaId,
      'status': status.wire,
      'created_at':
          DateTime.utc(2026).add(Duration(hours: n)).toIso8601String(),
    });

/// 70 bookings. The oldest one is still running, all others are cancelled.
FakeBookingStore _store() {
  final store = FakeBookingStore()..ensureSeeded(DateTime.now(), seed: []);
  // The demo cases would add their own rows.
  store.bookings.clear();
  for (var n = 0; n < 70; n++) {
    store.add(
      _booking(n, n == 0 ? BookingStatus.handedOver : BookingStatus.cancelled),
    );
  }
  return store;
}

ProviderContainer _container(FakeBookingStore store) {
  final c = ProviderContainer(
    retry: retryLostConnection,
    overrides: [
      bookingRepositoryProvider.overrideWithValue(
        FakeBookingRepository(
          items: FakeItemRepository(),
          settings: FakeSettingsRepository(),
          store: store,
        ),
      ),
      handoverBookingsRepositoryProvider
          .overrideWithValue(FakeOwnerBookingRepository(store: store)),
      ownerHandoverRepositoryProvider
          .overrideWithValue(FakeOwnerHandoverRepository(store: store)),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('an old running booking stays in Handovers and opens', () async {
    final c = _container(_store());
    c
      ..listen(handoverBookingsProvider, (_, __) {})
      ..listen(handoverBookingProvider('many-0'), (_, __) {})
      ..listen(handoverBookingProvider('many-69'), (_, __) {});
    final list = await c.read(handoverBookingsProvider.future);
    expect(list.items.map((r) => r.booking.id), contains('many-0'));
    final one = await c.read(handoverBookingProvider('many-0').future);
    expect(one!.booking.id, 'many-0');
    expect(
      await c.read(handoverBookingProvider('many-69').future),
      isNull,
      reason: 'cancelled',
    );
  });

  test('the earning sums do not depend on the loaded rows', () async {
    final store = _store();
    for (var n = 1; n < 61; n++) {
      store.replace(_booking(n, BookingStatus.returned));
    }
    final c = _container(store);
    c
      ..listen(earningsProvider, (_, __) {})
      ..listen(earningTotalsProvider, (_, __) {});
    final page = await c.read(earningsProvider.future);
    expect(page.items, hasLength(ListPage.size));
    expect(page.hasMore, isTrue);
    final totals = await c.read(earningTotalsProvider.future);
    expect(totals.onHold, greaterThanOrEqualTo(page.items.first.amount * 61));
  });

  testWidgets('My bookings: the older ones follow after a tap', (tester) async {
    final c = _container(_store());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(home: RenterBookingsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(c.read(myBookingsProvider).value!.items, hasLength(50));
    await tester.scrollUntilVisible(
      find.text('Show more'),
      1500,
      scrollable: find.byType(Scrollable).last,
      maxScrolls: 100,
    );
    await tester.tap(find.text('Show more'));
    await tester.pumpAndSettle();
    expect(c.read(myBookingsProvider).value!.items, hasLength(70));
    expect(find.text('Show more'), findsNothing);
  });

  testWidgets('a booking older than the list opens', (tester) async {
    final c = _container(_store());
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: const MaterialApp(
          home: BookingDetailScreen(bookingId: 'many-0'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Booking not found'), findsNothing);
    expect(find.text(BookingStatus.handedOver.label), findsWidgets);
  });

  test('notifications go on after the first page', () async {
    final all = [
      for (var i = 0; i < 120; i++)
        AppNotification(
          id: 'n$i',
          event: 'welcome',
          createdAt: DateTime.utc(2026),
        ),
    ];
    final c = ProviderContainer(
      overrides: [
        notificationRepositoryProvider.overrideWithValue(_Many(all)),
      ],
    );
    addTearDown(c.dispose);
    c.listen(notificationsProvider, (_, __) {});
    await c.read(notificationsProvider.future);
    while (c.read(notificationsProvider).value!.hasMore) {
      await c.read(notificationsProvider.notifier).loadMore();
    }
    expect(c.read(notificationsProvider).value!.items, all);
  });
}

class _Many extends FakeNotificationRepository {
  _Many(this.all);

  final List<AppNotification> all;

  @override
  Future<ListPage<AppNotification>> list({
    String? after,
    int limit = ListPage.size,
  }) async =>
      ListPage.part(all, after, limit);
}
