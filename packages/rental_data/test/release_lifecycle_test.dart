import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException, PaymentChannel;
import 'package:rental_data/rental_data.dart';

/// Build 0.8 (Phase 5): the whole lifecycle in one run, through the same repository calls the three
/// apps make, on one shared fake store: request, renter terms tick, admin approval, borrower terms tick
/// and payment, verification, handover code, receipt, return, settlement, payouts, both ratings, the
/// accepted terms and the notification centre. The SQL suites check the same rules on the database.
final ImageUpload _photo = ImageUpload(bytes: Uint8List.fromList([1, 2, 3]));

Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  test('request to payout, end to end', () async {
    final store = FakeBookingStore();
    final borrowerId = FakeData.borrowerId;
    final renterId = FakeData.lenderPrasantaId; // owner of item-1
    final item = FakeData.items.first;
    expect(item.lenderId, renterId);

    final bookings = FakeBookingRepository(
      items: FakeItemRepository(),
      settings: FakeSettingsRepository(),
      store: store,
    );
    final inbox = FakeRenterBookingRepository(store: store);
    final orders = FakeAdminOrderRepository(store: store);
    final pay = FakeBorrowerPaymentRepository(store: store);
    final verify = FakeAdminPaymentRepository(store: store);
    final renter = FakeRenterHandoverRepository(store: store);
    final borrower = FakeBorrowerHandoverRepository(store: store);
    final cases = FakeAdminCaseRepository(store: store);
    final ledger = FakeAdminLedgerRepository(store: store);
    final borrowerReviews = FakeReviewRepository(store: store);
    final renterReviews =
        FakeReviewRepository(store: store, currentUserId: renterId);
    final borrowerTerms = FakeTermsHistoryRepository(store: store);
    final renterTerms =
        FakeTermsHistoryRepository(store: store, currentUserId: renterId);
    final notes = FakeNotificationRepository(store: store);

    // 1. Borrower: request (dates far from every demo booking).
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day + 60);
    final end = DateTime(today.year, today.month, today.day + 62);
    final b = await bookings.createBookingRequest(
      itemId: item.id,
      startDate: start,
      endDate: end,
      idempotencyKey: 'release-e2e',
    );
    expect(b.status, BookingStatus.requested);
    expect(b.days, 3);
    expect(b.borrowerPays, b.rentalFee + b.deposit);
    expect(b.renterEarning, b.rentalFee - b.commissionAmount);
    expect(await borrowerTerms.myAcceptedTerms(bookingId: b.id), isEmpty);

    // 2. Renter: accept only with the tick.
    final rTerms = await inbox.renterTerms(b.id);
    await expectLater(
      inbox.accept(
        bookingId: b.id,
        termsId: rTerms.id,
        termsAccepted: false,
        appVersion: '1.0.0+1',
      ),
      _code('TERMS_NOT_ACCEPTED'),
    );
    await inbox.accept(
      bookingId: b.id,
      termsId: rTerms.id,
      termsAccepted: true,
      appVersion: '1.0.0+1',
    );
    expect(store.byId(b.id).status, BookingStatus.renterAccepted);
    expect(
      (await renterTerms.myAcceptedTerms(bookingId: b.id)).first.asRenter,
      isTrue,
    );

    // 3. Admin: approve the order.
    await orders.approve(b.id);
    expect(store.byId(b.id).status, BookingStatus.awaitingPayment);

    // 4. Borrower: no contact yet; pay with the tick.
    expect((await pay.contact(b.id)).unlocked, isFalse);
    final bTerms = await pay.bookingTerms(b.id, TermsAudience.borrower);
    await pay.submitPaymentProof(
      bookingId: b.id,
      termsId: bTerms.id,
      termsAccepted: true,
      channel: PaymentChannel.esewa,
      reference: 'ESW-E2E-1',
      proof: _photo,
      appVersion: '1.0.0+1',
    );
    expect(store.byId(b.id).status, BookingStatus.paymentSubmitted);
    expect(
      (await borrowerTerms.myAcceptedTerms(bookingId: b.id))
          .map((a) => a.terms.audience),
      [TermsAudience.borrower],
    );

    // 5. Admin: the wrong amount is refused, the right one verifies.
    await expectLater(
      verify.verify(bookingId: b.id, amountReceived: b.borrowerPays - 1),
      _code('AMOUNT_MISMATCH'),
    );
    await verify.verify(bookingId: b.id, amountReceived: b.borrowerPays);
    expect(store.byId(b.id).status, BookingStatus.paymentVerified);
    final contact = await pay.contact(b.id);
    expect(contact.unlocked, isTrue);
    expect(contact.phone, isNotNull);
    final code = await pay.handoverCode(b.id);
    expect(code, matches(r'^\d{6}$'));

    // 6. Renter: handover with evidence and the code.
    Future<String> up(EvidenceKind kind) =>
        renter.uploadEvidence(b.id, _photo, kind);
    await renter.recordHandover(
      bookingId: b.id,
      code: code,
      itemPhotoPaths: [await up(EvidenceKind.item)],
      checklist: {for (final k in HandoverChecklist.items.keys) k: true},
      borrowerFacePath: await up(EvidenceKind.face),
      borrowerIdPhotoPath: await up(EvidenceKind.idPhoto),
    );
    expect(store.byId(b.id).status, BookingStatus.handedOver);

    // 7. Borrower confirms receipt; Renter records the return.
    await borrower.confirmReceipt(bookingId: b.id, ok: true);
    await renter.recordReturn(
      bookingId: b.id,
      photoPaths: [await up(EvidenceKind.returned)],
      noIssues: true,
    );
    expect(store.byId(b.id).status, BookingStatus.returned);

    // 8. Admin settles; two ledger lines; both paid outside the app and recorded.
    await cases.settle(b.id);
    expect(store.byId(b.id).status, BookingStatus.completed);
    final due = (await ledger.listLedger(status: LedgerStatus.due))
        .where((r) => r.bookingId == b.id)
        .toList();
    expect(due, hasLength(2));
    expect(
      due.firstWhere((r) => r.kind == LedgerEntryType.depositRefund).amount,
      b.deposit,
    );
    expect(
      due.firstWhere((r) => r.kind == LedgerEntryType.renterEarning).amount,
      b.renterEarning,
    );
    for (final r in due) {
      await ledger.markPaid(entryId: r.id, reference: 'PAID-${r.kind.name}');
    }
    expect(
      (await borrower.settlement(b.id)).refund!.status,
      LedgerStatus.paid,
    );

    // 9. Both rate once.
    await borrowerReviews.submit(bookingId: b.id, rating: 5, comment: 'Great');
    await renterReviews.submit(bookingId: b.id, rating: 4);
    await expectLater(
      borrowerReviews.submit(bookingId: b.id, rating: 3),
      _code('ALREADY_REVIEWED'),
    );
    final seen = await borrowerReviews.bookingReviews(b.id);
    expect(seen.mine!.rating, 5);
    expect(seen.theirs!.rating, 4);
    expect(seen.canReview, isFalse);

    // 10. The Borrower's notification centre shows the booking at its final status.
    final list = await notes.list(limit: 100);
    expect(
      list.where((n) => n.bookingId == b.id).map((n) => n.event),
      contains('booking_completed'),
    );
    expect(store.byId(b.id).borrowerId, borrowerId);
  });
}
