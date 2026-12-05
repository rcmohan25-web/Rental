import 'package:rental_core/rental_core.dart'
    show AppException, HonestyTexts, PaymentChannel;

import '../../models/models.dart';
import '../borrower_payment_repository.dart';
import '../image_upload.dart';
import 'fake_booking_store.dart';
import 'fake_data.dart';

/// In-memory payment calls that apply the same checks as the RPCs, on the shared
/// [FakeBookingStore].
class FakeBorrowerPaymentRepository implements BorrowerPaymentRepository {
  FakeBorrowerPaymentRepository({
    FakeBookingStore? store,
    this.currentUserId = FakeData.borrowerId,
    this.latency = Duration.zero,
  }) : store = store ?? FakeBookingStore() {
    this.store.ensureSeeded(DateTime.now());
  }

  final FakeBookingStore store;
  final String currentUserId;
  final Duration latency;

  /// Retry key -> booking id, like idempotency_keys in the database.
  final Map<String, String> _paymentKeys = {};

  Never _fail(String code) => throw AppException(code, code: code);

  Booking _mine(String bookingId) {
    final b = store.byId(bookingId);
    if (b.borrowerId != currentUserId) _fail('NOT_ALLOWED');
    return b;
  }

  @override
  Future<TermsDocument> bookingTerms(
    String bookingId,
    TermsAudience audience,
  ) async {
    await Future<void>.delayed(latency);
    store.byId(bookingId);
    return TermsDocument(
      id: 'fake-terms-${audience.wire}',
      title: '${audience.wire} terms',
      version: '1',
      body: '${HonestyTexts.termsTemplate}\n\n'
          'You return the item on time and in the condition you received it.\n\n'
          '${HonestyTexts.idMisuseWarning}',
      status: TermsStatus.published,
      audience: audience,
      createdAt: DateTime.utc(2026, 11, 1),
      publishedAt: DateTime.utc(2026, 11, 1),
    );
  }

  @override
  Future<PaymentRecord?> latestPayment(String bookingId) async {
    await Future<void>.delayed(latency);
    _mine(bookingId);
    final row = store.payments[bookingId];
    if (row == null) return null;
    PaymentChannel? channel;
    for (final c in PaymentChannel.values) {
      if (c.name == row.channel) channel = c;
    }
    return PaymentRecord(
      status: row.status,
      channel: channel,
      reference: row.reference,
      reason: row.reason,
      amountReceived: row.amountReceived,
      submittedAt: row.submittedAt,
    );
  }

  @override
  Future<void> submitPaymentProof({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required PaymentChannel channel,
    required String reference,
    required ImageUpload proof,
    required String appVersion,
    String? idempotencyKey,
  }) async {
    await Future<void>.delayed(latency);
    final b = _mine(bookingId);
    if (idempotencyKey != null) {
      final seen = _paymentKeys[idempotencyKey];
      if (seen == bookingId) return;
      if (seen != null) _fail('INVALID_VALUE');
    }
    if (b.status != BookingStatus.awaitingPayment) _fail('INVALID_STATE');
    if (!termsAccepted) _fail('TERMS_NOT_ACCEPTED');
    if (reference.trim().isEmpty || appVersion.trim().isEmpty) {
      _fail('INVALID_VALUE');
    }
    if (proof.bytes.isEmpty) _fail('PROOF_MISSING');
    store.payments[bookingId] = FakePaymentRow(
      channel: channel.name,
      reference: reference.trim(),
      submittedAt: DateTime.now().toUtc(),
    );
    store.replace(b.copyWith(status: BookingStatus.paymentSubmitted));
    if (idempotencyKey != null) _paymentKeys[idempotencyKey] = bookingId;
  }

  @override
  Future<String> handoverCode(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = _mine(bookingId);
    final code = store.handoverCodes[bookingId];
    if (b.status != BookingStatus.paymentVerified || code == null) {
      _fail('INVALID_STATE');
    }
    return code;
  }

  @override
  Future<BookingContact> contact(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    final matches = FakeData.items.where((i) => i.id == b.itemId);
    final item = matches.isEmpty ? null : matches.first;
    final unlocked = const {
      BookingStatus.paymentVerified,
      BookingStatus.handedOver,
      BookingStatus.returned,
      BookingStatus.completed,
      BookingStatus.disputed,
    }.contains(b.status);
    return BookingContact(
      firstName: item?.lenderFirstName ?? 'Renter',
      area: item?.area?.label ?? '',
      unlocked: unlocked,
      phone: unlocked ? '9800000000' : null,
      exactAddress: unlocked ? 'Demo address near ${item?.pickupArea}' : null,
    );
  }
}
