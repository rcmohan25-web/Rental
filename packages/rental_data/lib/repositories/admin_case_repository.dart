import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'admin_order_repository.dart';
import 'ledger_kind.dart';

/// Why a booking needs an admin. Wire values come from `admin_list_cases`.
enum CaseFlag {
  receiptConcern('receipt_concern', 'Renter flagged a concern at pickup'),
  returnIssue('return_issue', 'Owner reported an issue at return'),
  damageReport('damage_report', 'Damage report open'),
  lateReturn('late_return', 'Returned late'),
  overdue('overdue', 'Not returned in time'),
  escalated('escalated', 'Escalated to the legal process'),
  codeLocked('code_locked', 'Handover code locked');

  const CaseFlag(this.wire, this.label);
  final String wire;
  final String label;

  /// Null for a flag this app version does not know (it is ignored, never fatal).
  static CaseFlag? fromWire(String value) {
    for (final flag in values) {
      if (flag.wire == value) return flag;
    }
    return null;
  }
}

/// The four admin case queues (`admin_list_cases(p_queue)`).
enum CaseQueue {
  /// Payment verified or handed over: watch the handover code and the return date.
  handover('handover'),

  /// Returned on time with no issue: ready for `settle_booking`.
  settle('settle'),

  /// Anything with a flag, or in dispute.
  disputes('disputes'),

  /// Completed bookings, newest first.
  closed('closed');

  const CaseQueue(this.wire);
  final String wire;
}

/// The admin's decision on a case (`admin_resolve_case`).
enum CaseDecision {
  /// returned (or handed over and past grace) to disputed.
  openDispute('open_dispute'),

  /// Close the case: full refund, normal earning.
  noDeduction('no_deduction'),

  /// Close the case: part or all of the deposit goes to the Owner.
  deduct('deduct'),

  /// Mark the case for the offline legal process (after the legal action period).
  escalate('escalate');

  const CaseDecision(this.wire);
  final String wire;
}

/// One row of a case queue: the order plus the flags that need a decision.
class AdminCase extends Equatable {
  const AdminCase({
    required this.order,
    required this.flags,
    required this.lateDays,
    this.decision,
    this.deductionAmount,
    this.recoverableAmount,
  });

  /// Reads one element of `admin_list_cases` (the same keys as `admin_list_bookings`, plus flags).
  factory AdminCase.fromJson(Map<String, dynamic> json) => AdminCase(
        order: AdminOrder.fromJson(json),
        flags: [
          for (final raw in ((json['flags'] as List?) ?? const []))
            if (CaseFlag.fromWire('$raw') case final flag?) flag,
        ],
        lateDays: nprOrNull(json['late_days']) ?? 0,
        decision: json['decision'] as String?,
        deductionAmount: nprOrNull(json['deduction_amount']),
        recoverableAmount: nprOrNull(json['recoverable_amount']),
      );

  final AdminOrder order;
  final List<CaseFlag> flags;

  /// Days after the end date (Kathmandu calendar): until the return, or until today.
  final int lateDays;

  /// no_deduction or deduct once the case is closed.
  final String? decision;
  final int? deductionAmount;

  /// What is left to recover offline after the whole deposit was used.
  final int? recoverableAmount;

  Booking get booking => order.booking;

  @override
  List<Object?> get props => [
        order,
        flags,
        lateDays,
        decision,
        deductionAmount,
        recoverableAmount,
      ];
}

/// Pickup or return evidence. URLs are short-lived signed URLs (the bucket is admin-only).
class EvidenceRecord extends Equatable {
  const EvidenceRecord({
    required this.recordedAt,
    required this.itemPhotoUrls,
    this.checklist = const {},
    this.renterFaceUrl,
    this.renterIdPhotoUrl,
    this.noIssues,
    this.note,
  });

  factory EvidenceRecord.fromJson(
    Map<String, dynamic> json,
    String Function(String path) urlFor,
  ) {
    final checklist = <String, bool>{};
    final raw = json['checklist'];
    if (raw is Map) {
      raw.forEach((key, value) => checklist['$key'] = value == true);
    }
    final face = json['borrower_face_path'] as String?;
    final id = json['borrower_id_photo_path'] as String?;
    return EvidenceRecord(
      recordedAt: parseTimestamp(json['recorded_at']),
      itemPhotoUrls: [
        for (final p in (json['item_photo_paths'] as List?) ?? const [])
          urlFor(p as String),
      ],
      checklist: checklist,
      renterFaceUrl: face == null ? null : urlFor(face),
      renterIdPhotoUrl: id == null ? null : urlFor(id),
      noIssues: json['no_issues'] as bool?,
      note: json['note'] as String?,
    );
  }

  final DateTime recordedAt;
  final List<String> itemPhotoUrls;
  final Map<String, bool> checklist;

  /// Pickup only: the Renter's face and original ID, photographed by the Owner.
  final String? renterFaceUrl;
  final String? renterIdPhotoUrl;

  /// Return only.
  final bool? noIssues;
  final String? note;

