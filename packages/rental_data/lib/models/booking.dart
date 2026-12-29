import 'package:equatable/equatable.dart';

import 'enums.dart';
import 'json_helpers.dart';
import 'marketplace.dart';

/// One row of `bookings`. All money columns are snapshots taken by
/// `create_booking_request`; later changes to settings never alter them.
///
/// Dart keeps rates as basis points (exact integers). On the wire the team
/// contract uses fractions: `commission_rate` 0.1000, `deposit_rate` 0.2000.
/// JSON keys for the money snapshot follow the contract
/// (`agreed_daily_rate`, `rental_days`, `declared_value_snapshot`,
/// `rental_fee`, `deposit_amount`, `min_deposit_amount`, `commission_amount`,
/// `lender_earning`).
class Booking extends Equatable {
  const Booking({
    required this.id,
    required this.itemId,
    required this.ownerId,
    required this.renterId,
    required this.startDate,
    required this.endDate,
    required this.status,
    required this.days,
    required this.dailyPrice,
    required this.declaredValue,
    required this.rentalFee,
    required this.deposit,
    required this.commissionRateBps,
    required this.depositRateBps,
    required this.commissionAmount,
    required this.ownerEarning,
    required this.termsVersionIds,
    required this.createdAt,
    required this.updatedAt,
    this.minDepositAmount = 0,
    this.lateFeeMultiplierX100,
    this.returnGraceHours,
    this.idempotencyKey,
    this.declineReason,
    this.receiptConfirmedAt,
    this.isOverdue = false,
    this.isEscalated = false,
    this.hasDamageReport = false,
    this.deliveryFee = 0,
    this.instant = false,
    this.paymentHoldUntil,
    this.marketplaceMode = MarketplaceMode.managedRental,
    this.marketplaceVersion = 1,
  });

  /// Only the columns of the committed schema are required. The snapshot and
  /// evidence columns are read when present.
  factory Booking.fromJson(Map<String, dynamic> json) => Booking(
        id: json['id'] as String,
        itemId: json['item_id'] as String,
        ownerId: json['lender_id'] as String,
        renterId: json['borrower_id'] as String,
        startDate: parseDate(json['start_date']),
        endDate: parseDate(json['end_date']),
        status: BookingStatus.fromWire(json['status'] as String),
        days: json['rental_days'] as int,
        dailyPrice: wholeNpr(json['agreed_daily_rate']),
        declaredValue: wholeNpr(json['declared_value_snapshot']),
        rentalFee: wholeNpr(json['rental_fee']),
        deposit: wholeNpr(json['deposit_amount']),
        commissionRateBps: rateToBps(json['commission_rate']),
        depositRateBps: rateToBps(json['deposit_rate']),
        minDepositAmount: json['min_deposit_amount'] == null
            ? 0
            : wholeNpr(json['min_deposit_amount']),
        commissionAmount: wholeNpr(json['commission_amount']),
        ownerEarning: wholeNpr(json['lender_earning']),
        lateFeeMultiplierX100: json['late_fee_multiplier'] == null
            ? null
            : (((json['late_fee_multiplier'] as num) * 100).round()),
        returnGraceHours: json['return_grace_hours'] as int?,
        termsVersionIds: json['terms_version_ids'] == null
            ? const []
            : List<String>.from(json['terms_version_ids'] as List<dynamic>),
        declineReason: json['decline_reason'] as String?,
        receiptConfirmedAt: parseTimestampOrNull(json['receipt_confirmed_at']),
        isOverdue: (json['is_overdue'] as bool?) ?? false,
        isEscalated: (json['is_escalated'] as bool?) ?? false,
        hasDamageReport: (json['has_damage_report'] as bool?) ?? false,
        idempotencyKey: json['idempotency_key'] as String?,
        createdAt: parseTimestamp(json['created_at']),
        updatedAt: parseTimestamp(json['updated_at']),
        deliveryFee:
            json['delivery_fee'] == null ? 0 : wholeNpr(json['delivery_fee']),
        instant: (json['instant'] as bool?) ?? false,
        paymentHoldUntil: parseTimestampOrNull(json['payment_hold_until']),
        // Missing in answers from before contract v2.13; those bookings were managed, version 1.
        marketplaceMode: json['marketplace_mode'] == null
            ? MarketplaceMode.managedRental
            : MarketplaceMode.fromWire(json['marketplace_mode'] as String),
        marketplaceVersion:
            (json['marketplace_config_version'] as num?)?.toInt() ?? 1,
      );

  final String id;
  final String itemId;

  /// The Owner.
  final String ownerId;
  final String renterId;

  /// Inclusive date range.
  final DateTime startDate;
  final DateTime endDate;
  final BookingStatus status;

  // Snapshots (whole NPR, rates in basis points).
  final int days;
  final int dailyPrice;
  final int declaredValue;
  final int rentalFee;
  final int deposit;
  final int commissionRateBps;
  final int depositRateBps;

  /// The minimum deposit that applied when the request was made (whole NPR).
  /// 0 for bookings created before the minimum existed.
  final int minDepositAmount;
  final int commissionAmount;
  final int ownerEarning;

