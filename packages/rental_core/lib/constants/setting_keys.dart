/// Keys of the app_settings table (plan Section 4.3 plus the minimum deposit
/// decided with the supervisor). The values are set by an admin and are never
/// hard-coded in the apps.
abstract final class SettingKeys {
  static const String commissionRate = 'commission_rate';
  static const String depositRate = 'deposit_rate';

  /// Fixed minimum security deposit in NPR, used for low-value products.
  static const String minDepositAmount = 'min_deposit_amount';
  static const String lateFeeMultiplier = 'late_fee_multiplier';
  static const String returnGraceHours = 'return_grace_hours';
  static const String legalActionPeriodDays = 'legal_action_period_days';
  static const String requestExpiryHours = 'request_expiry_hours';
  static const String minDeclaredValue = 'min_declared_value';
  static const String autoApproveOrders = 'auto_approve_orders';

  /// Days after an undisputed completion before the handover ID and face photos are deleted
  /// (Build 0.7 retention job). 30 days, approved by the supervisor on 3 Dec 2026.
  static const String idPhotoRetentionDays = 'id_photo_retention_days';

  /// Build 1.1: a saved mobile number is needed to request, accept or publish
  /// (PHONE_REQUIRED). On by default; not a money setting, so not snapshotted.
  static const String phoneRequired = 'phone_required';

  /// Build 1.3: eSewa in test mode on or off (the QR channels always stay).
  static const String gatewayPayments = 'gateway_payments';

  /// Build 1.4: minutes an instant booking waits for its online payment.
  static const String paymentHoldMinutes = 'payment_hold_minutes';

  /// Build 1.4: a delivery address is needed before paying.
  static const String deliveryAddressRequired = 'delivery_address_required';

  static const List<String> all = [
    commissionRate,
    depositRate,
    minDepositAmount,
    lateFeeMultiplier,
    returnGraceHours,
    legalActionPeriodDays,
    requestExpiryHours,
    minDeclaredValue,
    autoApproveOrders,
    idPhotoRetentionDays,
    phoneRequired,
    gatewayPayments,
    paymentHoldMinutes,
    deliveryAddressRequired,
  ];
}
