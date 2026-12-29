import 'dart:async';

import 'package:rental_core/rental_core.dart' show AppException, Money;

import '../../models/models.dart';
import '../owner_handover_repository.dart'
    show HandoverChecklist, HandoverCodeRejected;
import 'fake_data.dart';

/// The latest payment of one fake booking.
class FakePaymentRow {
  FakePaymentRow({
    required this.channel,
    required this.reference,
    required this.submittedAt,
    this.status = PaymentStatus.submitted,
    this.reason,
    this.amountReceived,
  });

  String channel;
  String reference;
  DateTime submittedAt;
  PaymentStatus status;
  String? reason;
  int? amountReceived;
}

/// Pickup or return evidence of one fake booking. Paths are placeholder image URLs.
class FakeEvidence {
  FakeEvidence({
    required this.recordedAt,
    required this.itemPhotos,
    this.checklist,
    this.facePath,
    this.idPath,
    this.noIssues,
    this.note,
  });

  final DateTime recordedAt;
  final List<String> itemPhotos;
  final Map<String, bool>? checklist;
  final String? facePath;
  final String? idPath;
  final bool? noIssues;
  final String? note;

  Map<String, dynamic> toJson() => {
        'recorded_at': recordedAt.toUtc().toIso8601String(),
        'item_photo_paths': itemPhotos,
        'checklist': checklist,
        'borrower_face_path': facePath,
        'borrower_id_photo_path': idPath,
        'no_issues': noIssues,
        'note': note,
      };
}

class FakeReceipt {
  FakeReceipt({required this.ok, required this.confirmedAt, this.note});

  final bool ok;
  final String? note;
  final DateTime confirmedAt;

  Map<String, dynamic> toJson() => {
        'condition_ok': ok,
        'note': note,
        'confirmed_at': confirmedAt.toUtc().toIso8601String(),
      };
}

class FakeDamage {
  FakeDamage({
    required this.id,
    required this.description,
    required this.claimedAmount,
    required this.photos,
    required this.createdAt,
    this.status = 'open',
  });

  final String id;
  final String description;
  final int claimedAmount;
  final List<String> photos;
  final DateTime createdAt;
  String status;
  DateTime? escalatedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'description': description,
        'photo_paths': photos,
        'claimed_amount': claimedAmount,
        'status': status,
        'created_at': createdAt.toUtc().toIso8601String(),
        'escalated_at': escalatedAt?.toUtc().toIso8601String(),
      };
}

/// The admin record of one fake case (`booking_cases`).
class FakeCase {
  DateTime? openedAt;
  String? openNote;
  DateTime? escalatedAt;
  String? escalationNote;
  String? decision;
  int? deduction;
  int? recoverable;
  String? resolutionNote;
  DateTime? resolvedAt;

  Map<String, dynamic> toJson() => {
        'opened_at': openedAt?.toUtc().toIso8601String(),
        'open_note': openNote,
        'escalated_at': escalatedAt?.toUtc().toIso8601String(),
        'escalation_note': escalationNote,
        'decision': decision,
        'deduction_amount': deduction,
        'recoverable_amount': recoverable,
        'resolution_note': resolutionNote,
        'resolved_at': resolvedAt?.toUtc().toIso8601String(),
      };
}

/// One fake `ledger_entries` row. [kind] uses the database values (lender_earning,
/// deposit_refund) so the fakes go through the same parsing as Supabase.
class FakeLedgerRow {
  FakeLedgerRow({
    required this.id,
    required this.bookingId,
    required this.userId,
    required this.kind,
    required this.amount,
    required this.createdAt,
    this.status = 'due',
    this.reference,
    this.paidAt,
  });

  final String id;
  final String bookingId;
  final String userId;
  final String kind;
  final int amount;
  final DateTime createdAt;
  String status;
  String? reference;
  DateTime? paidAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'booking_id': bookingId,
        'user_id': userId,
        'kind': kind,
        'amount': amount,
        'status': status,
        'reference': reference,
        'paid_at': paidAt?.toUtc().toIso8601String(),
        'created_at': createdAt.toUtc().toIso8601String(),
      };
}

/// Attempts and lock of one handover code. The code itself stays in
/// [FakeBookingStore.handoverCodes].
class FakeCodeState {
  int attempts = 0;
  DateTime? lockedAt;
  DateTime? usedAt;
  int resetCount = 0;
}

