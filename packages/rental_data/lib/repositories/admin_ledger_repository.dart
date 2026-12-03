import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'image_upload.dart';
import 'ledger_kind.dart';

/// One payout (Renter earning) or refund (Borrower deposit) for the admin ledger screen.
/// [payoutDetails] and [phone] tell the admin where to send the money outside the app.
class AdminLedgerRow extends Equatable {
  const AdminLedgerRow({
    required this.id,
    required this.bookingId,
    required this.itemTitle,
    required this.userId,
    required this.userName,
    required this.kind,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.phone,
    this.payoutDetails,
    this.reference,
    this.paidAt,
  });

  /// Reads one element of `admin_list_ledger`.
  factory AdminLedgerRow.fromJson(Map<String, dynamic> json) => AdminLedgerRow(
        id: json['id'] as String,
        bookingId: json['booking_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        userId: json['user_id'] as String,
        userName: (json['user_name'] as String?) ?? 'Unnamed user',
        phone: json['phone'] as String?,
        payoutDetails: json['payout_details'] is Map
            ? Map<String, dynamic>.from(json['payout_details'] as Map)
            : null,
        kind: ledgerTypeFromDb(json['kind'] as String),
        amount: nprOrNull(json['amount']) ?? 0,
        status: LedgerStatus.fromWire(json['status'] as String),
        reference: json['reference'] as String?,
        paidAt: parseTimestampOrNull(json['paid_at']),
        createdAt: parseTimestamp(json['created_at']),
      );

  final String id;
  final String bookingId;
  final String itemTitle;

  /// Who gets the money.
  final String userId;
  final String userName;
  final String? phone;
  final Map<String, dynamic>? payoutDetails;
  final LedgerEntryType kind;
  final int amount;
  final LedgerStatus status;

  /// The eSewa, Khalti or bank reference of the payout made outside the app.
  final String? reference;
  final DateTime? paidAt;
  final DateTime createdAt;

  /// Payout details as one readable line ("esewa: 98..."), or a hint when none are saved.
  String get payoutText {
    final details = payoutDetails;
    if (details == null || details.isEmpty) {
      return phone == null
          ? 'No payout details saved'
          : 'No payout details saved, phone $phone';
    }
    return details.entries.map((e) => '${e.key}: ${e.value}').join(', ');
  }

  @override
  List<Object?> get props => [
        id,
        bookingId,
        itemTitle,
        userId,
        userName,
        phone,
        payoutDetails,
        kind,
        amount,
        status,
        reference,
        paidAt,
        createdAt,
      ];
}

/// Settlement ledger (RPCs `admin_list_ledger`, `admin_mark_ledger_paid`). The app moves no money:
/// the admin pays outside the app and records the reference here. Owner: Mohan.
abstract class AdminLedgerRepository {
  /// Oldest first. Null [status] means every row.
  Future<List<AdminLedgerRow>> listLedger({LedgerStatus? status});

  /// Records a payout or refund made outside the app. REASON_REQUIRED without a [reference],
  /// INVALID_STATE when the row is not due (already paid, or nothing to pay). [proof] (Build 0.7) is an
  /// optional screenshot of the transfer, stored privately under `payment-proof/<admin>/payouts/`.
  Future<void> markPaid({
    required String entryId,
    required String reference,
    ImageUpload? proof,
  });
}
