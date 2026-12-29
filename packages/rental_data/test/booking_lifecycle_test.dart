import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException, PaymentChannel;
import 'package:rental_data/rental_data.dart';

/// The whole lifecycle in one run, through the same repository calls the three
/// apps make, on one shared fake store: request, owner terms tick, admin approval, renter terms tick
/// and payment, verification, handover code, receipt, return, settlement, payouts, both ratings, the
/// accepted terms and the notification centre. The SQL suites check the same rules on the database.
final ImageUpload _photo = ImageUpload(bytes: Uint8List.fromList([1, 2, 3]));

Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

void main() {
  test('request to payout, end to end', () async {
    final store = FakeBookingStore();
    final renterId = FakeData.renterId;
    final ownerId = FakeData.ownerPrasantaId; // owner of item-1
    final item = FakeData.items.first;
    expect(item.ownerId, ownerId);

    final bookings = FakeBookingRepository(
      items: FakeItemRepository(),
      settings: FakeSettingsRepository(),
      store: store,
    );
    final inbox = FakeOwnerBookingRepository(store: store);
    final orders = FakeAdminOrderRepository(store: store);
    final pay = FakeRenterPaymentRepository(store: store);
    final verify = FakeAdminPaymentRepository(store: store);
    final owner = FakeOwnerHandoverRepository(store: store);
    final renter = FakeRenterHandoverRepository(store: store);
    final cases = FakeAdminCaseRepository(store: store);
    final ledger = FakeAdminLedgerRepository(store: store);
    final renterReviews = FakeReviewRepository(store: store);
    final ownerReviews =
        FakeReviewRepository(store: store, currentUserId: ownerId);
    final renterTerms = FakeTermsHistoryRepository(store: store);
    final ownerTerms =
        FakeTermsHistoryRepository(store: store, currentUserId: ownerId);
    final notes = FakeNotificationRepository(store: store);

    // 1. Renter: request (dates far from every demo booking).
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
    expect(b.renterPays, b.rentalFee + b.deposit);
    expect(b.ownerEarning, b.rentalFee - b.commissionAmount);
    expect(await renterTerms.myAcceptedTerms(bookingId: b.id), isEmpty);

    // 2. Owner: accept only with the tick.
    final rTerms = await inbox.ownerTerms(b.id);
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
    expect(store.byId(b.id).status, BookingStatus.ownerAccepted);
    expect(
      (await ownerTerms.myAcceptedTerms(bookingId: b.id)).first.asOwner,
      isTrue,
    );

    // 3. Admin: approve the order.
    await orders.approve(b.id);
    expect(store.byId(b.id).status, BookingStatus.awaitingPayment);

    // 4. Renter: no contact yet; pay with the tick.
    expect((await pay.contact(b.id)).unlocked, isFalse);
    final bTerms = await pay.bookingTerms(b.id, TermsAudience.renter);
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
      (await renterTerms.myAcceptedTerms(bookingId: b.id))
          .map((a) => a.terms.audience),
      [TermsAudience.renter],
    );

    // 5. Admin: the wrong amount is refused, the right one verifies.
    await expectLater(
      verify.verify(bookingId: b.id, amountReceived: b.renterPays - 1),
      _code('AMOUNT_MISMATCH'),
    );
    await verify.verify(bookingId: b.id, amountReceived: b.renterPays);
    expect(store.byId(b.id).status, BookingStatus.paymentVerified);
    final contact = await pay.contact(b.id);
    expect(contact.unlocked, isTrue);
    expect(contact.phone, isNotNull);
    final code = await pay.handoverCode(b.id);
    expect(code, matches(r'^\d{6}$'));

    // 6. Owner: handover with evidence and the code.
    Future<String> up(EvidenceKind kind) =>
        owner.uploadEvidence(b.id, _photo, kind);
    await owner.recordHandover(
      bookingId: b.id,
      code: code,
      itemPhotoPaths: [await up(EvidenceKind.item)],
      checklist: {for (final k in HandoverChecklist.items.keys) k: true},
      renterFacePath: await up(EvidenceKind.face),
      renterIdPhotoPath: await up(EvidenceKind.idPhoto),
    );
    expect(store.byId(b.id).status, BookingStatus.handedOver);

    // 7. Renter confirms receipt; Owner records the return.
    await renter.confirmReceipt(bookingId: b.id, ok: true);
    await owner.recordReturn(
      bookingId: b.id,
      photoPaths: [await up(EvidenceKind.returned)],
      noIssues: true,
    );
    expect(store.byId(b.id).status, BookingStatus.returned);

    // 8. Admin settles; two ledger lines; both paid outside the app and recorded.
    await cases.settle(b.id);
    expect(store.byId(b.id).status, BookingStatus.completed);
    final due = (await ledger.listLedger(status: LedgerStatus.due))
        .items
        .where((r) => r.bookingId == b.id)
        .toList();
    expect(due, hasLength(2));
    expect(
      due.firstWhere((r) => r.kind == LedgerEntryType.depositRefund).amount,
      b.deposit,
    );
    expect(
      due.firstWhere((r) => r.kind == LedgerEntryType.ownerEarning).amount,
      b.ownerEarning,
    );
    for (final r in due) {
      await ledger.markPaid(entryId: r.id, reference: 'PAID-${r.kind.name}');
    }
    expect(
      (await renter.settlement(b.id)).refund!.status,
      LedgerStatus.paid,
    );

    // 9. Both rate once.
    await renterReviews.submit(bookingId: b.id, rating: 5, comment: 'Great');
    await ownerReviews.submit(bookingId: b.id, rating: 4);
    await expectLater(
      renterReviews.submit(bookingId: b.id, rating: 3),
      _code('ALREADY_REVIEWED'),
    );
    final seen = await renterReviews.bookingReviews(b.id);
    expect(seen.mine!.rating, 5);
    expect(seen.theirs!.rating, 4);
    expect(seen.canReview, isFalse);

    // 10. The Renter's notification centre shows the booking at its final status.
    final list = await notes.list(limit: 100);
    expect(
      list.items.where((n) => n.bookingId == b.id).map((n) => n.event),
      contains('booking_completed'),
    );
    expect(store.byId(b.id).renterId, renterId);
  });
}