  /// Optional late-fee rule snapshot (x100). Null when not stored.
  final int? lateFeeMultiplierX100;
  final int? returnGraceHours;

  /// The committed schema stores `terms_version_ids uuid[]`; the relational
  /// snapshot is `booking_terms`.
  final List<String> termsVersionIds;
  final String? declineReason;

  /// Set by confirm_receipt; the status stays handed_over.
  final DateTime? receiptConfirmedAt;
  final bool isOverdue;
  final bool isEscalated;
  final bool hasDamageReport;

  /// Retry key of create_booking_request (planned in the contract).
  final String? idempotencyKey;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// The Owner's delivery fee snapshotted with the request (whole NPR). The Owner keeps all
  /// of it, so [ownerEarning] (`lender_earning`) already includes it. 0 for older bookings.
  final int deliveryFee;

  /// Auto-accepted (instant) booking: paid online only, within [paymentHoldUntil].
  final bool instant;
  final DateTime? paymentHoldUntil;

  /// The mode the booking began in and keeps to its end, whatever the marketplace does later.
  final MarketplaceMode marketplaceMode;

  /// The configuration version at that moment.
  final int marketplaceVersion;

  /// What the Renter pays in total (fee + refundable deposit + delivery fee).
  int get renterPays => rentalFee + deposit + deliveryFee;

  /// Only the fields the fake repositories need to change.
  Booking copyWith({
    BookingStatus? status,
    String? declineReason,
    DateTime? updatedAt,
  }) =>
      Booking(
        id: id,
        itemId: itemId,
        ownerId: ownerId,
        renterId: renterId,
        startDate: startDate,
        endDate: endDate,
        status: status ?? this.status,
        days: days,
        dailyPrice: dailyPrice,
        declaredValue: declaredValue,
        rentalFee: rentalFee,
        deposit: deposit,
        commissionRateBps: commissionRateBps,
        depositRateBps: depositRateBps,
        minDepositAmount: minDepositAmount,
        commissionAmount: commissionAmount,
        ownerEarning: ownerEarning,
        lateFeeMultiplierX100: lateFeeMultiplierX100,
        returnGraceHours: returnGraceHours,
        termsVersionIds: termsVersionIds,
        declineReason: declineReason ?? this.declineReason,
        receiptConfirmedAt: receiptConfirmedAt,
        isOverdue: isOverdue,
        isEscalated: isEscalated,
        hasDamageReport: hasDamageReport,
        idempotencyKey: idempotencyKey,
        createdAt: createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
        deliveryFee: deliveryFee,
        instant: instant,
        paymentHoldUntil: paymentHoldUntil,
        marketplaceMode: marketplaceMode,
        marketplaceVersion: marketplaceVersion,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'item_id': itemId,
        'lender_id': ownerId,
        'borrower_id': renterId,
        'start_date': formatDate(startDate),
        'end_date': formatDate(endDate),
        'status': status.wire,
        'rental_days': days,
        'agreed_daily_rate': dailyPrice,
        'declared_value_snapshot': declaredValue,
        'rental_fee': rentalFee,
        'deposit_amount': deposit,
        'commission_rate': bpsToRate(commissionRateBps),
        'deposit_rate': bpsToRate(depositRateBps),
        'min_deposit_amount': minDepositAmount,
        'commission_amount': commissionAmount,
        'lender_earning': ownerEarning,
        'late_fee_multiplier':
            lateFeeMultiplierX100 == null ? null : lateFeeMultiplierX100! / 100,
        'return_grace_hours': returnGraceHours,
        'terms_version_ids': termsVersionIds,
        'decline_reason': declineReason,
        'receipt_confirmed_at': receiptConfirmedAt == null
            ? null
            : formatTimestamp(receiptConfirmedAt!),
        'is_overdue': isOverdue,
        'is_escalated': isEscalated,
        'has_damage_report': hasDamageReport,
        'idempotency_key': idempotencyKey,
        'created_at': formatTimestamp(createdAt),
        'updated_at': formatTimestamp(updatedAt),
        'delivery_fee': deliveryFee,
        'instant': instant,
        'payment_hold_until': paymentHoldUntil == null
            ? null
            : formatTimestamp(paymentHoldUntil!),
        'marketplace_mode': marketplaceMode.wire,
        'marketplace_config_version': marketplaceVersion,
      };

  @override
  List<Object?> get props => [
        id,
        itemId,
        ownerId,
        renterId,
        startDate,
        endDate,
        status,
        days,
        dailyPrice,
        declaredValue,
        rentalFee,
        deposit,
        commissionRateBps,
        depositRateBps,
        minDepositAmount,
        commissionAmount,
        ownerEarning,
        lateFeeMultiplierX100,
        returnGraceHours,
        termsVersionIds,
        declineReason,
        receiptConfirmedAt,
        isOverdue,
        isEscalated,
        hasDamageReport,
        idempotencyKey,
        createdAt,
        updatedAt,
        deliveryFee,
        instant,
        paymentHoldUntil,
        marketplaceMode,
        marketplaceVersion,
      ];
}
