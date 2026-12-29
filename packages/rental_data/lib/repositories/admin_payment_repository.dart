import 'package:equatable/equatable.dart';

/// A payment waiting for an admin. [proofUrl] is a short-lived signed URL.
class PendingPayment extends Equatable {
  const PendingPayment({
    required this.bookingId,
    required this.itemTitle,
    required this.renterName,
    required this.reference,
    required this.proofUrl,
    required this.expectedAmount,
    required this.submittedAt,
    this.channel,
  });

  final String bookingId;
  final String itemTitle;
  final String renterName;

  /// esewa, khalti or bank.
  final String? channel;
  final String reference;
  final String proofUrl;

  /// Rental fee plus deposit, from the booking snapshot.
  final int expectedAmount;
  final DateTime submittedAt;

  @override
  List<Object?> get props => [
        bookingId,
        itemTitle,
        renterName,
        channel,
        reference,
        proofUrl,
        expectedAmount,
        submittedAt,
      ];
}

/// Manual payment check (RPC `admin_verify_payment`). The app moves no money.
abstract class AdminPaymentRepository {
  /// Oldest first.
  Future<List<PendingPayment>> listPending();

  /// AMOUNT_MISMATCH when [amountReceived] differs from the expected amount.
  Future<void> verify({required String bookingId, required int amountReceived});

  /// The Renter may submit again. [reason] is required.
  Future<void> reject({required String bookingId, required String reason});
}
