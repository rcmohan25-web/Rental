// Builds 1.3 to 1.5: eSewa (test mode), delivery and auto-accept, chat, trust and moderation fakes and
// JSON. The same rules are checked against the database in supabase/tests/build13..build15 suites.
import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

Future<String?> _code(Future<Object?> Function() run) async {
  try {
    await run();
    return null;
  } on AppException catch (e) {
    return e.code;
  }
}

Booking _booking(
  String id,
  BookingStatus status, {
  int deliveryFee = 0,
  bool instant = false,
}) {
  final now = DateTime.utc(2026, 12, 6, 9);
  return Booking(
    id: id,
    itemId: 'item-1',
    lenderId: FakeData.lenderAayushId,
    borrowerId: FakeData.borrowerId,
    startDate: DateTime(2026, 12, 10),
    endDate: DateTime(2026, 12, 11),
    status: status,
    days: 2,
    dailyPrice: 1000,
    declaredValue: 20000,
    rentalFee: 2000,
    deposit: 4000,
    commissionRateBps: 1000,
    depositRateBps: 2000,
    commissionAmount: 200,
    renterEarning: 1800 + deliveryFee,
    termsVersionIds: const ['g', 'b', 'r'],
    createdAt: now,
    updatedAt: now,
    deliveryFee: deliveryFee,
    instant: instant,
  );
}