/// The in-memory "database" shared by the booking fakes of the Renter, the Owner and the
/// admin, so a request can be followed from the first tap to the payout without a server.
/// It also holds handover, return, damage, case and ledger records and applies
/// the same rules as the SQL (docs/api-contract.md). Fake data only.
class FakeBookingStore {
  /// Who blocked whom, shared by conversations and booking requests.
  final Set<(String blocker, String blocked)> blocks = {};

  bool isBlocked(String a, String b) =>
      blocks.contains((a, b)) || blocks.contains((b, a));

  /// The mode for new requests, switched by FakeMarketplaceRepository.
  MarketplaceConfig marketplace =
      const MarketplaceConfig(mode: MarketplaceMode.managedRental, version: 1);

  final List<Booking> bookings = [];
  final Map<String, FakePaymentRow> payments = {};
  final Map<String, String> handoverCodes = {};

  // Handover, return and settlement.
  final Map<String, FakeCodeState> codeStates = {};
  final Map<String, FakeEvidence> pickups = {};
  final Map<String, FakeEvidence> returns = {};
  final Map<String, FakeReceipt> receipts = {};
  final Map<String, List<FakeDamage>> damage = {};
  final Map<String, FakeCase> cases = {};
  final List<FakeLedgerRow> ledger = [];
  final Map<String, DateTime> returnedAt = {};
  final Set<String> overdue = {};

  /// Fake values of the admin settings used by the handover and settlement rules.
  int returnGraceHours = 24;
  int legalActionPeriodDays = 14;

  bool _seeded = false;
  bool _adminDemo = false;
  bool _caseDemo = false;
  int _counter = 0;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  /// Fires after every change.
  Stream<void> get changes => _changes.stream;

  /// The first caller decides the seed; later calls do nothing.
  void ensureSeeded(DateTime today, {List<Booking>? seed}) {
    if (_seeded) return;
    _seeded = true;
    bookings.addAll(seed ?? FakeData.seedBookings(today));
  }

  /// Two orders for the admin screens: one waiting for approval, one with a payment to check.
  void ensureAdminDemo(DateTime today) {
    if (_adminDemo) return;
    _adminDemo = true;
    bookings.add(
      _demo(
        'demo-accepted',
        FakeData.items[1],
        BookingStatus.ownerAccepted,
        today,
        12,
      ),
    );
    final paid = _demo(
      'demo-paid',
      FakeData.items[2],
      BookingStatus.paymentSubmitted,
      today,
      15,
    );
    bookings.add(paid);
    payments[paid.id] = FakePaymentRow(
      channel: 'esewa',
      reference: 'ESW-DEMO-1',
      submittedAt: DateTime.now().toUtc(),
    );
  }

