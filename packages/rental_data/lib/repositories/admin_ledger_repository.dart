import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'image_upload.dart';
import 'ledger_kind.dart';

/// One payout (Owner earning) or refund (Renter deposit) for the admin ledger screen.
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

/// The sums of the ledger rows with one status (`admin_ledger_totals`).
class LedgerTotals extends Equatable {
  const LedgerTotals({
    required this.rows,
    required this.earnings,
    required this.refunds,
  });

  factory LedgerTotals.fromJson(Map<String, dynamic> json) => LedgerTotals(
        rows: nprOrNull(json['rows']) ?? 0,
        earnings: nprOrNull(json['earnings']) ?? 0,
        refunds: nprOrNull(json['refunds']) ?? 0,
      );

  final int rows;

  /// Owner earnings and deposit refunds in whole NPR.
  final int earnings;
  final int refunds;

  @override
  List<Object?> get props => [rows, earnings, refunds];
}

/// Settlement ledger (RPCs `admin_list_ledger`, `admin_mark_ledger_paid`). The app moves no money:
/// the admin pays outside the app and records the reference here.
abstract class AdminLedgerRepository {
  /// Oldest first, or the last payment first with [newestFirst]. Null [status] means every row.
  Future<ListPage<AdminLedgerRow>> listLedger({
    LedgerStatus? status,
    bool newestFirst = false,
    String? after,
    int limit = ListPage.size,
  });

  /// The sums over every row with [status], not only the pages read so far.
  Future<LedgerTotals> totals(LedgerStatus status);

  /// Records a payout or refund made outside the app. REASON_REQUIRED without a [reference],
  /// INVALID_STATE when the row is not due (already paid, or nothing to pay). [proof] is an
  /// optional screenshot of the transfer, stored privately under `payment-proof/<admin>/payouts/`.
  Future<void> markPaid({
    required String entryId,
    required String reference,
    ImageUpload? proof,
  });
}
