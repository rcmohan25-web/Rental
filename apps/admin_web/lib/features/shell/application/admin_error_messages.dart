import 'package:rental_core/rental_core.dart';

const String _generic = 'Could not save. Please try again.';

const Map<String, String> _messages = {
  'KYC_NOT_VERIFIED':
      'Both IDs must be checked first. Open the ID verification queue.',
  'INVALID_STATE':
      'Someone already changed this order. Reload the list and look again.',
  'AMOUNT_MISMATCH':
      'The amount does not match fee plus deposit. Check the Sapati account '
          'statement, then reject the payment with a reason if it is wrong.',
  'REASON_REQUIRED': 'Please give a reason.',
  'INVALID_VALUE':
      'That value is not allowed. The minimum deposit must not be higher than '
          'the minimum declared value.',
  'INVALID_KEY': 'That setting does not exist.',
  'NOT_ADMIN': 'Only Sapati admins can do this.',
  'TERMS_NOT_ACCEPTED': 'The terms were not accepted for this order.',
  'NETWORK': 'No connection. Check your internet and try again.',
};

/// Text that is safe to show to an admin for any failed action.
String adminErrorText(Object error) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}
