import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental/features/renter_listings/application/listing_providers.dart';
import 'package:rental/features/renter_listings/routes.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The list of things that cannot be listed, on the listing form.

const _photo = ListingPhoto.stored(path: 'u/p.jpg', url: 'https://x.test/p');

class _Broken extends FakeProhibitedItemsRepository {
  @override
  Future<ProhibitedItems> list() async =>
      throw const AppException('No connection.', code: 'NETWORK');
}

Future<FakeListingRepository> _openDraft(
  WidgetTester tester,
  FakeProhibitedItemsRepository app,
) async {
  tester.view.physicalSize = const Size(1000, 3200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final listings =
      FakeListingRepository(prohibited: FakeProhibitedItemsRepository());
  final draft = await tester.runAsync(
    () => listings.createListing(
      const ListingInput(
        title: 'Hunting rifle',
        description: '',
        category: 'Other',
        condition: 'Good',
        declaredValue: 15000,
        dailyPrice: 500,
        pickupArea: 'Kupondole, Lalitpur',
        exactAddress: '',
        photos: [_photo],
        publish: false,
      ),
    ),
  );
  final router = GoRouter(
    initialLocation: '/listings/${draft!.id}/edit',
    routes: renterListingsRoutes,
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        listingRepositoryProvider.overrideWithValue(listings),
        prohibitedItemsRepositoryProvider.overrideWithValue(app),
      ],
      child: MaterialApp.router(routerConfig: router),
    ),
  );
  await tester.pumpAndSettle();
  return listings;
}

void main() {
  testWidgets('publishing names the word and the group', (tester) async {
    final repo = await _openDraft(tester, FakeProhibitedItemsRepository());
    await tester.tap(find.text('Save and publish'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('"rifle" is not allowed in a title'),
      findsOneWidget,
    );
    expect(repo.items.single.status, ItemStatus.draft);
  });

  testWidgets('without the list, the server still refuses', (tester) async {
    final repo = await _openDraft(tester, _Broken());
    await tester.tap(find.text('Save and publish'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot be published'), findsOneWidget);
    expect(repo.items.single.status, ItemStatus.draft);
  });

  testWidgets('the form opens the list, called a draft', (tester) async {
    await _openDraft(tester, FakeProhibitedItemsRepository());
    await tester.tap(find.text('What you cannot list'));
    await tester.pumpAndSettle();
    expect(find.text('Weapons and ammunition'), findsOneWidget);
    expect(find.text('Drones'), findsNothing);
    expect(find.text(HonestyTexts.prohibitedItemsDraft), findsOneWidget);
  });
}