  /// Demo cases for the admin screens and the Owner earnings: one per queue.
  void ensureCaseDemo(DateTime today) {
    if (_caseDemo) return;
    _caseDemo = true;
    final now = DateTime.now();
    String pic(String id, String what, int n) =>
        'https://picsum.photos/seed/$id-$what-$n/600/400';
    FakeEvidence pickupOf(String id, DateTime at) => FakeEvidence(
          recordedAt: at,
          itemPhotos: [pic(id, 'pickup', 1), pic(id, 'pickup', 2)],
          checklist: {
            for (final key in HandoverChecklist.items.keys) key: true,
          },
          facePath: pic(id, 'face', 1),
          idPath: pic(id, 'id', 1),
        );
    void verified(Booking b) {
      payments[b.id] = FakePaymentRow(
        channel: 'khalti',
        reference: 'KHL-${b.id}',
        submittedAt: now.toUtc(),
        status: PaymentStatus.verified,
        amountReceived: b.renterPays,
      );
    }

    // Ready to settle: returned on time, no issue.
    final smooth = _demo(
      'demo-returned',
      FakeData.items[10],
      BookingStatus.returned,
      today,
      -1,
    );
    bookings.add(smooth);
    verified(smooth);
    pickups[smooth.id] =
        pickupOf(smooth.id, now.subtract(const Duration(days: 1)));
    receipts[smooth.id] = FakeReceipt(ok: true, confirmedAt: now);
    returns[smooth.id] = FakeEvidence(
      recordedAt: now,
      itemPhotos: [pic(smooth.id, 'return', 1)],
      noIssues: true,
    );
    returnedAt[smooth.id] = now;

    // Damage: issue at return, damage claim and a receipt concern.
    final damaged = _demo(
      'demo-damage',
      FakeData.items[3],
      BookingStatus.returned,
      today,
      -4,
    );
    final damagedReturn = DateTime(
      damaged.endDate.year,
      damaged.endDate.month,
      damaged.endDate.day,
      12,
    );
    bookings.add(damaged);
    verified(damaged);
    pickups[damaged.id] = pickupOf(damaged.id, damaged.startDate);
    receipts[damaged.id] = FakeReceipt(
      ok: false,
      note: 'A small scratch on the lens hood was already there.',
      confirmedAt: damaged.startDate,
    );
    returns[damaged.id] = FakeEvidence(
      recordedAt: damagedReturn,
      itemPhotos: [pic(damaged.id, 'return', 1), pic(damaged.id, 'return', 2)],
      noIssues: false,
      note: 'The front glass is cracked.',
    );
    returnedAt[damaged.id] = damagedReturn;
    damage[damaged.id] = [
      FakeDamage(
        id: 'demo-damage-report',
        description: 'Front glass cracked, needs replacement.',
        claimedAmount: damaged.deposit + 5000,
        photos: [pic(damaged.id, 'damage', 1)],
        createdAt: damagedReturn,
      ),
    ];

    // Late return: back today, ended nine days ago.
    final late = _demo(
      'demo-late',
      FakeData.items[4],
      BookingStatus.returned,
      today,
      -10,
    );
    bookings.add(late);
    verified(late);
    pickups[late.id] = pickupOf(late.id, late.startDate);
    returns[late.id] = FakeEvidence(
      recordedAt: now,
      itemPhotos: [pic(late.id, 'return', 1)],
      noIssues: true,
    );
    returnedAt[late.id] = now;

    // Not returned and past the grace period.
    final notBack = _demo(
      'demo-overdue',
      FakeData.items[5],
      BookingStatus.handedOver,
      today,
      -6,
    );
    bookings.add(notBack);
    verified(notBack);
    pickups[notBack.id] = pickupOf(notBack.id, notBack.startDate);

    // Locked handover code (five wrong tries).
    final locked = _demo(
      'demo-locked',
      FakeData.items[6],
      BookingStatus.paymentVerified,
      today,
      2,
    );
    bookings.add(locked);
    verified(locked);
    handoverCodes[locked.id] = codeFor(locked.id);
    codeStates[locked.id] = FakeCodeState()
      ..attempts = 5
      ..lockedAt = now;

    // Settled earlier: the Owner earning is due, the refund already paid.
    final settled = _demo(
      'demo-settled',
      FakeData.items[7],
      BookingStatus.completed,
      today,
      -20,
    );
    bookings.add(settled);
    verified(settled);
    ledger
      ..add(
        FakeLedgerRow(
          id: 'demo-ledger-earning',
          bookingId: settled.id,
          userId: settled.ownerId,
          kind: 'lender_earning',
          amount: settled.ownerEarning,
          createdAt: now.subtract(const Duration(days: 17)),
        ),
      )
      ..add(
        FakeLedgerRow(
          id: 'demo-ledger-refund',
          bookingId: settled.id,
          userId: settled.renterId,
          kind: 'deposit_refund',
          amount: settled.deposit,
          createdAt: now.subtract(const Duration(days: 17)),
          status: 'paid',
          reference: 'ESW-REFUND-DEMO',
          paidAt: now.subtract(const Duration(days: 16)),
        ),
      );
  }

  String nextId() => 'fake-booking-${++_counter}';

  void add(Booking booking) {
    bookings.add(booking);
    notify();
  }

  void replace(Booking updated) {
    final index = bookings.indexWhere((b) => b.id == updated.id);
    if (index == -1) return;
    bookings[index] = updated;
    notify();
  }

  Booking byId(String id) => bookings.firstWhere(
        (b) => b.id == id,
        orElse: () =>
            throw const AppException('Not found.', code: 'NOT_ALLOWED'),
      );

  /// A fake six-digit code, stable for one booking.
  String codeFor(String bookingId) =>
      (100000 + bookingId.hashCode.abs() % 900000).toString();

  void notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  Future<void> close() => _changes.close();

  // ======================================================================= Handover and settlement rules
  // Each method mirrors one RPC of migrations 20261203010000/010100. Keep them in step.

