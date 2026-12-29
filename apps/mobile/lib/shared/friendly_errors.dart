import 'package:rental_core/rental_core.dart';

const String _generic = 'Something went wrong. Please try again.';

/// Text for the error codes of the notification, review, report and account features (and a no-connection message everywhere).
/// [overrides] replaces the text of some codes for one screen.
const Map<String, String> _messages = {
  'NETWORK': 'No internet connection. Check your data or Wi-Fi and try again.',
  'NOT_AUTHENTICATED': 'Please sign in again.',
  'ACCOUNT_RESTRICTED':
      'Your account is suspended or deleted, so this is not possible. '
          'Contact Sapati support.',
  'NOT_ALLOWED': 'This is not possible for your account.',
  'INVALID_STATE': 'This changed in the meantime. Pull down to refresh.',
  'INVALID_VALUE': 'Please check what you entered.',
  'REASON_REQUIRED': 'Please write a reason.',
  'ALREADY_REVIEWED': 'You already rated this booking.',
  'ALREADY_REPORTED':
      'You already reported this. Sapati is looking at it and will let you '
          'know.',
  'ITEM_UNAVAILABLE': 'This listing is not available any more.',
  'CANNOT_TARGET_ADMIN': 'Sapati staff cannot be reported here. Write to '
      'support instead.',
  'ACTIVE_BOOKINGS_EXIST':
      'You have a booking in progress. Finish or cancel it before deleting '
          'your account.',
  'OPEN_CASE_EXISTS':
      'A booking of yours has an open case. It must be decided before you '
          'can delete your account.',
  'PAYOUT_PENDING':
      'Sapati still owes you a payout or a deposit refund. Wait until it is '
          'paid, then delete your account.',
  'FUNCTION_MISSING':
      'Account deletion is not available on this server yet. Contact '
          'Sapati support.',
};

String friendlyError(Object error, {Map<String, String> overrides = const {}}) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && overrides.containsKey(code)) return overrides[code]!;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}