  /// Every storage path a case JSON object may hold, so they can be signed in one call.
  static List<String> pathsIn(Map<String, dynamic>? json) => json == null
      ? const []
      : [
          for (final p in (json['item_photo_paths'] as List?) ?? const [])
            p as String,
          if (json['borrower_face_path'] != null)
            json['borrower_face_path'] as String,
          if (json['borrower_id_photo_path'] != null)
            json['borrower_id_photo_path'] as String,
        ];

  @override
  List<Object?> get props => [
        recordedAt,
        itemPhotoUrls,
        checklist,
        renterFaceUrl,
        renterIdPhotoUrl,
        noIssues,
        note,
      ];
}

/// An Owner's damage claim.
class DamageClaim extends Equatable {
  const DamageClaim({
    required this.id,
    required this.description,
    required this.claimedAmount,
    required this.photoUrls,
    required this.status,
    required this.createdAt,
    this.escalatedAt,
  });

  factory DamageClaim.fromJson(
    Map<String, dynamic> json,
    String Function(String path) urlFor,
  ) =>
      DamageClaim(
        id: json['id'] as String,
        description: (json['description'] as String?) ?? '',
        claimedAmount: nprOrNull(json['claimed_amount']) ?? 0,
        photoUrls: [
          for (final p in (json['photo_paths'] as List?) ?? const [])
            urlFor(p as String),
        ],
        status: (json['status'] as String?) ?? 'open',
        createdAt: parseTimestamp(json['created_at']),
        escalatedAt: parseTimestampOrNull(json['escalated_at']),
      );

  final String id;
  final String description;
  final int claimedAmount;
  final List<String> photoUrls;

  /// open, resolved or escalated.
  final String status;
  final DateTime createdAt;
  final DateTime? escalatedAt;

  @override
  List<Object?> get props => [
        id,
        description,
        claimedAmount,
        photoUrls,
        status,
        createdAt,
        escalatedAt,
      ];
}

/// The Renter's receipt confirmation (OK, or a concern with a note).
class ReceiptNote extends Equatable {
  const ReceiptNote({
    required this.conditionOk,
    required this.confirmedAt,
    this.note,
  });

  factory ReceiptNote.fromJson(Map<String, dynamic> json) => ReceiptNote(
        conditionOk: (json['condition_ok'] as bool?) ?? true,
        note: json['note'] as String?,
        confirmedAt: parseTimestamp(json['confirmed_at']),
      );

  final bool conditionOk;
  final String? note;
  final DateTime confirmedAt;

  @override
  List<Object?> get props => [conditionOk, note, confirmedAt];
}

/// The admin record of one case (`booking_cases`). Admin-only notes.
class CaseRecord extends Equatable {
  const CaseRecord({
    this.openedAt,
    this.openNote,
    this.escalatedAt,
    this.escalationNote,
    this.decision,
    this.deductionAmount,
    this.recoverableAmount,
    this.resolutionNote,
    this.resolvedAt,
  });

  factory CaseRecord.fromJson(Map<String, dynamic> json) => CaseRecord(
        openedAt: parseTimestampOrNull(json['opened_at']),
        openNote: json['open_note'] as String?,
        escalatedAt: parseTimestampOrNull(json['escalated_at']),
        escalationNote: json['escalation_note'] as String?,
        decision: json['decision'] as String?,
        deductionAmount: nprOrNull(json['deduction_amount']),
        recoverableAmount: nprOrNull(json['recoverable_amount']),
        resolutionNote: json['resolution_note'] as String?,
        resolvedAt: parseTimestampOrNull(json['resolved_at']),
      );

  final DateTime? openedAt;
  final String? openNote;
  final DateTime? escalatedAt;
  final String? escalationNote;
  final String? decision;
  final int? deductionAmount;
  final int? recoverableAmount;
  final String? resolutionNote;
  final DateTime? resolvedAt;

  @override
  List<Object?> get props => [
        openedAt,
        openNote,
        escalatedAt,
        escalationNote,
        decision,
        deductionAmount,
        recoverableAmount,
        resolutionNote,
        resolvedAt,
      ];
}

/// State of the handover code. Never the code itself.
class CodeState extends Equatable {
  const CodeState({
    required this.attempts,
    required this.locked,
    required this.used,
    required this.resetCount,
  });

  factory CodeState.fromJson(Map<String, dynamic> json) => CodeState(
        attempts: nprOrNull(json['attempts']) ?? 0,
        locked: (json['locked'] as bool?) ?? false,
        used: (json['used'] as bool?) ?? false,
        resetCount: nprOrNull(json['reset_count']) ?? 0,
      );

  final int attempts;
  final bool locked;
  final bool used;
  final int resetCount;

  @override
  List<Object?> get props => [attempts, locked, used, resetCount];
}

/// One ledger row of a booking, as the admin sees it in the case.
class CaseLedgerRow extends Equatable {
  const CaseLedgerRow({
    required this.id,
    required this.kind,
    required this.amount,
    required this.status,
    this.reference,
    this.paidAt,
  });

