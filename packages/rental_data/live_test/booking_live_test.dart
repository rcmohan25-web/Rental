@Timeout(Duration(minutes: 1))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show PaymentChannel;
import 'package:rental_data/rental_data.dart';
import 'package:rental_data/repositories/supabase/supabase_repositories.dart';

import 'support/local_stack.dart';
import 'support/people.dart';

/// One booking from sign-up to payout, through the repositories the app and the
/// admin panel use, against a real Supabase: Auth, database rules and private
/// photo storage. Needs the dev seed (terms and settings). The same story on
/// in-memory data is test/booking_lifecycle_test.dart.
void main() {
  const appVersion = '1.0.0+1';

  test('a booking from sign-up to payout', () async {
    final [owner, renter, admin, stranger] = await Future.wait([
      Person.signUp('Prasanta Owner'),
      Person.signUp('Mina Renter'),
      Person.newAdmin('Asha Admin'),
      Person.signUp('Sunil Stranger'),
    ]);
    await admin.setUpTwoStep();

    final listings = SupabaseListingRepository(owner.client);
    final inbox = SupabaseOwnerBookingRepository(owner.client);
    final ownerHandover = SupabaseOwnerHandoverRepository(owner.client);
    final bookings = SupabaseBookingRepository(renter.client);
    final payments = SupabaseRenterPaymentRepository(renter.client);
    final renterHandover = SupabaseRenterHandoverRepository(renter.client);
    final adminKyc = SupabaseAdminKycRepository(admin.client);
    final adminPayments = SupabaseAdminPaymentRepository(admin.client);
    final adminLedger = SupabaseAdminLedgerRepository(admin.client);

    // Both send their ID; the admin opens the photos and approves.
    for (final person in [owner, renter]) {
      await SupabaseKycRepository(person.client)
          .submitKyc(idPhoto: testPhoto, facePhoto: testPhoto);
    }
    // One at a time: the queue goes on where the last page ended.
    final queue = <PendingKyc>[];
    String? after;
    do {
      final page = await adminKyc.listPending(after: after, limit: 1);
      queue.addAll(page.items);
      after = page.next;
    } while (after != null);
    for (final person in [owner, renter]) {
      final waiting = queue.singleWhere((k) => k.userId == person.id);
      expect(await LocalStack.download(waiting.idPhotoUrl), testPhoto.bytes);
      await adminKyc.review(userId: person.id, approve: true);
    }

    // The Owner lists an item.
    final item = await listings.createListing(
      ListingInput(
        title: 'Camera for the live test',
        description: 'A camera with one lens and a charger.',
        category: 'Electronics',
        condition: 'Good',
        declaredValue: 20000,
        dailyPrice: 1500,
        deliveryFee: 200,
        pickupArea: 'Lalitpur',
        exactAddress: 'Jhamsikhel 3, Lalitpur',
        photos: [ListingPhoto.upload(testPhoto)],
      ),
    );

    // The Renter asks for three days. The server computes every amount.
    final today = DateTime.now();
    DateTime inDays(int n) => DateTime(today.year, today.month, today.day + n);
    final request = await bookings.createBookingRequest(
      itemId: item.id,
      startDate: inDays(2),
      endDate: inDays(4),
      idempotencyKey: LocalStack.newUuid(),
    );
    final id = request.id;
    expect(request.status, BookingStatus.requested);
    expect(request.rentalFee, 4500);
    expect(request.deposit, 4000);
    expect(request.renterPays, 8700);
    expect(request.ownerEarning, 4250);
    Future<BookingStatus> status() async =>
        (await bookings.getBooking(id)).status;

    // The Owner accepts with the terms. Both IDs are checked, so the order
    // needs no approval, and the dates are taken for everyone else.
    expect(
      (await inbox.listIncoming()).items.map((r) => r.booking.id),
      contains(id),
    );
    await inbox.accept(
      bookingId: id,
      termsId: (await inbox.ownerTerms(id)).id,
      termsAccepted: true,
      appVersion: appVersion,
    );
    expect(await status(), BookingStatus.awaitingPayment);
    expect((await inbox.incoming(id))?.booking.id, id);
    expect((await bookings.watchMyBooking(id).first)?.id, id);
    expect((await bookings.listMyBookings()).items.single.id, id);
    expect(await bookings.blockedDates(item.id), hasLength(1));

    // The Renter says where to deliver and pays by QR.
    await SupabaseDeliveryRepository(renter.client).setBookingDelivery(
      id,
      const DeliveryAddress(
        address: 'Baneshwor 10, Kathmandu',
        latitude: 27.6915,
        longitude: 85.342,
      ),
    );
    expect((await payments.contact(id)).unlocked, isFalse);
    await payments.submitPaymentProof(
      bookingId: id,
      termsId: (await payments.bookingTerms(id, TermsAudience.renter)).id,
      termsAccepted: true,
      channel: PaymentChannel.esewa,
      reference: 'LIVE-TEST-1',
      proof: testPhoto,
      appVersion: appVersion,
    );
    expect(await status(), BookingStatus.paymentSubmitted);

    // The admin compares the proof with the amount.
    final proof = (await adminPayments.listPending())
        .items
        .singleWhere((p) => p.bookingId == id);
    expect(proof.expectedAmount, 8700);
    expect(await LocalStack.download(proof.proofUrl), testPhoto.bytes);
    expect(
      await errorCode(
        () => adminPayments.verify(bookingId: id, amountReceived: 8699),
      ),
      'AMOUNT_MISMATCH',
    );
    await adminPayments.verify(bookingId: id, amountReceived: 8700);
    expect(await status(), BookingStatus.paymentVerified);

    // Only now do the two see each other's contact, and nobody else does.
    expect((await payments.contact(id)).phone, isNotNull);
    final contact =
        await SupabaseRenterPaymentRepository(owner.client).contact(id);
    expect(contact.exactAddress, contains('Baneshwor'));
    expect(
      await errorCode(
        () => SupabaseRenterPaymentRepository(stranger.client).contact(id),
      ),
      isNotNull,
    );
    expect(
      await SupabaseBookingRepository(stranger.client).listMyBookings(),
      isEmpty,
    );

    // Handover: evidence, then the code the Renter shows.
    final code = await payments.handoverCode(id);
    expect(
      await errorCode(
        () => SupabaseRenterPaymentRepository(owner.client).handoverCode(id),
      ),
      'NOT_ALLOWED',
    );
    Future<String> upload(EvidenceKind kind) =>
        ownerHandover.uploadEvidence(id, testPhoto, kind);
    final evidence = [
      await upload(EvidenceKind.item),
      await upload(EvidenceKind.face),
      await upload(EvidenceKind.idPhoto),
    ];
    Future<void> handOver(String code) => ownerHandover.recordHandover(
          bookingId: id,
          code: code,
          itemPhotoPaths: [evidence[0]],
          checklist: {for (final k in HandoverChecklist.items.keys) k: true},
          renterFacePath: evidence[1],
          renterIdPhotoPath: evidence[2],
        );
    final wrong = code == '000000' ? '111111' : '000000';
    expect(await errorCode(() => handOver(wrong)), 'CODE_INVALID');
    expect(await status(), BookingStatus.paymentVerified);
    await handOver(code);
    expect(await status(), BookingStatus.handedOver);
    await renterHandover.confirmReceipt(bookingId: id, ok: true);

    // Return, settlement and the two payouts.
    await ownerHandover.recordReturn(
      bookingId: id,
      photoPaths: [await upload(EvidenceKind.returned)],
      noIssues: true,
    );
    expect(await status(), BookingStatus.returned);
    await SupabaseAdminCaseRepository(admin.client).settle(id);
    expect(await status(), BookingStatus.completed);

    final due = (await adminLedger.listLedger(status: LedgerStatus.due))
        .items
        .where((row) => row.bookingId == id)
        .toList();
    expect({
      for (final row in due) row.kind: (row.userId, row.amount),
    }, {
      LedgerEntryType.depositRefund: (renter.id, 4000),
      LedgerEntryType.ownerEarning: (owner.id, 4250),
    });
    for (final row in due) {
      await adminLedger.markPaid(entryId: row.id, reference: 'PAID-1');
    }
    expect(
      (await renterHandover.settlement(id)).refund!.status,
      LedgerStatus.paid,
    );
    final earning = (await ownerHandover.earnings())
        .items
        .singleWhere((line) => line.bookingId == id);
    expect((earning.status, earning.amount), (LedgerStatus.paid, 4250));
    expect((await ownerHandover.earningTotals()).paid, 4250);
    expect(
      (await adminLedger.totals(LedgerStatus.paid)).earnings,
      greaterThanOrEqualTo(4250),
    );
  });
}
