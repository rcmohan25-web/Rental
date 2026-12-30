import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/explore/application/explore_controller.dart';
import 'package:rental/features/owner_listings/application/listing_providers.dart';
import 'package:rental/features/renter_bookings/application/booking_providers.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import 'support/peer_world.dart';

/// The shorter ways through the app: listing an item step by step, finding an item, and the tabs in each mode.
void main() {
  late FakeListingRepository listings;

  setUp(() => listings = FakeListingRepository());

  PeerWorld world(MarketplaceMode mode) => PeerWorld(
        mode: mode,
        more: [
          listingRepositoryProvider.overrideWithValue(listings),
          prohibitedItemsRepositoryProvider
              .overrideWithValue(FakeProhibitedItemsRepository()),
        ],
      );

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  Future<void> press(WidgetTester tester, String label) async {
    await tester.ensureVisible(find.text(label).last);
    await tester.tap(find.text(label).last);
    await settle(tester);
  }

  Future<void> choose(WidgetTester tester, String label, String value) async {
    await press(tester, label);
    await press(tester, value);
  }

  Future<void> firstStep(WidgetTester tester, {String title = 'Tent'}) async {
    await tester.enterText(field('Title'), title);
    await choose(tester, 'Category', 'Camping gear');
    await choose(tester, 'Condition', 'Good');
    await press(tester, 'Continue');
  }

  testWidgets('a new listing asks for one thing at a time', (tester) async {
    final app = world(MarketplaceMode.managedRental);
    await app.open(tester, '/listings/new');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(field('Price per day (NPR)'), findsNothing);

    // Not further without what this step needs.
    await press(tester, 'Continue');
    expect(find.text('Step 1 of 3'), findsOneWidget);

    await firstStep(tester);
    expect(find.text('Step 2 of 3'), findsOneWidget);
    expect(field('Delivery fee (NPR)'), findsOneWidget);
    await tester.enterText(field('Price per day (NPR)'), '500');
    await tester.enterText(field('Declared value (NPR)'), '15000');

    // Back keeps what was entered.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.text('Tent'), findsOneWidget);
    await press(tester, 'Continue');
    expect(find.text('15000'), findsOneWidget);

    await press(tester, 'Continue');
    expect(find.text('Step 3 of 3'), findsOneWidget);
    await choose(tester, 'Area', 'Lalitpur');
    await tester.enterText(field('Landmark or neighbourhood'), 'Kupondole');
    await press(tester, 'Save as draft');
    expect(listings.items.single.title, 'Tent');
    expect(listings.items.single.dailyPrice, 500);
    expect(listings.items.single.status, ItemStatus.draft);
    await app.close(tester);
  });

  testWidgets('a title that is not allowed is named on the first step', (
    tester,
  ) async {
    final app = world(MarketplaceMode.managedRental);
    await app.open(tester, '/listings/new');
    await firstStep(tester, title: 'Hunting rifle');
    expect(find.text('Step 1 of 3'), findsOneWidget);
    expect(find.textContaining('"rifle" is not allowed'), findsOneWidget);
    await app.close(tester);
  });

  testWidgets('leaving asks only when something would be lost', (tester) async {
    final app = world(MarketplaceMode.managedRental);
    await app.open(tester, '/listings/new');
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    expect(app.location, '/explore');

    await app.open(tester, '/listings/new');
    await tester.enterText(field('Title'), 'Tent');
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await press(tester, 'Stay');
    expect(find.text('Tent'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await settle(tester);
    await press(tester, 'Leave');
    expect(app.location, '/explore');
    await app.close(tester);
  });

  testWidgets('Peer-to-Peer: an asking price and no delivery by Sapati', (
    tester,
  ) async {
    final app = world(MarketplaceMode.peerToPeer);
    await app.open(tester, '/listings/new');
    await firstStep(tester);
    expect(field('Asking price per day (NPR)'), findsOneWidget);
    expect(field('Delivery fee (NPR)'), findsNothing);
    await app.close(tester);
  });

  testWidgets('the tabs say how rentals are arranged now', (tester) async {
    final managed = world(MarketplaceMode.managedRental);
    await managed.open(tester, '/listings');
    expect(find.text('Auto-accept'), findsOneWidget);
    expect(find.text('Messages'), findsNothing);
    await press(tester, 'Handovers');
    expect(managed.location, '/handover');
    await managed.open(tester, '/bookings');
    expect(find.textContaining('in Messages'), findsNothing);
    await managed.close(tester);

    final direct = world(MarketplaceMode.peerToPeer);
    await direct.open(tester, '/listings');
    expect(find.text('Auto-accept'), findsNothing);
    expect(find.text('Requests'), findsOneWidget);
    await press(tester, 'Messages');
    expect(direct.location, '/messages');
    await direct.open(tester, '/bookings');
    await press(tester, 'Open Messages');
    expect(direct.location, '/messages');
    direct.store.add(
      Booking.fromJson({
        ...FakeData.seedBookings(DateTime.now()).first.toJson(),
        'borrower_id': FakeData.renterId,
      }),
    );
    direct.container(tester).invalidate(myBookingsProvider);
    await direct.open(tester, '/bookings');
    await tester.tap(find.textContaining('These bookings continue'));
    await settle(tester);
    expect(direct.location, '/messages');
    await direct.close(tester);
  });

  testWidgets('search: clear, and a category instead of nothing', (
    tester,
  ) async {
    final app = world(MarketplaceMode.managedRental);
    await app.open(tester, '/explore');
    final all = tester.widgetList(find.byType(ItemCard)).length;
    expect(all, greaterThan(3));

    // The words in any order.
    await tester.enterText(find.byType(TextField), 'camera sony');
    await settle(tester);
    expect(find.textContaining('Sony'), findsOneWidget);
    expect(find.byType(ItemCard), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await settle(tester);
    expect(find.byType(ItemCard), findsNWidgets(all));
    expect(find.byTooltip('Clear search'), findsNothing);

    await tester.enterText(find.byType(TextField), 'consoles');
    await settle(tester);
    expect(find.textContaining('No title has "consoles"'), findsOneWidget);
    await press(tester, 'Show Gaming consoles');
    expect(find.byType(ItemCard), findsWidgets);
    expect(find.text('consoles'), findsNothing);

    await tester.enterText(find.byType(TextField), 'zzzz');
    await settle(tester);
    await press(tester, 'Clear search and filters');
    expect(find.byType(ItemCard), findsNWidgets(all));
    expect(find.text('zzzz'), findsNothing);
    await app.close(tester);
  });

  test('a search word finds its category', () {
    expect(categoryFor('camera'), 'Cameras');
    expect(categoryFor('MUSICAL'), 'Musical instruments');
    expect(categoryFor('tools '), 'Tools');
    expect(categoryFor('o'), isNull);
    expect(categoryFor('tent'), isNull);
    expect(categoryFor('sony camera'), isNull);
  });
}
