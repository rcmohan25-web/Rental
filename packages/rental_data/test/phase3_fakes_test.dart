import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

/// Build 0.6: the Phase 3 fakes follow the same rules as the SQL (handover code with five
/// attempts, return, damage, settlement, case decisions, payouts) on one shared store.
Matcher _code(String code) =>
    throwsA(isA<AppException>().having((e) => e.code, 'code', code));

final ImageUpload _photo = ImageUpload(bytes: Uint8List.fromList([1, 2, 3]));

void main() {
  late FakeBookingStore store;
  late FakeAdminPaymentRepository payments;
  late FakeRenterHandoverRepository renter;
  late FakeBorrowerHandoverRepository borrower;
  late FakeAdminCaseRepository cases;
  late FakeAdminLedgerRepository ledger;

  setUp(() {
    store = FakeBookingStore();
    payments = FakeAdminPaymentRepository(store: store);
    renter = FakeRenterHandoverRepository(store: store);
    borrower = FakeBorrowerHandoverRepository(
      store: store,
      currentUserId: FakeData.otherBorrowerId,
    );
    cases = FakeAdminCaseRepository(store: store);
    ledger = FakeAdminLedgerRepository(store: store);
  });

  Future<Map<String, String>> evidence(String bookingId) async => {
        'item':
            await renter.uploadEvidence(bookingId, _photo, EvidenceKind.item),
        'face':
            await renter.uploadEvidence(bookingId, _photo, EvidenceKind.face),
        'id': await renter.uploadEvidence(
          bookingId,
          _photo,
          EvidenceKind.idPhoto,
        ),
      };

  Future<void> handOver(String bookingId, String code) async {
    final paths = await evidence(bookingId);
    await renter.recordHandover(
      bookingId: bookingId,
      code: code,
      itemPhotoPaths: [paths['item']!],
      checklist: {for (final k in HandoverChecklist.items.keys) k: true},
      borrowerFacePath: paths['face']!,
      borrowerIdPhotoPath: paths['id']!,
    );
  }

  test('smooth lifecycle: code, receipt, return, settle, payout', () async {
    await payments.verify(
      bookingId: 'demo-paid',
      amountReceived: store.byId('demo-paid').borrowerPays,
    );
    final code = store.handoverCodes['demo-paid']!;
    final wrong = code == '000000' ? '111111' : '000000';

    final check = await renter.handoverCheck('demo-paid');
    expect(check.attemptsLeft, 5);
    expect(check.borrowerVerified, isTrue);

    await expectLater(
      handOver('demo-paid', wrong),
      throwsA(
        isA<HandoverCodeRejected>().having((e) => e.attemptsLeft, 'left', 4),
      ),
    );
    expect(store.byId('demo-paid').status, BookingStatus.paymentVerified);

    await handOver('demo-paid', code);
    expect(store.byId('demo-paid').status, BookingStatus.handedOver);
    await expectLater(handOver('demo-paid', code), _code('INVALID_STATE'));

    await expectLater(
      borrower.confirmReceipt(bookingId: 'demo-paid', ok: false),
      _code('NOTE_REQUIRED'),
    );
    await borrower.confirmReceipt(bookingId: 'demo-paid', ok: true);
    expect((await borrower.receipt('demo-paid'))!.conditionOk, isTrue);

    final back = await renter.uploadEvidence(
      'demo-paid',
      _photo,
      EvidenceKind.returned,
    );
    await renter.recordReturn(
      bookingId: 'demo-paid',
      photoPaths: [back],
      noIssues: true,
    );
    expect(store.byId('demo-paid').status, BookingStatus.returned);

    final settleQueue = await cases.listCases(CaseQueue.settle);
    expect(settleQueue.map((c) => c.booking.id), contains('demo-paid'));

    await cases.settle('demo-paid');
    expect(store.byId('demo-paid').status, BookingStatus.completed);

    final view = await borrower.settlement('demo-paid');
    expect(view.entries, hasLength(1));
    expect(view.refund!.amount, store.byId('demo-paid').deposit);
    expect(view.refund!.status, LedgerStatus.due);

    final due = await ledger.listLedger(status: LedgerStatus.due);
    final refund = due.firstWhere(
      (r) =>
          r.bookingId == 'demo-paid' && r.kind == LedgerEntryType.depositRefund,
    );
    await expectLater(
      ledger.markPaid(entryId: refund.id, reference: ' '),
      _code('REASON_REQUIRED'),
    );
    await ledger.markPaid(entryId: refund.id, reference: 'ESW-1');
    expect(
      (await borrower.settlement('demo-paid')).refund!.status,
      LedgerStatus.paid,
    );

    final earnings = await renter.earnings();
    expect(
      earnings.where((e) => e.bookingId == 'demo-paid').single.status,
      LedgerStatus.due,
    );
  });

  test('five wrong codes lock; an admin reset gives a new code', () async {
    await payments.verify(
      bookingId: 'demo-paid',
      amountReceived: store.byId('demo-paid').borrowerPays,
    );
    final wrong =
        store.handoverCodes['demo-paid'] == '000000' ? '111111' : '000000';
    for (var i = 0; i < 4; i++) {
      await expectLater(handOver('demo-paid', wrong), _code('CODE_INVALID'));
    }
    await expectLater(handOver('demo-paid', wrong), _code('CODE_LOCKED'));
    await expectLater(
      handOver('demo-paid', store.handoverCodes['demo-paid']!),
      _code('CODE_LOCKED'),
    );
    final queue = await cases.listCases(CaseQueue.handover);
    expect(
      queue.firstWhere((c) => c.booking.id == 'demo-paid').flags,
      contains(CaseFlag.codeLocked),
    );

    await expectLater(
      cases.resetHandoverCode('demo-paid', reason: ' '),
      _code('REASON_REQUIRED'),
    );
    await cases.resetHandoverCode('demo-paid', reason: 'Borrower mistyped');
    expect((await renter.handoverCheck('demo-paid')).attemptsLeft, 5);
    await handOver('demo-paid', store.handoverCodes['demo-paid']!);
    expect(store.byId('demo-paid').status, BookingStatus.handedOver);
  });

  test('damage case: dispute, then the whole deposit to the Renter', () async {
    final disputes = await cases.listCases(CaseQueue.disputes);
    final damaged = disputes.firstWhere((c) => c.booking.id == 'demo-damage');
    expect(
      damaged.flags,
      containsAll([
        CaseFlag.damageReport,
        CaseFlag.returnIssue,
        CaseFlag.receiptConcern,
      ]),
    );
    await expectLater(cases.settle('demo-damage'), _code('OPEN_CASE_EXISTS'));

    final detail = await cases.getCase('demo-damage');
    expect(detail.pickup!.borrowerIdPhotoUrl, isNotNull);
    expect(detail.openClaim, isNotNull);

    await expectLater(
      cases.resolve(
        bookingId: 'demo-damage',
        decision: CaseDecision.openDispute,
        note: ' ',
      ),
      _code('NOTE_REQUIRED'),
    );
    await cases.resolve(
      bookingId: 'demo-damage',
      decision: CaseDecision.openDispute,
      note: 'Comparing photos',
    );
    expect(store.byId('demo-damage').status, BookingStatus.disputed);

    final deposit = store.byId('demo-damage').deposit;
    await expectLater(
      cases.resolve(
        bookingId: 'demo-damage',
        decision: CaseDecision.deduct,
        deductionAmount: deposit + 1,
        note: 'Too much',
      ),
      _code('INVALID_VALUE'),
    );
    await cases.resolve(
      bookingId: 'demo-damage',
      decision: CaseDecision.deduct,
      deductionAmount: deposit,
      note: 'Whole deposit to the Renter',
    );
    final closed = await cases.getCase('demo-damage');
    expect(closed.booking.status, BookingStatus.completed);
    expect(closed.record!.recoverableAmount, 5000);
    final refund = closed.ledger
        .firstWhere((r) => r.kind == LedgerEntryType.depositRefund);
    expect(refund.amount, 0);
    expect(refund.status, LedgerStatus.paid);
  });

  test('late return is settled with the late fee; overdue can be opened',
      () async {
    // Build 0.7: the late rule is approved, so a late return waits in Settle, not Disputes.
    final late = (await cases.listCases(CaseQueue.settle))
        .firstWhere((c) => c.booking.id == 'demo-late');
    expect(late.flags, contains(CaseFlag.lateReturn));
    expect(late.lateDays, greaterThan(0));
    final b = store.byId('demo-late');
    await cases.settle('demo-late');
    expect(store.byId('demo-late').status, BookingStatus.completed);
    final rows = store.ledger.where((e) => e.bookingId == 'demo-late');
    final earning = rows.singleWhere((e) => e.kind == 'lender_earning').amount;
    final refund = rows.singleWhere((e) => e.kind == 'deposit_refund').amount;
    // The fee moves from the refund to the earning; nothing is lost.
    expect(earning + refund, b.renterEarning + b.deposit);
    expect(earning, greaterThan(b.renterEarning));
    expect(store.cases['demo-late']!.decision, 'deduct');

    await cases.resolve(
      bookingId: 'demo-overdue',
      decision: CaseDecision.openDispute,
      note: 'Not back',
    );
    expect(store.byId('demo-overdue').status, BookingStatus.disputed);
    await expectLater(
      cases.resolve(
        bookingId: 'demo-overdue',
        decision: CaseDecision.noDeduction,
        note: 'Without a return',
      ),
      _code('INVALID_STATE'),
    );
  });

  test('users: search, suspend with a reason, admins protected', () async {
    final users = FakeAdminUserRepository();
    final found = await users.listUsers(search: 'sita');
    expect(found.single.displayName, 'Sita Maharjan');
    await expectLater(
      users.setStatus(
        userId: found.single.id,
        status: AccountStatus.suspended,
        reason: '',
      ),
      _code('REASON_REQUIRED'),
    );
    await users.setStatus(
      userId: found.single.id,
      status: AccountStatus.suspended,
      reason: 'Reported twice',
    );
    expect(
      (await users.listUsers(search: 'sita')).single.status,
      AccountStatus.suspended,
    );
    await expectLater(
      users.setStatus(
        userId: FakeIdentityStore.adminId,
        status: AccountStatus.suspended,
        reason: 'x',
      ),
      _code('CANNOT_TARGET_ADMIN'),
    );
  });

  test('wire parsing: database ledger kinds and numeric strings', () {
    expect(ledgerTypeFromDb('lender_earning'), LedgerEntryType.renterEarning);
    expect(ledgerTypeFromDb('deposit_refund'), LedgerEntryType.depositRefund);
    expect(nprOrNull('9450.00'), 9450);
    expect(nprOrNull(9450.0), 9450);
    final row = AdminLedgerRow.fromJson({
      'id': 'l1',
      'booking_id': 'b1',
      'user_id': 'u1',
      'kind': 'lender_earning',
      'amount': '9450.00',
      'status': 'due',
      'created_at': '2026-12-01T10:00:00Z',
      'item_title': 'Camera',
      'user_name': 'Prasanta',
      'payout_details': {'esewa': '9800000001'},
    });
    expect(row.amount, 9450);
    expect(row.payoutText, 'esewa: 9800000001');
  });
}
