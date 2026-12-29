import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:rental/features/agreement/application/agreement_providers.dart';
import 'package:rental/features/chat/application/chat_providers.dart';
import 'package:rental/features/delivery/application/delivery_providers.dart';
import 'package:rental/features/gateway_payment/application/gateway_providers.dart';
import 'package:rental/features/owner_handover_return/application/handover_providers.dart';
import 'package:rental/features/owner_inbox/application/inbox_providers.dart';
import 'package:rental/features/owner_listings/application/listing_providers.dart';
import 'package:rental/features/profile_kyc/application/profile_providers.dart';
import 'package:rental/features/renter_bookings/application/booking_providers.dart';
import 'package:rental/features/reviews/application/review_providers.dart';
import 'package:rental_data/rental_data.dart';

import '../../../packages/rental_core/test/support/accessibility.dart';
import 'support/peer_world.dart';

/// A small phone. The long one shows a whole page at once, because only what is on the screen can be checked.
const _phone = Size(360, 740);
const _longPhone = Size(360, 4000);

/// Every screen of the app, from the router itself: a new screen is checked without a change here.
/// `:id` stands for one booking in every state, so that each card and button is seen.
List<String> _addresses(List<String> paths) => [
      for (final path in paths)
        if (path.startsWith('/item-details/'))
          '/item-details/item-1'
        else if (path.startsWith('/messages/new/'))
          '/messages/new/item-3'
        else if (path.startsWith('/conversation/'))
          '/conversation/fake-conversation-1'
        else if (path.startsWith('/listings/:id'))
          '/listings/$_listing/edit'
        else if (path == '/bookings/:id' || path == '/handover/:id')
          for (final s in BookingStatus.values)
            path.replaceFirst(':id', 'in-${s.name}')
        else if (path.contains('/:id/pay') || path.startsWith('/pay/'))
          path.replaceFirst(':id', 'in-awaitingPayment')
        else if (path.contains('/return') || path.contains('/damage'))
          path.replaceFirst(':id', 'in-handedOver')
        else if (path.startsWith('/reviews/'))
          '/reviews/in-completed'
        else if (path.contains('/:id'))
          path.replaceFirst(':id', 'in-paymentVerified')
        else
          path,
    ];

PeerWorld _world(
  MarketplaceMode mode,
  Size size,
  FakeListingRepository listings,
) {
  final more = <Override>[];
  final world = PeerWorld(mode: mode, more: more, size: size);
  final store = world.store..ensureSeeded(DateTime.now(), seed: []);
  final example = FakeData.seedBookings(DateTime.now()).first.toJson();
  for (final (n, status) in BookingStatus.values.indexed) {
    store.add(
      Booking.fromJson({
        ...example,
        'id': 'in-${status.name}',
        'borrower_id': FakeData.renterId,
        'lender_id': FakeData.ownerPrasantaId,
        'status': status.wire,
        'created_at':
            DateTime.now().subtract(Duration(hours: n)).toIso8601String(),
      }),
    );
  }
  more.addAll([
    ownerBookingRepositoryProvider
        .overrideWithValue(FakeOwnerBookingRepository(store: store)),
    handoverBookingsRepositoryProvider
        .overrideWithValue(FakeOwnerBookingRepository(store: store)),
    ownerHandoverRepositoryProvider
        .overrideWithValue(FakeOwnerHandoverRepository(store: store)),
    renterHandoverRepositoryProvider
        .overrideWithValue(FakeRenterHandoverRepository(store: store)),
    renterPaymentRepositoryProvider
        .overrideWithValue(FakeRenterPaymentRepository(store: store)),
    chatRepositoryProvider.overrideWithValue(FakeChatRepository(store: store)),
    agreementRepositoryProvider
        .overrideWithValue(FakeAgreementRepository(store: store)),
    deliveryRepositoryProvider
        .overrideWithValue(FakeDeliveryRepository(store: store)),
    gatewayRepositoryProvider
        .overrideWithValue(FakeGatewayPaymentRepository(store: store)),
    reviewRepositoryProvider
        .overrideWithValue(FakeReviewRepository(store: store)),
    listingRepositoryProvider.overrideWithValue(listings),
    kycRepositoryProvider.overrideWithValue(
      FakeKycRepository(
        store: FakeIdentityStore(
          accounts: [
            FakeAccount(
              id: FakeData.renterId,
              email: 'test@example.test',
              password: 'secret-password',
              fullName: 'Test Person',
            ),
          ],
          currentUserId: FakeData.renterId,
        ),
      ),
    ),
  ]);
  return world;
}

