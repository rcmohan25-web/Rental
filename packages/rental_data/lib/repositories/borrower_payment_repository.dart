import 'package:equatable/equatable.dart';
import 'package:rental_core/rental_core.dart' show PaymentChannel;

import '../models/json_helpers.dart';
import '../models/models.dart';
import 'image_upload.dart';

/// The Borrower's latest payment of a booking (table `booking_payments`).
class PaymentRecord extends Equatable {
  const PaymentRecord({
    required this.status,
    required this.reference,
    required this.submittedAt,
    this.channel,
    this.reason,
    this.amountReceived,
  });

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    final wire = json['channel'] as String?;
    PaymentChannel? channel;
    for (final c in PaymentChannel.values) {
      if (c.name == wire) channel = c;
    }
    return PaymentRecord(
      status: PaymentStatus.fromWire(json['status'] as String),
      channel: channel,
      reference: json['reference'] as String,
      reason: json['reason'] as String?,
      amountReceived: json['amount_received'] == null
          ? null
          : wholeNpr(json['amount_received']),
      submittedAt: parseTimestamp(json['submitted_at']),
    );
  }

  final PaymentStatus status;
  final PaymentChannel? channel;
  final String reference;

  /// Why an admin rejected the payment (only when rejected).
  final String? reason;
  final int? amountReceived;
  final DateTime submittedAt;

  @override
  List<Object?> get props =>
      [status, channel, reference, reason, amountReceived, submittedAt];
}

/// What one party may know about the other (RPC `get_booking_contact`).
/// First name and area are always there. Phone, address and (Build 1.5) the verified legal name are null
/// until the server has verified the payment. Build 1.4: for the Renter, [exactAddress] is the Borrower's
/// delivery address with its map pin ([latitude], [longitude]) and [deliveryNote].
class BookingContact extends Equatable {
  const BookingContact({
    required this.firstName,
    required this.area,
    required this.unlocked,
    this.phone,
    this.exactAddress,
    this.latitude,
    this.longitude,
    this.deliveryNote,
    this.legalName,
  });

  factory BookingContact.fromJson(Map<String, dynamic> json) => BookingContact(
        firstName: (json['first_name'] as String?) ?? '',
        area: (json['area'] as String?) ?? '',
        unlocked: (json['unlocked'] as bool?) ?? false,
        phone: json['phone'] as String?,
        exactAddress: json['exact_address'] as String?,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        deliveryNote: json['delivery_note'] as String?,
        legalName: json['legal_name'] as String?,
      );

  final String firstName;
  final String area;
  final bool unlocked;
  final String? phone;
  final String? exactAddress;
  final double? latitude;
  final double? longitude;
  final String? deliveryNote;

  /// The name on the other party's checked ID (Build 1.5), from payment_verified.
  final String? legalName;

  bool get hasPin => latitude != null && longitude != null;

  @override
  List<Object?> get props => [
        firstName,
        area,
        unlocked,
        phone,
        exactAddress,
        latitude,
        longitude,
        deliveryNote,
        legalName,
      ];
}

/// Borrower-side payment calls. Each method maps to one RPC or read of docs/api-contract.md.
/// Failures throw AppException whose `code` is a contract error code.
abstract class BorrowerPaymentRepository {
  /// The terms version snapshotted on the booking for [audience] (tables `booking_terms`
  /// and `terms_documents`). The Borrower sends its id back with the tick.
  Future<TermsDocument> bookingTerms(String bookingId, TermsAudience audience);

  /// Null when nothing was submitted yet.
  Future<PaymentRecord?> latestPayment(String bookingId);

  /// Uploads [proof] to the private payment-proof bucket, then calls `submit_payment_proof`.
  /// TERMS_NOT_ACCEPTED when [termsAccepted] is false. Repeating the call with
  /// the same [idempotencyKey] (a double tap or a lost response) returns the
  /// first result instead of INVALID_STATE (Build 1.1).
  Future<void> submitPaymentProof({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required PaymentChannel channel,
    required String reference,
    required ImageUpload proof,
    required String appVersion,
    String? idempotencyKey,
  });

  /// `get_handover_code`: only in payment_verified, only for the Borrower.
  Future<String> handoverCode(String bookingId);

  /// `get_booking_contact`.
  Future<BookingContact> contact(String bookingId);
}
