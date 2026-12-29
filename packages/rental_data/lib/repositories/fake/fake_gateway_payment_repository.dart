import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../../models/models.dart';
import '../gateway_payment_repository.dart';
import 'fake_booking_store.dart';

/// eSewa offline: the same rules as start_gateway_payment and service_complete_gateway_payment, no web
/// page. Every attempt "completes" when verified unless [nextStatus] says otherwise. Fake data only.
class FakeGatewayPaymentRepository implements GatewayPaymentRepository {
  FakeGatewayPaymentRepository({
    required this.store,
    this.latency = Duration.zero,
    this.gatewayOn = true,
    this.holdMinutes = 30,
  });

  final FakeBookingStore store;
  final Duration latency;
  bool gatewayOn;
  int holdMinutes;

  /// What the next verify reports: COMPLETE, PENDING or CANCELED.
  String nextStatus = 'COMPLETE';

  final List<GatewayPayment> _intents = [];
  final Map<String, String> _keys = {};
  int _counter = 0;

  Never _fail(String code) => throw AppException(code, code: code);

  @override
  Future<PaymentOptions> options() async {
    await Future<void>.delayed(latency);
    return PaymentOptions(gatewayOn: gatewayOn, holdMinutes: holdMinutes);
  }

  @override
  Future<GatewayCheckout> start({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
    String? idempotencyKey,
  }) async {
    await Future<void>.delayed(latency);
    if (idempotencyKey != null && _keys.containsKey(idempotencyKey)) {
      final existing = _intents.firstWhere(
        (i) => i.intentId == _keys[idempotencyKey],
      );
      if (existing.bookingId != bookingId) _fail('INVALID_VALUE');
      return _checkout(existing);
    }
    if (!gatewayOn) _fail('GATEWAY_DISABLED');
    final b = store.byId(bookingId);
    if (b.status != BookingStatus.awaitingPayment) _fail('INVALID_STATE');
    if (!termsAccepted) _fail('TERMS_NOT_ACCEPTED');
    if (appVersion.trim().isEmpty) _fail('INVALID_VALUE');
    for (var i = 0; i < _intents.length; i++) {
      final old = _intents[i];
      if (old.bookingId == bookingId && old.status == 'pending') {
        _intents[i] = _copy(old, status: 'superseded');
      }
    }
    final now = DateTime.now().toUtc();
    final intent = GatewayPayment(
      intentId: 'fake-intent-${++_counter}',
      bookingId: bookingId,
      amount: b.renterPays,
      status: 'pending',
      createdAt: now,
      expiresAt: now.add(const Duration(minutes: 30)),
      transactionUuid: 'RNT-FAKE-$_counter',
    );
    _intents.add(intent);
    if (idempotencyKey != null) _keys[idempotencyKey] = intent.intentId;
    return _checkout(intent);
  }

  GatewayCheckout _checkout(GatewayPayment i) => GatewayCheckout(
        intentId: i.intentId,
        bookingId: i.bookingId,
        amount: i.amount,
        transactionUuid: i.transactionUuid ?? '',
        formUrl: '',
        fields: const {},
        successUrl: 'https://rental.sapati.com/esewa/success',
        failureUrl: 'https://rental.sapati.com/esewa/failure',
        testMode: true,
        expiresAt: i.expiresAt,
      );

  GatewayPayment _copy(
    GatewayPayment i, {
    required String status,
    String? ref,
    String? reason,
  }) =>
      GatewayPayment(
        intentId: i.intentId,
        bookingId: i.bookingId,
        amount: i.amount,
        status: status,
        createdAt: i.createdAt,
        transactionUuid: i.transactionUuid,
        gatewayRef: ref ?? i.gatewayRef,
        failureReason: reason ?? i.failureReason,
        completedAt: status == 'completed' ? DateTime.now().toUtc() : null,
        expiresAt: i.expiresAt,
      );

  @override
  Future<GatewayVerification> verify(
    String intentId, {
    String? callbackData,
  }) async {
    await Future<void>.delayed(latency);
    final index = _intents.indexWhere((i) => i.intentId == intentId);
    if (index == -1) _fail('NOT_FOUND');
    final intent = _intents[index];
    if (intent.status == 'completed') {
      return const GatewayVerification(
        result: GatewayResult.alreadyCompleted,
        bookingStatus: 'payment_verified',
      );
    }
    if (nextStatus == 'PENDING') {
      return const GatewayVerification(result: GatewayResult.pending);
    }
    if (nextStatus != 'COMPLETE') {
      _intents[index] = _copy(intent, status: 'failed', reason: 'canceled');
      return const GatewayVerification(
        result: GatewayResult.failed,
        error: 'canceled',
      );
    }
    final b = store.byId(intent.bookingId);
    final payable = (b.status == BookingStatus.awaitingPayment ||
            b.status == BookingStatus.paymentSubmitted) &&
        intent.amount == b.renterPays;
    if (!payable) {
      _intents[index] = _copy(
        intent,
        status: 'refund_due',
        ref: 'FAKE-${intent.intentId}',
        reason: 'booking_not_payable',
      );
      return GatewayVerification(
        result: GatewayResult.refundDue,
        bookingStatus: b.status.wire,
        error: 'booking_not_payable',
      );
    }
    _intents[index] = _copy(
      intent,
      status: 'completed',
      ref: 'FAKE-${intent.intentId}',
    );
    store.payments[b.id] = FakePaymentRow(
      channel: 'esewa',
      reference: 'FAKE-${intent.intentId}',
      submittedAt: DateTime.now().toUtc(),
      status: PaymentStatus.verified,
      amountReceived: intent.amount,
    );
    store.handoverCodes[b.id] = store.codeFor(b.id);
    store.replace(b.copyWith(status: BookingStatus.paymentVerified));
    return const GatewayVerification(
      result: GatewayResult.completed,
      bookingStatus: 'payment_verified',
    );
  }

  @override
  Future<GatewayPayment?> latest(String bookingId) async {
    await Future<void>.delayed(latency);
    final list = _intents.where((i) => i.bookingId == bookingId).toList();
    return list.isEmpty ? null : list.last;
  }

  @override
  Future<ListPage<GatewayPayment>> adminList({
    String? status,
    String? after,
    int limit = ListPage.size,
  }) async {
    await Future<void>.delayed(latency);
    return ListPage.part(
      [
        for (final i in _intents.reversed)
          if (status == null || i.status == status) i,
      ],
      after,
      limit,
    );
  }
}