  Never _fail(String code) => throw AppException(code, code: code);

  String _id(String prefix) => '$prefix-${++_counter}';

  String itemTitle(String itemId) {
    final matches = FakeData.items.where((i) => i.id == itemId);
    return matches.isEmpty ? 'Item' : matches.first.title;
  }

  String? _ownerName(String itemId) {
    final matches = FakeData.items.where((i) => i.id == itemId);
    return matches.isEmpty ? 'Owner' : matches.first.ownerFirstName;
  }

  FakeCodeState codeState(String bookingId) =>
      codeStates.putIfAbsent(bookingId, FakeCodeState.new);

  /// Midnight after the last booked day (dates are inclusive).
  DateTime dueAt(Booking b) =>
      DateTime(b.endDate.year, b.endDate.month, b.endDate.day + 1);

  bool pastGrace(Booking b) =>
      DateTime.now().isAfter(dueAt(b).add(Duration(hours: returnGraceHours)));

  /// The booking as the server returns it, with the handover flags filled in.
  Map<String, dynamic> bookingJson(Booking b) => {
        ...b.toJson(),
        'is_overdue': overdue.contains(b.id),
        'receipt_confirmed_at':
            receipts[b.id]?.confirmedAt.toUtc().toIso8601String(),
        'has_damage_report':
            (damage[b.id] ?? const []).any((d) => d.status != 'resolved'),
      };

  /// `record_handover`. Evidence first, then the code; a wrong code is counted.
  void recordHandover(
    String bookingId, {
    required String actorId,
    required String code,
    required List<String> itemPhotos,
    required Map<String, bool> checklist,
    required String facePath,
    required String idPath,
  }) {
    final b = byId(bookingId);
    if (b.ownerId != actorId) _fail('NOT_ALLOWED');
    if (b.status != BookingStatus.paymentVerified) _fail('INVALID_STATE');
    final state = codeState(bookingId);
    if (state.usedAt != null) _fail('CODE_USED');
    if (state.lockedAt != null) _fail('CODE_LOCKED');
    if (checklist.isEmpty || itemPhotos.isEmpty) _fail('EVIDENCE_MISSING');
    if (itemPhotos.length > 5) _fail('INVALID_VALUE');
    if (facePath.isEmpty ||
        idPath.isEmpty ||
        facePath == idPath ||
        itemPhotos.contains(facePath) ||
        itemPhotos.contains(idPath)) {
      _fail('EVIDENCE_MISSING');
    }
    final expected = handoverCodes[bookingId] ?? codeFor(bookingId);
    if (code.trim() != expected) {
      state.attempts += 1;
      final nowLocked = state.attempts >= 5;
      if (nowLocked) state.lockedAt = DateTime.now();
      notify();
      throw HandoverCodeRejected(
        attemptsLeft: nowLocked ? 0 : 5 - state.attempts,
        locked: nowLocked,
      );
    }
    state.usedAt = DateTime.now();
    pickups[bookingId] = FakeEvidence(
      recordedAt: DateTime.now(),
      itemPhotos: List.of(itemPhotos),
      checklist: Map.of(checklist),
      facePath: facePath,
      idPath: idPath,
    );
    replace(b.copyWith(status: BookingStatus.handedOver));
  }

  /// `confirm_receipt`.
  void confirmReceipt(
    String bookingId, {
    required String actorId,
    required bool ok,
    String? note,
  }) {
    final b = byId(bookingId);
    if (b.renterId != actorId) _fail('NOT_ALLOWED');
    if (b.status != BookingStatus.handedOver || receipts[bookingId] != null) {
      _fail('INVALID_STATE');
    }
    final text = note?.trim() ?? '';
    if (!ok && text.isEmpty) _fail('NOTE_REQUIRED');
    receipts[bookingId] = FakeReceipt(
      ok: ok,
      note: text.isEmpty ? null : text,
      confirmedAt: DateTime.now(),
    );
    notify();
  }

