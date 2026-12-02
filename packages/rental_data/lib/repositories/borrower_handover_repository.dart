import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'ledger_kind.dart';

/// The Borrower's receipt confirmation (table `receipt_confirmations`).
class ReceiptRecord extends Equatable {
  const ReceiptRecord({
    required this.conditionOk,
    required this.confirmedAt,
    this.note,
  });

  factory ReceiptRecord.fromJson(Map<String, dynamic> json) => ReceiptRecord(
        conditionOk: (json['condition_ok'] as bool?) ?? true,
        note: json['note'] as String?,
        confirmedAt: parseTimestamp(json['confirmed_at']),
      );

  final bool conditionOk;

  /// The concern the Borrower described (only when [conditionOk] is false).
  final String? note;
  final DateTime confirmedAt;

  @override
  List<Object?> get props => [conditionOk, note, confirmedAt];
}

/// One of the caller's own ledger rows for a booking.
class SettlementLine extends Equatable {
  const SettlementLine({
    required this.id,
    required this.kind,
    required this.amount,
    required this.status,
    this.reference,
    this.paidAt,
  });

  factory SettlementLine.fromJson(Map<String, dynamic> json) => SettlementLine(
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

  /// Reference of the transfer Sapati made outside the app.
  final String? reference;
  final DateTime? paidAt;

  @override
  List<Object?> get props => [id, kind, amount, status, reference, paidAt];
}

/// What happened to the money of one booking, from the caller's side (`get_booking_settlement`).
/// Admin notes are never included.
class SettlementView extends Equatable {
  const SettlementView({
    required this.status,
    required this.deposit,
    required this.entries,
    this.decision,
    this.deductionAmount,
    this.inDispute = false,
    this.escalated = false,
    this.isOverdue = false,
    this.returnedAt,
  });

  factory SettlementView.fromJson(Map<String, dynamic> json) => SettlementView(
        status: BookingStatus.fromWire(json['status'] as String),
        deposit: nprOrNull(json['deposit_amount']) ?? 0,
        entries: [
          for (final e in (json['entries'] as List?) ?? const [])
            SettlementLine.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        decision: json['decision'] as String?,
        deductionAmount: nprOrNull(json['deduction_amount']),
        inDispute: (json['in_dispute'] as bool?) ?? false,
        escalated: (json['escalated'] as bool?) ?? false,
        isOverdue: (json['is_overdue'] as bool?) ?? false,
        returnedAt: parseTimestampOrNull(json['returned_at']),
      );

  final BookingStatus status;
  final int deposit;

  /// Only the caller's own rows: the refund for the Borrower, the earning for the Renter.
  final List<SettlementLine> entries;

  /// no_deduction or deduct once Sapati closed a case.
  final String? decision;
  final int? deductionAmount;
  final bool inDispute;
  final bool escalated;
  final bool isOverdue;
  final DateTime? returnedAt;

  /// The Borrower's refund row, once the booking is settled.
  SettlementLine? get refund {
    for (final e in entries) {
      if (e.kind == LedgerEntryType.depositRefund) return e;
    }
    return null;
  }

  @override
  List<Object?> get props => [
        status,
        deposit,
        entries,
        decision,
        deductionAmount,
        inDispute,
        escalated,
        isOverdue,
        returnedAt,
      ];
}

/// Borrower calls of Phase 3. Each method maps to one RPC or read of docs/api-contract.md;
/// failures throw AppException with the contract code. Owner: Smaran (interface drafted with the
/// Phase 3 data seam in Mohan's Build 0.6 zip).
abstract class BorrowerHandoverRepository {
  /// Null until the Borrower confirmed.
  Future<ReceiptRecord?> receipt(String bookingId);

  /// `confirm_receipt`: only in handed_over, once. A concern ([ok] false) needs a [note]
  /// (NOTE_REQUIRED). The status stays handed_over; a concern goes to the admins.
  Future<void> confirmReceipt({
    required String bookingId,
    required bool ok,
    String? note,
  });

  /// `get_booking_settlement`.
  Future<SettlementView> settlement(String bookingId);
}
