import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// What the payment screens need from the platform settings (Build 1.3 and 1.4), read from
/// `get_public_settings`. Kept outside the frozen AppSettings model.
class PaymentOptions extends Equatable {
  const PaymentOptions({
    required this.gatewayOn,
    this.holdMinutes,
    this.deliveryAddressRequired = false,
  });

  factory PaymentOptions.fromJson(Map<String, dynamic> json) => PaymentOptions(
        gatewayOn: json['gateway_payments'] == true,
        holdMinutes: (json['payment_hold_minutes'] as num?)?.toInt(),
        deliveryAddressRequired: json['delivery_address_required'] == true,
      );

  /// eSewa (test mode) is offered.
  final bool gatewayOn;

  /// Minutes an instant booking waits for its online payment.
  final int? holdMinutes;
  final bool deliveryAddressRequired;

  @override
  List<Object?> get props => [gatewayOn, holdMinutes, deliveryAddressRequired];
}

/// Everything the app needs to open the eSewa page for one attempt (Edge Function `esewa`, action start).
class GatewayCheckout extends Equatable {
  const GatewayCheckout({
    required this.intentId,
    required this.bookingId,
    required this.amount,
    required this.transactionUuid,
    required this.formUrl,
    required this.fields,
    required this.successUrl,
    required this.failureUrl,
    required this.testMode,
    this.expiresAt,
  });

  factory GatewayCheckout.fromJson(Map<String, dynamic> json) =>
      GatewayCheckout(
        intentId: json['intent_id'] as String,
        bookingId: json['booking_id'] as String,
        amount: wholeNpr(json['amount']),
        transactionUuid: json['transaction_uuid'] as String,
        formUrl: (json['form_url'] as String?) ?? '',
        fields: {
          for (final e in ((json['fields'] as Map?) ?? const {}).entries)
            '${e.key}': '${e.value}',
        },
        successUrl: (json['success_url'] as String?) ?? '',
        failureUrl: (json['failure_url'] as String?) ?? '',
        testMode: (json['test_mode'] as bool?) ?? true,
        expiresAt: parseTimestampOrNull(json['expires_at']),
      );

  final String intentId;
  final String bookingId;

  /// Whole NPR: the booking snapshot total.
  final int amount;
  final String transactionUuid;

  /// The eSewa form page and the signed fields posted to it.
  final String formUrl;
  final Map<String, String> fields;

  /// The web view stops at these addresses (they are never loaded).
  final String successUrl;
  final String failureUrl;
  final bool testMode;
  final DateTime? expiresAt;

  @override
  List<Object?> get props => [
        intentId,
        bookingId,
        amount,
        transactionUuid,
        formUrl,
        fields,
        successUrl,
        failureUrl,
        testMode,
        expiresAt,
      ];
}

/// The outcome of a verification (Edge Function `esewa`, action verify).
enum GatewayResult {
  completed,
  alreadyCompleted,
  pending,
  failed,
  refundDue;

  static GatewayResult fromWire(String? wire) => switch (wire) {
        'completed' => GatewayResult.completed,
        'already_completed' => GatewayResult.alreadyCompleted,
        'failed' => GatewayResult.failed,
        'refund_due' => GatewayResult.refundDue,
        _ => GatewayResult.pending,
      };

  bool get isPaid =>
      this == GatewayResult.completed || this == GatewayResult.alreadyCompleted;
}

class GatewayVerification extends Equatable {
  const GatewayVerification({
    required this.result,
    this.bookingStatus,
    this.error,
  });

  factory GatewayVerification.fromJson(Map<String, dynamic> json) =>
      GatewayVerification(
        result: GatewayResult.fromWire(json['result'] as String?),
        bookingStatus: json['booking_status'] as String?,
        error: json['error'] as String?,
      );

  final GatewayResult result;
  final String? bookingStatus;

