import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import '../models/models.dart';

/// The latest payment record of an order, as the admin sees it.
class AdminPaymentInfo extends Equatable {
  const AdminPaymentInfo({
    required this.status,
    required this.reference,
    required this.submittedAt,
    this.channel,
    this.proofPath,
    this.amountReceived,
    this.reason,
  });

  /// Reads one `booking_payments` row (JSON from `admin_list_bookings`).
  factory AdminPaymentInfo.fromJson(Map<String, dynamic> json) =>
      AdminPaymentInfo(
        status: PaymentStatus.fromWire(json['status'] as String),
        channel: json['channel'] as String?,
        reference: json['reference'] as String,
        proofPath: json['proof_path'] as String?,
        amountReceived: json['amount_received'] == null
            ? null
            : wholeNpr(json['amount_received']),
        reason: json['reason'] as String?,
        submittedAt: parseTimestamp(json['submitted_at']),
      );

  final PaymentStatus status;

  /// esewa, khalti or bank (null for payments from before the channel existed).
  final String? channel;
  final String reference;
  final String? proofPath;
  final int? amountReceived;
  final String? reason;
  final DateTime submittedAt;

  @override
  List<Object?> get props => [
        status,
        channel,
        reference,
        proofPath,
        amountReceived,
        reason,
        submittedAt,
      ];
}

/// One order for the admin queues: the booking plus names, ID status and payment.
class AdminOrder extends Equatable {
  const AdminOrder({
    required this.booking,
    required this.itemTitle,
    required this.ownerName,
    required this.renterName,
    required this.ownerKyc,
    required this.renterKyc,
    this.payment,
  });

  /// Reads one element of the `admin_list_bookings` result.
  factory AdminOrder.fromJson(Map<String, dynamic> json) => AdminOrder(
        booking: Booking.fromJson(
          Map<String, dynamic>.from(json['booking'] as Map),
        ),
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        ownerName: (json['lender_name'] as String?) ?? 'Unnamed Owner',
        renterName: (json['borrower_name'] as String?) ?? 'Unnamed Renter',
        ownerKyc: KycStatus.fromWire(json['lender_kyc'] as String),
        renterKyc: KycStatus.fromWire(json['borrower_kyc'] as String),
        payment: json['payment'] == null
            ? null
            : AdminPaymentInfo.fromJson(
                Map<String, dynamic>.from(json['payment'] as Map),
              ),
      );

  final Booking booking;
  final String itemTitle;
  final String ownerName;
  final String renterName;
  final KycStatus ownerKyc;
  final KycStatus renterKyc;
  final AdminPaymentInfo? payment;

  /// Approval and payment need both IDs checked by an admin.
  bool get bothVerified =>
      ownerKyc == KycStatus.verified && renterKyc == KycStatus.verified;

  @override
  List<Object?> get props => [
        booking,
        itemTitle,
        ownerName,
        renterName,
        ownerKyc,
        renterKyc,
        payment,
      ];
}

/// Admin order queue (RPCs `admin_list_bookings` and `admin_approve_order`).
abstract class AdminOrderRepository {
  /// What waits longest first, or [newestFirst]. Null [statuses] means every status.
  Future<ListPage<AdminOrder>> listOrders({
    List<BookingStatus>? statuses,
    bool newestFirst = false,
    String? after,
    int limit = ListPage.size,
  });

  /// Moves renter_accepted to awaiting_payment. KYC_NOT_VERIFIED when an ID is not checked.
  Future<void> approve(String bookingId);

  /// Cancels a waiting order. A [reason] is required (REASON_REQUIRED).
  Future<void> decline(String bookingId, {required String reason});
}
