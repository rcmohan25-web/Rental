import 'package:rental_core/rental_core.dart' show AppException;

import '../../models/models.dart';
import '../agreement_repository.dart';
import 'fake_booking_store.dart';

/// In-memory agreement from the shared [FakeBookingStore] (Build 1.7). Frozen on first read like the
/// database; the fingerprint is a stable fake (no hashing package in rental_data).
class FakeAgreementRepository implements AgreementRepository {
  FakeAgreementRepository({
    FakeBookingStore? store,
    String Function(Booking booking)? meFor,
    this.latency = Duration.zero,
  })  : store = store ?? FakeBookingStore(),
        meFor = meFor ?? ((b) => b.borrowerId);

  final FakeBookingStore store;
  final String Function(Booking booking) meFor;
  final Duration latency;
  final Map<String, RentalAgreement> _issued = {};

  static const Set<BookingStatus> _ready = {
    BookingStatus.paymentVerified,
    BookingStatus.handedOver,
    BookingStatus.returned,
    BookingStatus.completed,
    BookingStatus.disputed,
  };

  static String fakeFingerprint(String bookingId) {
    var h = 0x811C9DC5;
    final out = StringBuffer();
    for (var round = 0; round < 8; round++) {
      for (final c in '$bookingId#$round'.codeUnits) {
        h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
      }
      out.write(h.toRadixString(16).padLeft(8, '0'));
    }
    return out.toString();
  }

  @override
  Future<RentalAgreement> agreement(String bookingId) async {
    await Future<void>.delayed(latency);
    final b = store.byId(bookingId);
    final me = meFor(b);
    final viewer = me == b.borrowerId
        ? 'borrower'
        : me == b.lenderId
            ? 'renter'
            : 'admin';
    final existing = _issued[bookingId];
    if (existing != null) return existing;
    if (!_ready.contains(b.status)) {
      throw const AppException(
        'The agreement is ready once the payment is verified.',
        code: 'AGREEMENT_NOT_READY',
      );
    }
    final now = DateTime.now();
    final a = RentalAgreement(
      agreementNumber:
          'RA-${bookingId.replaceAll('-', '').toUpperCase().padRight(10, '0').substring(0, 10)}',
      bookingId: b.id,
      itemTitle: 'Rented item',
      declaredValue: b.declaredValue,
      startDate: b.startDate,
      endDate: b.endDate,
      rentalDays: b.days,
      dailyRate: b.dailyPrice,
      rentalFee: b.rentalFee,
      deposit: b.deposit,
      deliveryFee: b.deliveryFee,
      commission: b.commissionAmount,
      renterEarning: b.renterEarning,
      borrowerTotal: b.rentalFee + b.deposit + b.deliveryFee,
      lateFeeMultiplierX100: b.lateFeeMultiplierX100,
      borrower: const AgreementParty(
        name: 'Demo Borrower',
        phone: '9800000002',
        idVerified: true,
      ),
      renter: const AgreementParty(
        name: 'Demo Renter',
        legalName: 'Demo Renter Shrestha',
        phone: '9800000001',
        idVerified: true,
      ),
      deliveryAddress: 'Demo address, Lalitpur',
      terms: [
        AgreementTerms(
          role: 'borrower',
          title: 'Borrower terms',
          version: '1',
          acceptedAt: now,
        ),
        AgreementTerms(
          role: 'renter',
          title: 'Renter terms',
          version: '1',
          acceptedAt: now,
        ),
      ],
      notes: const [
        'Prototype: payments, refunds and payouts are recorded by Sapati; '
            'eSewa runs in test mode.',
        'Demo data (no backend connected).',
      ],
      fingerprint: fakeFingerprint(bookingId),
      issuedAt: now,
      viewer: viewer,
    );
    _issued[bookingId] = a;
    return a;
  }

  @override
  Future<bool> verify(String bookingId, String fingerprint) async {
    await Future<void>.delayed(latency);
    final a = _issued[bookingId];
    if (a == null) {
      throw const AppException(
        'The agreement is ready once the payment is verified.',
        code: 'AGREEMENT_NOT_READY',
      );
    }
    return a.fingerprint ==
        fingerprint.replaceAll(RegExp(r'\s'), '').toLowerCase();
  }
}