  /// For example amount_mismatch, booking_not_payable, canceled, GATEWAY_UNREACHABLE.
  final String? error;

  @override
  List<Object?> get props => [result, bookingStatus, error];
}

/// The newest eSewa attempt of a booking (`get_gateway_payment`), or one row of the admin list.
class GatewayPayment extends Equatable {
  const GatewayPayment({
    required this.intentId,
    required this.bookingId,
    required this.amount,
    required this.status,
    required this.createdAt,
    this.transactionUuid,
    this.gatewayRef,
    this.gatewayStatus,
    this.failureReason,
    this.completedAt,
    this.expiresAt,
    this.itemTitle,
    this.borrowerName,
    this.bookingStatus,
  });

  factory GatewayPayment.fromJson(Map<String, dynamic> json) => GatewayPayment(
        intentId: json['intent_id'] as String,
        bookingId: json['booking_id'] as String,
        amount: wholeNpr(json['amount']),
        status: (json['status'] as String?) ?? 'pending',
        createdAt: parseTimestamp(json['created_at']),
        transactionUuid: json['transaction_uuid'] as String?,
        gatewayRef: json['gateway_ref'] as String?,
        gatewayStatus: json['gateway_status'] as String?,
        failureReason: json['failure_reason'] as String?,
        completedAt: parseTimestampOrNull(json['completed_at']),
        expiresAt: parseTimestampOrNull(json['expires_at']),
        itemTitle: json['item_title'] as String?,
        borrowerName: json['borrower_name'] as String?,
        bookingStatus: json['booking_status'] as String?,
      );

  final String intentId;
  final String bookingId;
  final int amount;

  /// pending, completed, failed, expired, superseded or refund_due.
  final String status;
  final DateTime createdAt;
  final String? transactionUuid;

  /// eSewa's reference (ref_id) once paid.
  final String? gatewayRef;
  final String? gatewayStatus;
  final String? failureReason;
  final DateTime? completedAt;
  final DateTime? expiresAt;

  // Admin list only.
  final String? itemTitle;
  final String? borrowerName;
  final String? bookingStatus;

  bool get isOpen =>
      status == 'pending' &&
      (expiresAt == null || expiresAt!.isAfter(DateTime.now().toUtc()));

  @override
  List<Object?> get props => [
        intentId,
        bookingId,
        amount,
        status,
        createdAt,
        transactionUuid,
        gatewayRef,
        gatewayStatus,
        failureReason,
        completedAt,
        expiresAt,
        itemTitle,
        borrowerName,
        bookingStatus,
      ];
}

/// eSewa in TEST MODE (Build 1.3). The amount always comes from the booking snapshot on the server.
/// Owner: Srijan (built by Mohan); the Borrower screens are Smaran's, the admin list Mohan's.
abstract class GatewayPaymentRepository {
  /// Whether eSewa is offered, the instant-booking hold and the address rule.
  Future<PaymentOptions> options();

  /// Records the borrower terms tick and opens an attempt. The same [idempotencyKey] returns the same
  /// attempt (a double tap creates one payment). Errors: GATEWAY_DISABLED, INVALID_STATE,
  /// KYC_NOT_VERIFIED, TERMS_NOT_ACCEPTED, TERMS_VERSION_MISMATCH, ADDRESS_REQUIRED, FUNCTION_MISSING.
  Future<GatewayCheckout> start({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
    String? idempotencyKey,
  });

  /// Asks eSewa (server to server) whether the attempt was paid. [callbackData] is the `data` value of the
  /// success redirect when the app saw it; a forged one fails with GATEWAY_MISMATCH.
  Future<GatewayVerification> verify(String intentId, {String? callbackData});

  /// The newest attempt of a booking, null when there is none (Borrower and admins).
  Future<GatewayPayment?> latest(String bookingId);

  /// Admins: every attempt, newest first, optionally one status. Read-only.
  Future<List<GatewayPayment>> adminList({String? status});
}