  /// `record_return`. A disputed (overdue) booking without a return keeps its status.
  void recordReturn(
    String bookingId, {
    required String actorId,
    required List<String> photos,
    required bool noIssues,
    String? note,
  }) {
    final b = byId(bookingId);
    if (b.ownerId != actorId) _fail('NOT_ALLOWED');
    final allowed = b.status == BookingStatus.handedOver ||
        (b.status == BookingStatus.disputed && returns[bookingId] == null);
    if (!allowed || pickups[bookingId] == null) _fail('INVALID_STATE');
    final text = note?.trim() ?? '';
    if (!noIssues && text.isEmpty) _fail('NOTE_REQUIRED');
    if (photos.isEmpty) _fail('EVIDENCE_MISSING');
    if (photos.length > 5) _fail('INVALID_VALUE');
    final now = DateTime.now();
    returns[bookingId] = FakeEvidence(
      recordedAt: now,
      itemPhotos: List.of(photos),
      noIssues: noIssues,
      note: text.isEmpty ? null : text,
    );
    returnedAt[bookingId] = now;
    if (b.status == BookingStatus.disputed) {
      notify();
    } else {
      replace(b.copyWith(status: BookingStatus.returned));
    }
  }

  /// `report_damage`.
  void reportDamage(
    String bookingId, {
    required String actorId,
    required String description,
    required List<String> photos,
    required int claimedAmount,
  }) {
    final b = byId(bookingId);
    if (b.ownerId != actorId) _fail('NOT_ALLOWED');
    final allowed = b.status == BookingStatus.returned ||
        (b.status == BookingStatus.disputed && returns[bookingId] != null);
    if (!allowed) _fail('INVALID_STATE');
    final list = damage.putIfAbsent(bookingId, () => []);
    if (list.any((d) => d.status != 'resolved')) _fail('INVALID_STATE');
    if (claimedAmount < 0 || description.trim().isEmpty) _fail('INVALID_VALUE');
    if (photos.isEmpty) _fail('EVIDENCE_MISSING');
    if (photos.length > 5) _fail('INVALID_VALUE');
    list.add(
      FakeDamage(
        id: _id('fake-damage'),
        description: description.trim(),
        claimedAmount: claimedAmount,
        photos: List.of(photos),
        createdAt: DateTime.now(),
      ),
    );
    notify();
  }

  /// Flags of `admin_list_cases`, as wire values.
  List<String> flagsOf(Booking b) {
    final returned = returnedAt[b.id];
    final state = codeStates[b.id];
    return [
      if (receipts[b.id]?.ok == false) 'receipt_concern',
      if (returns[b.id]?.noIssues == false) 'return_issue',
      if ((damage[b.id] ?? const []).any((d) => d.status != 'resolved'))
        'damage_report',
      if (returned != null && _dateOnly(returned).isAfter(b.endDate))
        'late_return',
      if (overdue.contains(b.id) ||
          (b.status == BookingStatus.handedOver && pastGrace(b)))
        'overdue',
      if (cases[b.id]?.escalatedAt != null) 'escalated',
      if (state != null && state.lockedAt != null && state.usedAt == null)
        'code_locked',
    ];
  }

  int lateDaysOf(Booking b) {
    final until = _dateOnly(returnedAt[b.id] ?? DateTime.now());
    final days = until.difference(b.endDate).inDays;
    return days < 0 ? 0 : days;
  }

  static DateTime _dateOnly(DateTime t) => DateTime(t.year, t.month, t.day);

  /// One element of `admin_list_cases`.
  Map<String, dynamic> caseRow(Booking b) {
    final pay = payments[b.id];
    final k = cases[b.id];
    return {
      'booking': bookingJson(b),
      'item_title': itemTitle(b.itemId),
      'lender_name': _ownerName(b.itemId),
      'borrower_name': 'Bikash Thapa',
      'lender_kyc': 'verified',
      'borrower_kyc': 'verified',
      'payment': pay == null
          ? null
          : {
              'status': pay.status.wire,
              'channel': pay.channel,
              'reference': pay.reference,
              'proof_path': 'fake/proof.jpg',
              'amount_received': pay.amountReceived,
              'reason': pay.reason,
              'submitted_at': pay.submittedAt.toUtc().toIso8601String(),
            },
      'flags': flagsOf(b),
      'late_days': lateDaysOf(b),
      'decision': k?.decision,
      'deduction_amount': k?.deduction,
      'recoverable_amount': k?.recoverable,
    };
  }

