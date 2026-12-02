import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException, PaymentChannel;
import 'package:rental_data/rental_data.dart';

Future<String?> errorCode(Future<Object?> Function() action) async {
  try {
    await action();
    return null;
  } on AppException catch (e) {
    return e.code;
  }
}

void main() {
  final today = DateTime(2026, 11, 1);
  final seed = FakeData.seedBookings(today).first;

  group('FakeRenterBookingRepository', () {
    late FakeBookingStore store;
    late FakeRenterBookingRepository renter;

    FakeBookingRepository borrower(String id) => FakeBookingRepository(
          items: FakeItemRepository(),
          settings: FakeSettingsRepository(),
          currentUserId: id,
          clock: () => today,
          store: store,
        );

    setUp(() {
      store = FakeBookingStore();
      renter = FakeRenterBookingRepository(store: store);
    });

    test('accept needs the tick and declines overlapping requests', () async {
      final first = await borrower(FakeData.borrowerId).createBookingRequest(
        itemId: 'item-1',
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 22),
        idempotencyKey: 'a',
      );
      final second = await borrower('user-borrower-9').createBookingRequest(
        itemId: 'item-1',
        startDate: DateTime(2026, 11, 21),
        endDate: DateTime(2026, 11, 23),
        idempotencyKey: 'b',
      );
      Future<void> accept({required bool tick}) => renter.accept(
            bookingId: first.id,
            termsId: 'fake-terms-renter',
            termsAccepted: tick,
            appVersion: '0.1.0+1',
          );
      expect(await errorCode(() => accept(tick: false)), 'TERMS_NOT_ACCEPTED');
      await accept(tick: true);
      expect(store.byId(first.id).status, BookingStatus.renterAccepted);
      expect(store.byId(second.id).status, BookingStatus.declined);
      expect(store.byId(second.id).declineReason, 'dates_taken');
      expect(
        await errorCode(
          () => renter.accept(
            bookingId: second.id,
            termsId: 'x',
            termsAccepted: true,
            appVersion: '0.1.0+1',
          ),
        ),
        'INVALID_STATE',
      );
    });

    test('only the owner of the item can decide', () async {
      final b = await borrower(FakeData.borrowerId).createBookingRequest(
        itemId: 'item-2',
        startDate: DateTime(2026, 11, 20),
        endDate: DateTime(2026, 11, 21),
        idempotencyKey: 'c',
      );
      expect(await errorCode(() => renter.decline(b.id)), 'NOT_ALLOWED');
    });

    test('decline keeps an optional reason', () async {
      final b = await borrower(FakeData.borrowerId).createBookingRequest(
        itemId: 'item-1',
        startDate: DateTime(2026, 12, 1),
        endDate: DateTime(2026, 12, 1),
        idempotencyKey: 'd',
      );
      await renter.decline(b.id, reason: ' not available ');
      expect(store.byId(b.id).declineReason, 'not available');
    });
  });

  group('JSON shapes returned by the Phase 2 RPCs', () {
    test('list_renter_inbox element', () {
      final r = IncomingRequest.fromJson({
        'booking': seed.toJson(),
        'item_title': 'Camera',
        'borrower_first_name': 'Bikash',
      });
      expect(r.itemTitle, 'Camera');
      expect(r.borrowerFirstName, 'Bikash');
      expect(r.booking.id, seed.id);
    });

    test('admin_list_bookings element with a payment', () {
      final o = AdminOrder.fromJson({
        'booking': seed.toJson(),
        'item_title': 'Camera',
        'lender_name': 'Lena Lender',
        'borrower_name': 'Bikash Borrower',
        'lender_kyc': 'verified',
        'borrower_kyc': 'pending',
        'payment': {
          'status': 'submitted',
          'channel': 'esewa',
          'reference': 'R1',
          'proof_path': 'u/b/proof.jpg',
          'amount_received': null,
          'reason': null,
          'submitted_at': '2026-11-30T04:00:00+00:00',
        },
      });
      expect(o.bothVerified, isFalse);
      expect(o.payment!.status, PaymentStatus.submitted);
      expect(o.payment!.proofPath, 'u/b/proof.jpg');
    });

    test('an order without a payment reads', () {
      final o = AdminOrder.fromJson({
        'booking': seed.toJson(),
        'item_title': null,
        'lender_name': null,
        'borrower_name': null,
        'lender_kyc': 'verified',
        'borrower_kyc': 'verified',
        'payment': null,
      });
      expect(o.payment, isNull);
      expect(o.bothVerified, isTrue);
      expect(o.itemTitle, 'Item');
    });

    test('booking payment row and contact', () {
      final p = PaymentRecord.fromJson({
        'status': 'rejected',
        'channel': 'bank',
        'reference': 'B1',
        'reason': 'Amount not received',
        'amount_received': 100.0,
        'submitted_at': '2026-11-30T04:00:00Z',
      });
      expect(p.channel, PaymentChannel.bank);
      expect(p.amountReceived, 100);
      final locked = BookingContact.fromJson({
        'first_name': 'Lena',
        'area': 'Lalitpur',
        'unlocked': false,
        'phone': null,
        'exact_address': null,
      });
      expect(locked.unlocked, isFalse);
      expect(locked.phone, isNull);
    });

    test('get_blocked_dates ranges parse as date ranges', () {
      final r = DateRange.fromJson({
        'start_date': '2026-12-05',
        'end_date': '2026-12-07',
      });
      expect(r.start, DateTime(2026, 12, 5));
      expect(r.end, DateTime(2026, 12, 7));
    });
  });
}
