import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

/// The marketplace mode: reading it, switching it, and what a switch does to requests.
void main() {
  Future<String?> codeOf(Future<Object?> Function() action) async {
    try {
      await action();
      return null;
    } on AppException catch (e) {
      return e.code;
    }
  }

  FakeBookingRepository newBookings(FakeBookingStore store) =>
      FakeBookingRepository(
        items: FakeItemRepository(),
        settings: FakeSettingsRepository(),
        clock: () => DateTime(2027, 9, 1),
        store: store,
      );

  group('models', () {
    test('the mode and its version', () {
      expect(
        MarketplaceConfig.fromJson(
          const {'active_mode': 'peer_to_peer', 'version': 4},
        ),
        const MarketplaceConfig(mode: MarketplaceMode.peerToPeer, version: 4),
      );
    });

    test('an unknown mode is an error, never Managed Rental by accident', () {
      expect(
        () => MarketplaceConfig.fromJson(
          const {'active_mode': 'auction', 'version': 1},
        ),
        throwsFormatException,
      );
    });

    test('the admin answer with its history', () {
      final c = MarketplaceAdminConfig.fromJson(const {
        'active_mode': 'peer_to_peer',
        'version': 2,
        'updated_at': '2027-01-09T10:00:00Z',
        'updated_by_name': 'Asha',
        'can_change': true,
        'peer_terms_published': true,
        'open_managed_bookings': 3,
        'history': [
          {
            'at': '2027-01-09T10:00:00Z',
            'by_name': 'Asha',
            'from_mode': 'managed_rental',
            'to_mode': 'peer_to_peer',
            'version': 2,
            'reason': 'Pilot',
          },
        ],
      });
      expect(c.config.mode, MarketplaceMode.peerToPeer);
      expect(c.openManagedBookings, 3);
      expect(c.history.single.from, MarketplaceMode.managedRental);
      expect(c.history.single.reason, 'Pilot');
    });

    test('a booking keeps its mode through JSON and copyWith', () async {
      final old = await newBookings(FakeBookingStore()).createBookingRequest(
        itemId: 'item-1',
        startDate: DateTime(2027, 11, 10),
        endDate: DateTime(2027, 11, 12),
        idempotencyKey: 'key-1',
      );
      final json = old.toJson()
        ..['marketplace_mode'] = 'managed_rental'
        ..['marketplace_config_version'] = 7;
      final b = Booking.fromJson(json);
      expect(b.marketplaceVersion, 7);
      expect(b.copyWith(status: BookingStatus.declined).marketplaceVersion, 7);
      expect(Booking.fromJson(b.toJson()), b);
      // An answer from a database without the new columns.
      json
        ..remove('marketplace_mode')
        ..remove('marketplace_config_version');
      expect(Booking.fromJson(json).marketplaceMode.wire, 'managed_rental');
      expect(Booking.fromJson(json).marketplaceVersion, 1);
    });

    test('the stored name of the Peer-to-Peer terms is made readable', () {
      expect(
        roleWordsFromDb('Not reviewed yet: borrower, peer_to_peer'),
        'Not reviewed yet: renter, Peer-to-Peer',
      );
    });
  });

  group('switching', () {
    late FakeBookingStore store;
    late FakeAdminTermsRepository terms;
    late FakeMarketplaceRepository market;
    late FakeBookingRepository bookings;

    setUp(() {
      store = FakeBookingStore();
      terms = FakeAdminTermsRepository();
      market = FakeMarketplaceRepository(store: store, terms: terms);
      bookings = newBookings(store);
    });

    Future<MarketplaceConfig> to(MarketplaceMode mode, int version) =>
        market.setMode(mode: mode, expectedVersion: version, reason: 'Test');
    Future<Booking> ask(String key, int day) => bookings.createBookingRequest(
          itemId: 'item-1',
          startDate: DateTime(2027, 11, day),
          endDate: DateTime(2027, 11, day + 1),
          idempotencyKey: key,
        );

    test('every refusal', () async {
      expect(
        await codeOf(
          () => market.setMode(
            mode: MarketplaceMode.peerToPeer,
            expectedVersion: 1,
            reason: '  ',
          ),
        ),
        'REASON_REQUIRED',
      );
      expect(
        await codeOf(() => to(MarketplaceMode.peerToPeer, 9)),
        'STALE_VERSION',
      );
      expect(
        await codeOf(() => to(MarketplaceMode.managedRental, 1)),
        'INVALID_STATE',
      );
      final reader = FakeMarketplaceRepository(store: store, canChange: false);
      expect(
        await codeOf(
          () => reader.setMode(
            mode: MarketplaceMode.peerToPeer,
            expectedVersion: 1,
            reason: 'Test',
          ),
        ),
        'PERMISSION_REQUIRED',
      );
      expect((await market.config()).version, 1);
      expect((await market.adminConfig()).history, isEmpty);
    });

    test('new requests stop, a repeated one still gets its answer', () async {
      await terms.publish(
        audience: TermsAudience.peerToPeer,
        body: 'Peer-to-Peer terms for the test',
      );
      final first = await ask('key-1', 10);
      expect(first.marketplaceVersion, 1);

      await to(MarketplaceMode.peerToPeer, 1);
      expect(await codeOf(() => ask('key-2', 20)), 'MODE_NOT_ACTIVE');
      expect((await ask('key-1', 10)).id, first.id);
      expect((await bookings.getBooking(first.id)).marketplaceVersion, 1);

      await to(MarketplaceMode.managedRental, 2);
      expect((await ask('key-2', 20)).marketplaceVersion, 3);
      final page = await market.adminConfig();
      expect(page.history.map((h) => h.version), [3, 2]);
    });
  });
}