  /// `admin_list_cases(p_queue)`.
  List<Map<String, dynamic>> listCases(String queue) {
    final rows = <Booking>[];
    for (final b in bookings) {
      final flags = flagsOf(b);
      final include = switch (queue) {
        'handover' => b.status == BookingStatus.paymentVerified ||
            b.status == BookingStatus.handedOver,
        // A late return alone is settled with the approved late fee.
        'settle' => b.status == BookingStatus.returned &&
            flags.every((f) => f == 'late_return'),
        'disputes' => b.status == BookingStatus.disputed ||
            (b.status == BookingStatus.returned &&
                flags.any((f) => f != 'late_return')) ||
            (b.status == BookingStatus.handedOver && pastGrace(b)),
        'closed' => b.status == BookingStatus.completed,
        _ => _fail('INVALID_VALUE'),
      };
      if (include) rows.add(b);
    }
    if (queue == 'closed') {
      rows.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } else {
      rows.sort((a, b) => a.endDate.compareTo(b.endDate));
    }
    return [for (final b in rows) caseRow(b)];
  }

  /// `admin_get_case`.
  Map<String, dynamic> getCase(String bookingId) {
    final b = byId(bookingId);
    final state = codeStates[b.id];
    final hasCode = state != null || handoverCodes.containsKey(b.id);
    return {
      ...caseRow(b),
      'pickup': pickups[b.id]?.toJson(),
      'return': returns[b.id]?.toJson(),
      'receipt': receipts[b.id]?.toJson(),
      'damage': [
        for (final d in damage[b.id] ?? const <FakeDamage>[]) d.toJson(),
      ],
      'case': cases[b.id]?.toJson(),
      'code': hasCode
          ? {
              'attempts': state?.attempts ?? 0,
              'locked': state?.lockedAt != null,
              'used': state?.usedAt != null,
              'reset_count': state?.resetCount ?? 0,
            }
          : null,
      'ledger': [
        for (final e in ledger.where((e) => e.bookingId == b.id)) e.toJson(),
      ],
      'legal_action_period_days': legalActionPeriodDays,
      'return_grace_hours': returnGraceHours,
    };
  }