/// The listing that the edit form opens.
late String _listing;

/// Screens only a signed-out person sees.
const _signedOut = ['/welcome', '/login', '/sign-up', '/onboarding'];

void main() {
  setUpAll(() async {
    await loadAppFonts();
    // The map keeps its pictures in a folder of the phone.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => Directory.systemTemp.path,
    );
  });

  Future<Map<String, List<String>>> visit(
    WidgetTester tester,
    MarketplaceMode mode,
    Size size,
    Future<List<String>> Function() check, {
    double textScale = 1,
  }) async {
    showOn(tester, size, textScale: textScale);
    final found = <String, List<String>>{};
    final listings = FakeListingRepository();
    await tester.runAsync(() async {
      for (final publish in [true, false]) {
        final item = await listings.createListing(
          ListingInput(
            title: 'Trekking tent for four people with a second roof',
            description: 'Waterproof.',
            category: 'Camping gear',
            condition: 'Good',
            declaredValue: 15000,
            dailyPrice: 1500,
            pickupArea: 'Kupondole, Lalitpur',
            exactAddress: 'Kupondole 3',
            photos: const [
              ListingPhoto.stored(path: 'u/p.jpg', url: 'https://x.test/p.jpg'),
            ],
            publish: publish,
          ),
        );
        if (publish) _listing = item.id;
      }
    });
    final world = _world(mode, size, listings);
    // Written before the mode was switched, if it was.
    world.mode = MarketplaceMode.peerToPeer;
    await world.write(tester, 'Is the camera free on Friday?');
    world.mode = mode;
    await world.start(tester);
    found['start'] = layoutProblems(tester);
    for (final path in _addresses(screenPaths(world.router))) {
      if (path == '/splash' || _signedOut.contains(path)) continue;
      await world.openFirst(tester, path);
      found[path] = await check();
    }
    await world.close(tester);
    return found..removeWhere((_, problems) => problems.isEmpty);
  }

  String report(Map<String, List<String>> found) => [
        for (final MapEntry(:key, :value) in found.entries)
          '$key\n  ${value.join('\n  ')}',
      ].join('\n');

  for (final mode in MarketplaceMode.values) {
    testWidgets('${mode.name}: buttons, names and contrast on every screen', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final found = await visit(
        tester,
        mode,
        _longPhone,
        () => accessibilityProblems(tester),
      );
      semantics.dispose();
      expect(found.keys, isEmpty, reason: report(found));
    });

    for (final size in [_phone, _longPhone]) {
      testWidgets('${mode.name}: text twice as large fits, ${size.height}', (
        tester,
      ) async {
        final found = await visit(
          tester,
          mode,
          size,
          () async => layoutProblems(tester),
          textScale: 2,
        );
        expect(found.keys, isEmpty, reason: report(found));
      });
    }
  }

  testWidgets('the screens before signing in', (tester) async {
    final semantics = tester.ensureSemantics();
    final found = <String, List<String>>{};
    for (final (size, scale) in [(_phone, 1.0), (_phone, 2.0)]) {
      showOn(tester, size, textScale: scale);
      final world = PeerWorld(
        size: size,
        auth: FakeAuthRepository(store: FakeIdentityStore(currentUserId: null)),
      );
      await world.start(tester);
      for (final path in [
        ..._signedOut,
        '/forgot-password',
        '/confirm-email?email=mina@example.test',
      ]) {
        world.router.go(path);
        await settle(tester);
        found['$path at $scale'] = await accessibilityProblems(tester);
      }
      await world.close(tester);
    }
    semantics.dispose();
    found.removeWhere((_, problems) => problems.isEmpty);
    expect(found.keys, isEmpty, reason: report(found));
  });
}
