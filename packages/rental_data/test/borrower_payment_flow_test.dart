import 'dart:typed_data';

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

ImageUpload _proof() => ImageUpload(bytes: Uint8List.fromList([1, 2, 3]));

void main() {
  final today = DateTime(2026, 11, 1);
  late FakeBookingStore store;
  late FakeBookingRepository bookings;
  late FakeBorrowerPaymentRepository payments;
  late FakeAdminOrderRepository adminOrders;
  late FakeAdminPaymentRepository adminPayments;

  setUp(() {
    store = FakeBookingStore();
    bookings = FakeBookingRepository(
      items: FakeItemRepository(),
      settings: FakeSettingsRepository(),
      clock: () => today,
      store: store,
    );
    payments = FakeBorrowerPaymentRepository(store: store);
    adminOrders = FakeAdminOrderRepository(store: store);
    adminPayments = FakeAdminPaymentRepository(store: store);
  });

  Future<Booking> request() => bookings.createBookingRequest(
        itemId: 'item-2',
        startDate: DateTime(2026, 11, 10),
        endDate: DateTime(2026, 11, 11),
        idempotencyKey: 'k',
      );

  test('The same retry key creates one payment', () async {
    final b = await request();
    store.replace(b.copyWith(status: BookingStatus.renterAccepted));
    await adminOrders.approve(b.id);
    Future<void> pay({String? key}) => payments.submitPaymentProof(
          bookingId: b.id,
          termsId: 'fake-terms-borrower',
          termsAccepted: true,
          channel: PaymentChannel.esewa,
          reference: 'ES-1',
          proof: _proof(),
          appVersion: '1.1.0+2',
          idempotencyKey: key,
        );
    await pay(key: 'pay-key');
    expect(store.byId(b.id).status, BookingStatus.paymentSubmitted);
    expect(await errorCode(() => pay(key: 'pay-key')), isNull);
    expect(await errorCode(pay), 'INVALID_STATE');
  });

  test('the whole request-to-payment path works on the shared store', () async {
    final b = await request();
    // The Renter accepting is a separate fake; here the store is moved on directly.
    store.replace(b.copyWith(status: BookingStatus.renterAccepted));
    await adminOrders.approve(b.id);
    expect(store.byId(b.id).status, BookingStatus.awaitingPayment);

    await payments.submitPaymentProof(
      bookingId: b.id,
      termsId: 'fake-terms-borrower',
      termsAccepted: true,
      channel: PaymentChannel.khalti,
      reference: 'KH-1',
      proof: _proof(),
      appVersion: '0.1.0+1',
    );
    expect(store.byId(b.id).status, BookingStatus.paymentSubmitted);
    expect(
      (await payments.latestPayment(b.id))!.channel,
      PaymentChannel.khalti,
    );
    expect(await errorCode(() => payments.handoverCode(b.id)), 'INVALID_STATE');
    expect((await payments.contact(b.id)).phone, isNull);

    await adminPayments.verify(bookingId: b.id, amountReceived: b.borrowerPays);
    expect(store.byId(b.id).status, BookingStatus.paymentVerified);
    expect(await payments.handoverCode(b.id), matches(r'^\d{6}$'));
    final contact = await payments.contact(b.id);
    expect(contact.unlocked, isTrue);
    expect(contact.phone, isNotNull);
  });

  test('payment needs the tick, a reference and a proof', () async {
    final b = await request();
    store.replace(b.copyWith(status: BookingStatus.awaitingPayment));
    Future<void> submit({bool tick = true, String ref = 'R', ImageUpload? p}) =>
        payments.submitPaymentProof(
          bookingId: b.id,
          termsId: 't',
          termsAccepted: tick,
          channel: PaymentChannel.esewa,
          reference: ref,
          proof: p ?? _proof(),
          appVersion: '0.1.0+1',
        );
    expect(await errorCode(() => submit(tick: false)), 'TERMS_NOT_ACCEPTED');
    expect(await errorCode(() => submit(ref: ' ')), 'INVALID_VALUE');
    expect(
      await errorCode(() => submit(p: ImageUpload(bytes: Uint8List(0)))),
      'PROOF_MISSING',
    );
    expect(store.byId(b.id).status, BookingStatus.awaitingPayment);
  });

  test('a rejected payment returns to awaiting payment with the reason',
      () async {
    final b = await request();
    store.replace(b.copyWith(status: BookingStatus.awaitingPayment));
    await payments.submitPaymentProof(
      bookingId: b.id,
      termsId: 't',
      termsAccepted: true,
      channel: PaymentChannel.bank,
      reference: 'B-1',
      proof: _proof(),
      appVersion: '0.1.0+1',
    );
    await adminPayments.reject(bookingId: b.id, reason: 'Amount not received');
    expect(store.byId(b.id).status, BookingStatus.awaitingPayment);
    final record = await payments.latestPayment(b.id);
    expect(record!.status, PaymentStatus.rejected);
    expect(record.reason, 'Amount not received');
  });

  test('the Borrower watch stream follows store changes', () async {
    final seen = <int>[];
    final sub = bookings.watchMyBookings().listen((l) => seen.add(l.length));
    await Future<void>.delayed(Duration.zero);
    await request();
    await Future<void>.delayed(Duration.zero);
    await sub.cancel();
    await bookings.dispose();
    expect(seen, [0, 1]);
  });
}
