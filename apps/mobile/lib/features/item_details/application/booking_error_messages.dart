import 'package:rental_core/rental_core.dart';

const String _generic = 'Something went wrong. Please try again.';

/// Friendly text for each error code in docs/api-contract.md section 11.
/// (Later this can move to rental_core/errors.)
const Map<String, String> _messages = {
  'NOT_AUTHENTICATED': 'Please sign in to continue.',
  'NOT_ALLOWED': 'You cannot do this on this booking.',
  'ACCOUNT_RESTRICTED': 'Your account is restricted. Please contact support.',
  'MODE_NOT_ACTIVE':
      'Rental requests through Sapati are switched off right now. Your '
          'running bookings are not affected.',
  'USER_BLOCKED': 'You and this person cannot send each other messages.',
  'KYC_REQUIRED': 'Please submit your ID before sending a request.',
  'PHONE_REQUIRED':
      'Please add your mobile number in Profile before sending a request.',
  'KYC_NOT_VERIFIED':
      'Payment opens after an admin has checked both IDs. Please wait.',
  'ITEM_UNAVAILABLE': 'This item is no longer available.',
  'OWN_ITEM': 'You cannot rent your own item.',
  'INVALID_DATES': 'Please choose dates that start today or later.',
  'DATES_TAKEN': 'Those dates are already booked. Please choose other dates.',
  'DUPLICATE_REQUEST':
      'You already have a pending request for these dates on this item.',
  'INVALID_STATE': 'This booking has already changed. Please refresh.',
  'SETTING_UNAVAILABLE':
      'The platform rules are not available right now. Please try later.',
  'TERMS_UNAVAILABLE':
      'The terms are not available right now. Please try later.',
  'TERMS_NOT_ACCEPTED': 'Please tick the box to accept the terms.',
  'TERMS_VERSION_MISMATCH':
      'The terms changed. Please reopen this screen and read them again.',
  'PROOF_MISSING': 'The payment photo did not upload. Please add it again.',
  'INVALID_VALUE': 'Please check the payment details and try again.',
  'CODE_LOCKED': 'The handover code is locked. Please contact Sapati support.',
  'CODE_USED': 'The handover code was already used.',
  'IMAGE_TOO_LARGE': 'This photo is too large. Please choose a smaller one.',
  'UPLOAD_FAILED': 'The photo could not be uploaded. Please try again.',
  'NETWORK': 'No connection. Check your internet and try again.',
  // Handover, return and settlement.
  'NOTE_REQUIRED': 'Please describe the problem in a few words.',
  'GATEWAY_DISABLED':
      'Online payment is switched off right now. Please pay by QR instead.',
  'GATEWAY_MISMATCH':
      'That payment answer did not come from eSewa. Tap "Check payment '
          'status" to ask eSewa directly.',
  'GATEWAY_UNREACHABLE':
      'eSewa did not answer. Tap "Check payment status" in a minute.',
  'FUNCTION_MISSING': 'Online payment is not set up on this server yet.',
  'ONLINE_PAYMENT_ONLY': 'This instant booking is paid online with eSewa only.',
  'ADDRESS_REQUIRED':
      'Please add the delivery address before you pay. The Owner brings '
          'the item there.',
  'RATE_LIMITED': 'You are sending messages too fast. Please wait a minute.',
  'ALREADY_REPORTED': 'You have already reported this. Sapati is checking it.',
  'REASON_REQUIRED': 'Please say in a few words what is wrong.',
  'EVIDENCE_MISSING': 'The photo did not upload. Please try again.',
};

/// Turns any error into text that is safe to show to the user.
String friendlyBookingError(Object error) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}
