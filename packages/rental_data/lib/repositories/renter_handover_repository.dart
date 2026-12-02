import 'package:equatable/equatable.dart';
import 'package:rental_core/rental_core.dart' show AppException;

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'image_upload.dart';
import 'ledger_kind.dart';

/// The handover checklist. Keys go to the server with the handover (`p_checklist`); the Renter
/// must tick every line before the handover can be recorded.
abstract final class HandoverChecklist {
  static const Map<String, String> items = {
    'item_matches_listing': 'The item matches the listing and its photos',
    'accessories_complete': 'All parts and accessories are included',
    'condition_photographed': 'I photographed the item as it is now',
    'id_matches_verified_name':
        'The original ID shows the verified name on this screen',
    'face_matches_id': 'The person in front of me matches the ID photo',
  };
}

/// What the Renter needs on the handover screen (`get_handover_check`). Never the code.
class HandoverCheck extends Equatable {
  const HandoverCheck({
    required this.bookingId,
    required this.itemTitle,
    required this.borrowerName,
    required this.borrowerVerified,
    required this.attemptsLeft,
    required this.locked,
    required this.used,
  });

  factory HandoverCheck.fromJson(Map<String, dynamic> json) => HandoverCheck(
        bookingId: json['booking_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        borrowerName: (json['borrower_name'] as String?) ?? '',
        borrowerVerified: (json['borrower_verified'] as bool?) ?? false,
        attemptsLeft: nprOrNull(json['attempts_left']) ?? 0,
        locked: (json['locked'] as bool?) ?? false,
        used: (json['used'] as bool?) ?? false,
      );

  final String bookingId;
  final String itemTitle;

  /// The Borrower's full verified name, to compare with the original ID.
  final String borrowerName;
  final bool borrowerVerified;
  final int attemptsLeft;

  /// Five wrong codes: only an admin can reset it.
  final bool locked;

  /// The handover is already recorded.
  final bool used;

  @override
  List<Object?> get props => [
        bookingId,
        itemTitle,
        borrowerName,
        borrowerVerified,
        attemptsLeft,
        locked,
        used,
      ];
}

/// A wrong handover code. The server counts it (it is returned, not raised, so the counter
/// survives), and the repository throws this so screens can show [attemptsLeft].
class HandoverCodeRejected extends AppException {
  const HandoverCodeRejected({required this.attemptsLeft, required this.locked})
      : super(
          locked ? 'The handover code is locked.' : 'Wrong handover code.',
          code: locked ? 'CODE_LOCKED' : 'CODE_INVALID',
        );

  final int attemptsLeft;
  final bool locked;
}

/// What a photo is for. The value is the start of the file name in the private bucket.
enum EvidenceKind {
  item('item'),
  face('face'),
  idPhoto('id'),
  returned('return'),
  damage('damage');

  const EvidenceKind(this.prefix);
  final String prefix;
}

/// One line of the Renter's earnings (`list_my_earnings`).
class EarningLine extends Equatable {
  const EarningLine({
    required this.bookingId,
    required this.itemTitle,
    required this.startDate,
    required this.endDate,
    required this.bookingStatus,
    required this.amount,
    required this.status,
    this.ledgerId,
    this.reference,
    this.paidAt,
  });

  factory EarningLine.fromJson(Map<String, dynamic> json) => EarningLine(
        bookingId: json['booking_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        startDate: parseDate(json['start_date']),
        endDate: parseDate(json['end_date']),
        bookingStatus: BookingStatus.fromWire(json['booking_status'] as String),
        ledgerId: json['ledger_id'] as String?,
        amount: nprOrNull(json['amount']) ?? 0,
        status: LedgerStatus.fromWire(json['status'] as String),
        reference: json['reference'] as String?,
        paidAt: parseTimestampOrNull(json['paid_at']),
      );

  final String bookingId;
  final String itemTitle;
  final DateTime startDate;
  final DateTime endDate;
  final BookingStatus bookingStatus;

  /// Null while the earning is on hold (the booking is not settled yet).
  final String? ledgerId;
  final int amount;
  final LedgerStatus status;
  final String? reference;
  final DateTime? paidAt;

  @override
  List<Object?> get props => [
        bookingId,
        itemTitle,
        startDate,
        endDate,
        bookingStatus,
        ledgerId,
        amount,
        status,
        reference,
        paidAt,
      ];
}

/// Totals for the earnings screen.
class EarningTotals {
  const EarningTotals({
    required this.onHold,
    required this.due,
    required this.paid,
  });

  factory EarningTotals.of(List<EarningLine> lines) {
    var onHold = 0;
    var due = 0;
    var paid = 0;
    for (final l in lines) {
      switch (l.status) {
        case LedgerStatus.onHold:
          onHold += l.amount;
        case LedgerStatus.due:
          due += l.amount;
        case LedgerStatus.paid:
          paid += l.amount;
        case LedgerStatus.cancelled:
          break;
      }
    }
    return EarningTotals(onHold: onHold, due: due, paid: paid);
  }

  final int onHold;
  final int due;
  final int paid;
}

/// Renter calls of Phase 3. Each method maps to one RPC of docs/api-contract.md; failures throw
/// AppException with the contract code. Owner: Srijan (interface drafted with the Phase 3 data
/// seam in Mohan's Build 0.6 zip).
abstract class RenterHandoverRepository {
  /// `get_handover_check`: only for the Renter, in payment_verified or handed_over.
  Future<HandoverCheck> handoverCheck(String bookingId);

  /// Uploads one evidence photo to the private `handover` bucket
  /// (`<renter id>/<booking id>/<kind>-<random>.jpg`) and returns its path. Upload each photo
  /// once and keep the path: a wrong code does not need new uploads.
  Future<String> uploadEvidence(
    String bookingId,
    ImageUpload photo,
    EvidenceKind kind,
  );

  /// `record_handover`. Throws [HandoverCodeRejected] for a wrong code (CODE_INVALID, or
  /// CODE_LOCKED on the fifth), EVIDENCE_MISSING for missing photos or checklist.
  Future<void> recordHandover({
    required String bookingId,
    required String code,
    required List<String> itemPhotoPaths,
    required Map<String, bool> checklist,
    required String borrowerFacePath,
    required String borrowerIdPhotoPath,
  });

  /// `record_return`. An issue ([noIssues] false) needs a [note] (NOTE_REQUIRED).
  Future<void> recordReturn({
    required String bookingId,
    required List<String> photoPaths,
    required bool noIssues,
    String? note,
  });

  /// `report_damage` after the return. [claimedAmount] in whole NPR.
  Future<void> reportDamage({
    required String bookingId,
    required String description,
    required List<String> photoPaths,
    required int claimedAmount,
  });

  /// `list_my_earnings`: settled rows plus earnings still on hold, newest first.
  Future<List<EarningLine>> earnings();
}
