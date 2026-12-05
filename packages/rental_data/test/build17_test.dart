// Build 1.7: the rental agreement (fake rules, JSON and the PDF). The same rules are checked against the database
// in supabase/tests/build17_rental_agreement.test.sql.
import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

Booking _booking(String id, BookingStatus status) {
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
    renterEarning: 2100,
    termsVersionIds: const ['g', 'b', 'r'],
    createdAt: now,
    updatedAt: now,
    deliveryFee: 300,
  );
}

Map<String, dynamic> _json() => {
      'agreement_number': 'RA-1A2B3C4D5E',
      'booking_id': 'b-1',
      'item': {
        'title': 'Camera',
        'category': 'electronics',
        'declared_value': 10000.00,
      },
      'start_date': '2026-12-10',
      'end_date': '2026-12-11',
      'rental_days': 2,
      'money': {
        'daily_rate': 500.00,
        'rental_fee': 1000.00,
        'deposit_amount': 2000.00,
        'delivery_fee': 200.00,
        'commission_amount': 100.00,
        'lender_earning': 1100.00,
        'borrower_total': 3200.00,
        'late_fee_multiplier': 1.50,
        'currency': 'NPR',
      },
      'borrower': {'name': 'Bina Borrower', 'phone': '9841700002'},
      'renter': {
        'name': 'Rita Renter',
        'legal_name': 'Rita Kumari Shrestha',
        'phone': '9841700001',
        'id_verified': true,
      },
      'delivery': {'address': 'Jhamsikhel, Lalitpur'},
      'terms': [
        {
          'role': 'borrower',
          'title': 'Borrower terms',
          'version': 'b17',
          'accepted_at': '2026-12-06T10:00:00+05:45',
        },
      ],
      'notes': ['Prototype.'],
      'fingerprint': 'a' * 64,
      'issued_at': '2026-12-06T10:05:00+05:45',
      'viewer': 'renter',
    };

void main() {
  group('RentalAgreement JSON', () {
    test('reads the database shape (numeric amounts to whole NPR)', () {
      final a = RentalAgreement.fromJson(_json());
      expect(a.itemTitle, 'Camera');
      expect(a.borrowerTotal, 3200);
      expect(a.deliveryFee, 200);
      expect(a.lateFeeMultiplierX100, 150);
      expect(a.renter.printedName, 'Rita Kumari Shrestha');
      expect(a.borrower.printedName, 'Bina Borrower');
      expect(a.deliveryAddress, 'Jhamsikhel, Lalitpur');
      expect(a.terms.single.version, 'b17');
      expect(a.viewer, 'renter');
    });

    test('groups the fingerprint by eight for print', () {
      final a = RentalAgreement.fromJson(_json());
      expect(a.groupedFingerprint.split(' '), hasLength(8));
      expect(a.groupedFingerprint.replaceAll(' ', ''), 'a' * 64);
    });
  });

  group('FakeAgreementRepository', () {
    test('not ready before the payment is verified', () async {
      final store = FakeBookingStore()
        ..add(_booking('b1', BookingStatus.awaitingPayment));
      final repo = FakeAgreementRepository(store: store);
      expect(
        () => repo.agreement('b1'),
        throwsA(
          isA<AppException>()
              .having((e) => e.code, 'code', 'AGREEMENT_NOT_READY'),
        ),
      );
    });

    test('issued once, frozen, and the fingerprint verifies', () async {
      final store = FakeBookingStore()
        ..add(_booking('b2', BookingStatus.paymentVerified));
      final repo = FakeAgreementRepository(store: store);
      final a = await repo.agreement('b2');
      expect(a.borrowerTotal, 6300, reason: 'rent + deposit + delivery fee');
      expect(a.fingerprint, hasLength(64));
      expect(await repo.agreement('b2'), same(a));
      expect(
        await repo.verify('b2', a.groupedFingerprint.toUpperCase()),
        isTrue,
      );
      expect(await repo.verify('b2', 'nope'), isFalse);
    });
  });

  group('agreement PDF', () {
    test('builds a PDF', () async {
      final bytes = await buildAgreementPdf(RentalAgreement.fromJson(_json()));
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      expect(
        agreementPdfFileName(RentalAgreement.fromJson(_json())),
        'rental-agreement-RA-1A2B3C4D5E.pdf',
      );
    });

    test('maps characters the built-in fonts cannot draw', () {
      expect(agreementPdfSafe('Rent – ₹500 … नेपाल'), 'Rent - Rs500 ... ?????');
    });
  });
}