void main() {
  group('Build 1.3 eSewa (fake)', () {
    test('start: double tap gives one attempt, amount from the snapshot',
        () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.awaitingPayment, deliveryFee: 300));
      final repo = FakeGatewayPaymentRepository(store: store);
      final a = await repo.start(
        bookingId: 'b1',
        termsId: 't',
        termsAccepted: true,
        appVersion: '1.3.0',
        idempotencyKey: 'k1',
      );
      final b = await repo.start(
        bookingId: 'b1',
        termsId: 't',
        termsAccepted: true,
        appVersion: '1.3.0',
        idempotencyKey: 'k1',
      );
      expect(b.intentId, a.intentId);
      expect(a.amount, 6300);
      expect(a.testMode, isTrue);
      expect((await repo.adminList()).length, 1);
    });

    test('start refuses: no tick, switched off, wrong status', () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.requested))
        ..add(_booking('b2', BookingStatus.awaitingPayment));
      final repo = FakeGatewayPaymentRepository(store: store);
      Future<String?> start(String id, {bool tick = true}) => _code(
            () => repo.start(
              bookingId: id,
              termsId: 't',
              termsAccepted: tick,
              appVersion: '1.3.0',
            ),
          );
      expect(await start('b1'), 'INVALID_STATE');
      expect(await start('b2', tick: false), 'TERMS_NOT_ACCEPTED');
      repo.gatewayOn = false;
      expect(await start('b2'), 'GATEWAY_DISABLED');
    });

    test(
        'verify: completes once, replay is harmless, later attempt is a refund',
        () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.awaitingPayment));
      final repo = FakeGatewayPaymentRepository(store: store);
      final first = await repo.start(
        bookingId: 'b1',
        termsId: 't',
        termsAccepted: true,
        appVersion: '1.3.0',
      );
      final second = await repo.start(
        bookingId: 'b1',
        termsId: 't',
        termsAccepted: true,
        appVersion: '1.3.0',
      );
      repo.nextStatus = 'PENDING';
      expect(
        (await repo.verify(second.intentId)).result,
        GatewayResult.pending,
      );
      repo.nextStatus = 'COMPLETE';
      final done = await repo.verify(second.intentId);
      expect(done.result.isPaid, isTrue);
      expect(store.byId('b1').status, BookingStatus.paymentVerified);
      expect(store.payments['b1']!.status, PaymentStatus.verified);
      expect(
        (await repo.verify(second.intentId)).result,
        GatewayResult.alreadyCompleted,
      );
      expect(
        (await repo.verify(first.intentId)).result,
        GatewayResult.refundDue,
      );
      expect((await repo.latest('b1'))!.status, 'completed');
    });

    test('JSON: checkout, verification and admin rows', () {
      final c = GatewayCheckout.fromJson({
        'intent_id': 'i1',
        'booking_id': 'b1',
        'amount': 6300,
        'transaction_uuid': 'RNT-261206-abc',
        'form_url': 'https://rc-epay.esewa.com.np/api/epay/main/v2/form',
        'fields': {'total_amount': '6300', 'signature': 'x'},
        'success_url': 'https://rental.sapati.com/esewa/success',
        'failure_url': 'https://rental.sapati.com/esewa/failure',
        'test_mode': true,
        'expires_at': '2026-12-06T10:00:00Z',
      });
      expect(c.fields['total_amount'], '6300');
      expect(c.expiresAt, DateTime.utc(2026, 12, 6, 10));
      final v = GatewayVerification.fromJson(
        {'result': 'refund_due', 'error': 'amount_mismatch'},
      );
      expect(v.result, GatewayResult.refundDue);
      expect(v.result.isPaid, isFalse);
      final p = GatewayPayment.fromJson({
        'intent_id': 'i1',
        'booking_id': 'b1',
        'amount': 6300,
        'status': 'completed',
        'created_at': '2026-12-06T09:00:00Z',
        'gateway_ref': '0007ZJB',
        'borrower_name': 'Bina',
      });
      expect(p.gatewayRef, '0007ZJB');
      expect(
        PaymentOptions.fromJson(
          {'gateway_payments': true, 'payment_hold_minutes': 30},
        ),
        const PaymentOptions(gatewayOn: true, holdMinutes: 30),
      );
    });
  });

  group('Build 1.4 delivery and auto-accept', () {
    test('booking money includes the delivery fee', () {
      final b = _booking('b1', BookingStatus.requested, deliveryFee: 300);
      expect(b.borrowerPays, 6300);
      expect(b.renterEarning, 2100);
      final back = Booking.fromJson(b.toJson());
      expect(back.deliveryFee, 300);
      expect(back, b);
    });

    test('address rules: pin in Nepal, editable until payment', () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.awaitingPayment))
        ..add(_booking('b2', BookingStatus.paymentVerified));
      final repo = FakeDeliveryRepository(store: store);
      const home = DeliveryAddress(
        address: 'House 12, Jhamsikhel, Lalitpur',
        latitude: 27.678901,
        longitude: 85.312345,
      );
      expect(
        await _code(
          () => repo.saveMyAddress(
            const DeliveryAddress(
              address: 'Somewhere far',
              latitude: 51.5,
              longitude: -0.12,
            ),
          ),
        ),
        'INVALID_VALUE',
      );
      await repo.setBookingDelivery('b1', home, saveAsDefault: true);
      expect(await repo.myAddress(), home);
      expect((await repo.bookingDelivery('b1')).address, home);
      expect(
        await _code(() => repo.setBookingDelivery('b2', home)),
        'INVALID_STATE',
      );
      expect(
        home.googleMapsDirections.toString(),
        contains('destination=27.678901%2C85.312345'),
      );
    });

    test('auto-accept: standing tick first, then on for one or all', () async {
      final repo = FakeAutoAcceptRepository(
        listingIds: () => [
          (id: 'i1', title: 'Drone', status: 'active'),
          (id: 'i2', title: 'Tent', status: 'active'),
        ],
      );
      expect(
        await _code(() => repo.setAutoAccept(itemId: 'i1', enabled: true)),
        'TERMS_NOT_ACCEPTED',
      );
      expect((await repo.status()).blocker, 'TERMS_NOT_ACCEPTED');
      await repo.acceptStandingTerms(
        termsId: FakeAutoAcceptRepository.termsId,
        appVersion: '1.4.0',
      );
      expect(await repo.setAutoAccept(itemId: 'i1', enabled: true), 1);
      expect(await repo.setAutoAccept(enabled: true), 1);
      expect(await repo.setAutoAccept(enabled: false), 2);
      expect(
        await _code(() => repo.setAutoAccept(itemId: 'x', enabled: true)),
        'NOT_ALLOWED',
      );
    });

    test('contact JSON carries the pin and the legal name', () {
      final c = BookingContact.fromJson({
        'first_name': 'Bina',
        'area': 'lalitpur',
        'unlocked': true,
        'phone': '9812345678',
        'exact_address': 'House 12',
        'latitude': 27.6789,
        'longitude': 85.3123,
        'legal_name': 'Bina Thapa',
      });
      expect(c.hasPin, isTrue);
      expect(c.legalName, 'Bina Thapa');
    });
  });

  group('Build 1.5 chat, trust and moderation', () {
    test('masking hides numbers, e-mails and links, keeps dates and prices',
        () {
      expect(
        maskContactDetails('call 984-1234567 or mail a.b@gmail.com'),
        'call [number hidden] or mail [email hidden]',
      );
      expect(
        maskContactDetails('see https://wa.me/977 and fb.com/bina'),
        'see [link hidden] and [link hidden]',
      );
      expect(
        maskContactDetails('on 2026-12-10 for Rs 1,500 at 5 pm'),
        'on 2026-12-10 for Rs 1,500 at 5 pm',
      );
    });

    test('chat: masked before payment, plain after, closed when cancelled',
        () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.requested))
        ..add(_booking('b2', BookingStatus.paymentVerified))
        ..add(_booking('b3', BookingStatus.cancelled));
      final repo = FakeChatRepository(store: store);
      final m =
          await repo.send('b1', 'My number is 9812345678', clientId: 'c1');
      expect(m.body, 'My number is [number hidden]');
      expect(m.masked, isTrue);
      final again =
          await repo.send('b1', 'My number is 9812345678', clientId: 'c1');
      expect(again.id, m.id);
      expect((await repo.thread('b1')).messages, hasLength(1));
      expect((await repo.thread('b1')).masking, isTrue);
      expect(
        (await repo.send('b2', 'Call 9812345678')).body,
        'Call 9812345678',
      );
      expect(await _code(() => repo.send('b3', 'hi')), 'INVALID_STATE');
      expect(await _code(() => repo.send('b1', '   ')), 'INVALID_VALUE');
      expect(await _code(() => repo.report(m.id, 'spam')), 'NOT_ALLOWED');
      repo.receive('b1', FakeData.lenderAayushId, 'Hello');
      expect((await repo.unread()).total, 1);
      expect(await repo.markRead('b1'), 1);
      expect((await repo.unread()).total, 0);
    });

    test('moderation: hiding needs a reason, twice is refused', () async {
      final repo = FakeAdminModerationRepository();
      final review = (await repo.listReviews()).first;
      expect(
        await _code(() => repo.setReviewHidden(review.id, hidden: true)),
        'REASON_REQUIRED',
      );
      await repo.setReviewHidden(review.id, hidden: true, reason: 'Abusive');
      expect((await repo.listReviews(hiddenOnly: true)), hasLength(1));
      expect(
        await _code(
          () => repo.setReviewHidden(review.id, hidden: true, reason: 'x'),
        ),
        'INVALID_STATE',
      );
      await repo.setLegalName('u1', '  Rita   Kumari ');
      expect(repo.legalNames['u1'], 'Rita Kumari');
    });

    test('trust JSON', () {
      final t = UserTrust.fromJson({
        'user_id': 'u1',
        'first_name': 'Rita',
        'id_verified': true,
        'phone_added': true,
        'completed_rentals': 6,
        'badges': ['id_verified', 'phone_added', 'experienced'],
        'rating': 4.8,
        'rating_count': 5,
        'member_since': '2026-11',
      });
      expect(t.badges, contains('experienced'));
      expect(t.rating, 4.8);
      expect(t.legalName, isNull);
    });
  });
}