  factory CaseLedgerRow.fromJson(Map<String, dynamic> json) => CaseLedgerRow(
        id: json['id'] as String,
        kind: ledgerTypeFromDb(json['kind'] as String),
        amount: nprOrNull(json['amount']) ?? 0,
        status: LedgerStatus.fromWire(json['status'] as String),
        reference: json['reference'] as String?,
        paidAt: parseTimestampOrNull(json['paid_at']),
      );

  final String id;
  final LedgerEntryType kind;
  final int amount;
  final LedgerStatus status;
  final String? reference;
  final DateTime? paidAt;

  @override
  List<Object?> get props => [id, kind, amount, status, reference, paidAt];
}

/// Everything an admin needs to decide one case (`admin_get_case`).
class AdminCaseDetail extends Equatable {
  const AdminCaseDetail({
    required this.summary,
    required this.damage,
    required this.ledger,
    this.pickup,
    this.returned,
    this.receipt,
    this.record,
    this.code,
    this.legalActionPeriodDays,
    this.returnGraceHours,
  });

  /// [urlFor] turns a private storage path into a URL the admin browser can open.
  factory AdminCaseDetail.fromJson(
    Map<String, dynamic> json,
    String Function(String path) urlFor,
  ) {
    Map<String, dynamic>? obj(String key) =>
        json[key] == null ? null : Map<String, dynamic>.from(json[key] as Map);
    final pickup = obj('pickup');
    final returned = obj('return');
    final receipt = obj('receipt');
    final record = obj('case');
    final code = obj('code');
    return AdminCaseDetail(
      summary: AdminCase.fromJson(json),
      pickup: pickup == null ? null : EvidenceRecord.fromJson(pickup, urlFor),
      returned:
          returned == null ? null : EvidenceRecord.fromJson(returned, urlFor),
      receipt: receipt == null ? null : ReceiptNote.fromJson(receipt),
      damage: [
        for (final d in (json['damage'] as List?) ?? const [])
          DamageClaim.fromJson(Map<String, dynamic>.from(d as Map), urlFor),
      ],
      record: record == null ? null : CaseRecord.fromJson(record),
      code: code == null ? null : CodeState.fromJson(code),
      ledger: [
        for (final e in (json['ledger'] as List?) ?? const [])
          CaseLedgerRow.fromJson(Map<String, dynamic>.from(e as Map)),
      ],
      legalActionPeriodDays: nprOrNull(json['legal_action_period_days']),
      returnGraceHours: nprOrNull(json['return_grace_hours']),
    );
  }

  /// Every private storage path in an `admin_get_case` result.
  static List<String> storagePaths(Map<String, dynamic> json) {
    Map<String, dynamic>? obj(String key) =>
        json[key] == null ? null : Map<String, dynamic>.from(json[key] as Map);
    return [
      ...EvidenceRecord.pathsIn(obj('pickup')),
      ...EvidenceRecord.pathsIn(obj('return')),
      for (final d in (json['damage'] as List?) ?? const [])
        for (final p in ((d as Map)['photo_paths'] as List?) ?? const [])
          p as String,
    ];
  }

  final AdminCase summary;
  final EvidenceRecord? pickup;
  final EvidenceRecord? returned;
  final ReceiptNote? receipt;
  final List<DamageClaim> damage;
  final CaseRecord? record;
  final CodeState? code;
  final List<CaseLedgerRow> ledger;

  /// Current settings, shown next to the decision buttons (the server checks them again).
  final int? legalActionPeriodDays;
  final int? returnGraceHours;

  Booking get booking => summary.booking;

  /// The open (or escalated) damage claim, if any.
  DamageClaim? get openClaim {
    for (final d in damage) {
      if (d.status != 'resolved') return d;
    }
    return null;
  }

  @override
  List<Object?> get props => [
        summary,
        pickup,
        returned,
        receipt,
        damage,
        record,
        code,
        ledger,
        legalActionPeriodDays,
        returnGraceHours,
      ];
}

/// Admin case work. Each method maps to one RPC of docs/api-contract.md; failures
/// throw AppException with the contract code.
abstract class AdminCaseRepository {
  /// One queue, oldest due date first (closed: newest first).
  Future<ListPage<AdminCase>> listCases(
    CaseQueue queue, {
    String? after,
    int limit = ListPage.size,
  });

  /// `admin_get_case` with signed evidence URLs.
  Future<AdminCaseDetail> getCase(String bookingId);

  /// `settle_booking`: on-time and late returns without other issues. A late return gets the late
  /// fee approved on 3 Dec 2026 (taken from the deposit, capped, paid to the Owner). OPEN_CASE_EXISTS
  /// when there is another flag; SETTING_UNAVAILABLE when a late return lacks the late-rule settings.
  Future<void> settle(String bookingId);

  /// `admin_resolve_case`. A [note] is always required. [deductionAmount] only with
  /// [CaseDecision.deduct] (1 to the deposit).
  Future<void> resolve({
    required String bookingId,
    required CaseDecision decision,
    required String note,
    int? deductionAmount,
  });

  /// `admin_reset_handover_code`: a new code, attempts back to five.
  Future<void> resetHandoverCode(String bookingId, {required String reason});
}
