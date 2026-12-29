/// Keys of the app_settings table (with the minimum deposit
/// docs/business-rules.md). The values are set by an admin and are never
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
  /// (retention job). 30 days.
  static const String idPhotoRetentionDays = 'id_photo_retention_days';

  /// A saved mobile number is needed to request, accept or publish
  /// (PHONE_REQUIRED). On by default; not a money setting, so not snapshotted.
  static const String phoneRequired = 'phone_required';

  /// eSewa in test mode on or off (the QR channels always stay).
  static const String gatewayPayments = 'gateway_payments';

  /// Minutes an instant booking waits for its online payment.
  static const String paymentHoldMinutes = 'payment_hold_minutes';

  /// A delivery address is needed before paying.
  static const String deliveryAddressRequired = 'delivery_address_required';

  /// Admins need a code from an authenticator app on top of the password.
  static const String adminTwoStepRequired = 'admin_two_step_required';

  /// Days Sapati has to answer a complaint. Used for new complaints.
  static const String complaintResponseDays = 'complaint_response_days';

  /// Sapati agreed to the prohibited items list. Any change of the list
  /// switches it off.
  static const String prohibitedItemsApproved = 'prohibited_items_approved';

  // Company details, shown to everyone in the app (get_legal_info). Text, may be empty.
  static const String companyName = 'company_name';
  static const String companyRegistrationNumber = 'company_registration_number';
  static const String companyPan = 'company_pan';

  /// The number the Department of Commerce gives a registered platform.
  static const String companyListingNumber = 'company_listing_number';
  static const String companyAddress = 'company_address';
  static const String companyContactPerson = 'company_contact_person';
  static const String supportEmail = 'support_email';
  static const String supportPhone = 'support_phone';

  static const List<String> company = [
    companyName,
    companyRegistrationNumber,
    companyPan,
    companyListingNumber,
    companyAddress,
    companyContactPerson,
    supportEmail,
    supportPhone,
  ];

  static const List<String> all = [
    ...company,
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
    adminTwoStepRequired,
    complaintResponseDays,
    prohibitedItemsApproved,
  ];
}