  /// `settle_booking`: on time, or late with the late fee approved on 3 Dec 2026 (same rule as
  /// `rental_private.late_fee` and `Money.lateDays` / `Money.lateFee`).
  void settle(String bookingId) {
    final b = byId(bookingId);
    if (b.status == BookingStatus.completed) return;
    if (b.status != BookingStatus.returned) _fail('INVALID_STATE');
    if (payments[b.id]?.status != PaymentStatus.verified) {
      _fail('PAYMENT_NOT_VERIFIED');
    }
    if (pickups[b.id] == null) _fail('HANDOVER_MISSING');
    if (returns[b.id] == null) _fail('RETURN_EVIDENCE_MISSING');
    final flags = flagsOf(b);
    if (flags.contains('return_issue') ||
        flags.contains('damage_report') ||
        flags.contains('receipt_concern') ||
        (damage[b.id] ?? const []).isNotEmpty) {
      _fail('OPEN_CASE_EXISTS');
    }
    final back = returnedAt[b.id] ?? DateTime.now();
    final grace = b.returnGraceHours ?? returnGraceHours;
    final multiplier = b.lateFeeMultiplierX100 ?? 150;
    final days = Money.lateDays(b.endDate, back, grace);
    final fee = Money.lateFee(
      dailyPrice: b.dailyPrice,
      lateDays: days,
      multiplierX100: multiplier,
      deposit: b.deposit,
    );
    if (fee > 0) {
      final uncapped = Money.lateFee(
        dailyPrice: b.dailyPrice,
        lateDays: days,
        multiplierX100: multiplier,
        deposit: 1 << 30,
      );
      cases.putIfAbsent(b.id, FakeCase.new)
        ..decision = 'deduct'
        ..deduction = fee
        ..recoverable = uncapped - fee
        ..resolutionNote = 'Late return: $days day(s), late fee NPR $fee.'
        ..resolvedAt = DateTime.now();
    }
    _writeLedger(b, b.ownerEarning + fee, b.deposit - fee);
    replace(
      b.copyWith(
        status: BookingStatus.completed,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// `admin_resolve_case`.
  void resolve(
    String bookingId, {
    required String decision,
    required String note,
    int? deduction,
  }) {
    const decisions = {'open_dispute', 'no_deduction', 'deduct', 'escalate'};
    if (!decisions.contains(decision)) _fail('INVALID_VALUE');
    final text = note.trim();
    if (text.isEmpty) _fail('NOTE_REQUIRED');
    final b = byId(bookingId);
    final k = cases.putIfAbsent(b.id, FakeCase.new);
    final now = DateTime.now();
    switch (decision) {
      case 'open_dispute':
        if (b.status == BookingStatus.handedOver) {
          if (!pastGrace(b)) _fail('INVALID_STATE');
          overdue.add(b.id);
        } else if (b.status != BookingStatus.returned) {
          _fail('INVALID_STATE');
        }
        k
          ..openedAt = now
          ..openNote = text;
        replace(b.copyWith(status: BookingStatus.disputed));
        return;
      case 'escalate':
        if (b.status != BookingStatus.disputed || k.escalatedAt != null) {
          _fail('INVALID_STATE');
        }
        final legalDue = dueAt(b).add(Duration(days: legalActionPeriodDays));
        if (now.isBefore(legalDue)) _fail('INVALID_STATE');
        k
          ..escalatedAt = now
          ..escalationNote = text;
        for (final d in damage[b.id] ?? const <FakeDamage>[]) {
          if (d.status == 'open') {
            d
              ..status = 'escalated'
              ..escalatedAt = now;
          }
        }
        notify();
        return;
    }
    if (b.status != BookingStatus.returned &&
        b.status != BookingStatus.disputed) {
      _fail('INVALID_STATE');
    }
    final hasReturn = returns[b.id] != null;
    if (!hasReturn && k.escalatedAt == null) _fail('INVALID_STATE');
    late final int deduct;
    if (decision == 'no_deduction') {
      if ((deduction ?? 0) != 0) _fail('INVALID_VALUE');
      deduct = 0;
    } else {
      if (deduction == null || deduction <= 0 || deduction > b.deposit) {
        _fail('INVALID_VALUE');
      }
      deduct = deduction;
    }
    if (ledger.any((e) => e.bookingId == b.id)) _fail('LEDGER_MISMATCH');
    var recoverable = 0;
    if (deduct == b.deposit) {
      final open = (damage[b.id] ?? const <FakeDamage>[])
          .where((d) => d.status != 'resolved');
      if (open.isNotEmpty) {
        final claim = open.map((d) => d.claimedAmount).reduce(
              (a, c) => a > c ? a : c,
            );
        recoverable = claim > deduct ? claim - deduct : 0;
      } else if (!hasReturn) {
        recoverable = b.declaredValue > deduct ? b.declaredValue - deduct : 0;
      }
    }
    _writeLedger(b, b.ownerEarning + deduct, b.deposit - deduct);
    for (final d in damage[b.id] ?? const <FakeDamage>[]) {
      d.status = 'resolved';
    }
    k
      ..decision = decision
      ..deduction = deduct
      ..recoverable = recoverable
      ..resolutionNote = text
      ..resolvedAt = now;
    replace(
      b.copyWith(
        status: BookingStatus.completed,
        updatedAt: now.toUtc(),
      ),
    );
  }

  void _writeLedger(Booking b, int earning, int refund) {
    final now = DateTime.now();
    FakeLedgerRow row(String kind, String userId, int amount) => FakeLedgerRow(
          id: _id('fake-ledger'),
          bookingId: b.id,
          userId: userId,
          kind: kind,
          amount: amount,
          createdAt: now,
          status: amount == 0 ? 'paid' : 'due',
          reference: amount == 0 ? 'NOTHING_DUE' : null,
          paidAt: amount == 0 ? now : null,
        );
    ledger
      ..add(row('lender_earning', b.ownerId, earning))
      ..add(row('deposit_refund', b.renterId, refund));
  }

  /// `admin_reset_handover_code`.
  void resetCode(String bookingId, {required String reason}) {
    if (reason.trim().isEmpty) _fail('REASON_REQUIRED');
    final b = byId(bookingId);
    final state = codeState(b.id);
    if (b.status != BookingStatus.paymentVerified || state.usedAt != null) {
      _fail('INVALID_STATE');
    }
    state
      ..attempts = 0
      ..lockedAt = null
      ..resetCount += 1;
    handoverCodes[b.id] =
        (100000 + (b.id.hashCode.abs() + 7919 * state.resetCount) % 900000)
            .toString();
    notify();
  }

  /// `admin_mark_ledger_paid`.
  void markPaid(String entryId, {required String reference}) {
    final text = reference.trim();
    if (text.isEmpty) _fail('REASON_REQUIRED');
    final matches = ledger.where((e) => e.id == entryId);
    if (matches.isEmpty || matches.first.status != 'due') {
      _fail('INVALID_STATE');
    }
    matches.first
      ..status = 'paid'
      ..reference = text
      ..paidAt = DateTime.now();
    notify();
  }

  /// `get_booking_settlement` for [userId] (a party of the booking).
  Map<String, dynamic> settlementFor(String bookingId, String userId) {
    final b = byId(bookingId);
    if (b.renterId != userId && b.ownerId != userId) _fail('NOT_ALLOWED');
    final k = cases[b.id];
    return {
      'booking_id': b.id,
      'status': b.status.wire,
      'deposit_amount': b.deposit,
      'lender_earning': b.ownerEarning,
      'returned_at': returnedAt[b.id]?.toUtc().toIso8601String(),
      'is_overdue': overdue.contains(b.id),
      'decision': k?.decision,
      'deduction_amount': k?.deduction,
      'in_dispute': b.status == BookingStatus.disputed,
      'escalated': k?.escalatedAt != null,
      'entries': [
        for (final e in ledger)
          if (e.bookingId == b.id && e.userId == userId) e.toJson(),
      ],
    };
  }

  /// `list_my_earnings` for the Owner [userId].
  List<Map<String, dynamic>> earningsFor(String userId) {
    final rows = <Map<String, dynamic>>[];
    for (final e in ledger) {
      if (e.userId != userId || e.kind != 'lender_earning') continue;
      final b = byId(e.bookingId);
      rows.add({
        ..._earningBase(b),
        'ledger_id': e.id,
        'amount': e.amount,
        'status': e.status,
        'reference': e.reference,
        'paid_at': e.paidAt?.toUtc().toIso8601String(),
      });
    }
    const pending = {
      BookingStatus.paymentVerified,
      BookingStatus.handedOver,
      BookingStatus.returned,
      BookingStatus.disputed,
    };
    for (final b in bookings) {
      if (b.ownerId != userId || !pending.contains(b.status)) continue;
      rows.add({
        ..._earningBase(b),
        'ledger_id': null,
        'amount': b.ownerEarning,
        'status': 'on_hold',
        'reference': null,
        'paid_at': null,
      });
    }
    return rows;
  }

  Map<String, dynamic> _earningBase(Booking b) => {
        'booking_id': b.id,
        'item_title': itemTitle(b.itemId),
        'start_date': b.toJson()['start_date'],
        'end_date': b.toJson()['end_date'],
        'booking_status': b.status.wire,
      };

  /// `admin_list_ledger`.
  List<Map<String, dynamic>> ledgerRows({String? status}) {
    final rows = ledger
        .where((e) => status == null || e.status == status)
        .toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return [
      for (final e in rows)
        {
          ...e.toJson(),
          'item_title': itemTitle(byId(e.bookingId).itemId),
          'user_name': e.kind == 'lender_earning'
              ? _ownerName(byId(e.bookingId).itemId)
              : 'Bikash Thapa',
          'phone': '98000000${e.kind == 'lender_earning' ? '01' : '02'}',
          'payout_details':
              e.kind == 'lender_earning' ? {'esewa': '9800000001'} : null,
        },
    ];
  }

  // =======================================================================

  static Booking _demo(
    String id,
    Item item,
    BookingStatus status,
    DateTime today,
    int offsetDays,
  ) {
    final start = DateTime(today.year, today.month, today.day + offsetDays);
    final end = DateTime(start.year, start.month, start.day + 1);
    final m = Money.breakdown(
      start: start,
      end: end,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      depositRateBps: 2000,
      commissionRateBps: 1000,
    );
    final now = DateTime.utc(today.year, today.month, today.day);
    return Booking(
      id: id,
      itemId: item.id,
      ownerId: item.ownerId,
      renterId: FakeData.otherRenterId,
      startDate: start,
      endDate: end,
      status: status,
      days: m.days,
      dailyPrice: item.dailyPrice,
      declaredValue: item.declaredValue,
      rentalFee: m.rentalFee,
      deposit: m.deposit,
      commissionRateBps: 1000,
      depositRateBps: 2000,
      commissionAmount: m.commission,
      ownerEarning: m.ownerEarning,
      termsVersionIds: FakeData.termsVersionIds,
      createdAt: now,
      updatedAt: now,
    );
  }
}
