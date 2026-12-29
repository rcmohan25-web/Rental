import 'package:rental_core/rental_core.dart';

const String _generic = 'Something went wrong. Please try again.';

const Map<String, String> _messages = {
  'INVALID_CREDENTIALS': 'Wrong e-mail or password.',
  'EMAIL_TAKEN': 'This e-mail already has an account. Try logging in.',
  'WEAK_PASSWORD': 'Please choose a password with at least 8 characters.',
  'EMAIL_NOT_CONFIRMED': 'Please confirm your e-mail first, then log in.',
  'INVALID_CODE': 'This code is wrong or too old. Check the newest e-mail, or '
      'ask for a new code.',
  'SAME_PASSWORD': 'Choose a password you are not using now.',
  'TOO_MANY_REQUESTS': 'Too many tries. Wait a few minutes and try again.',
  'TWO_STEP_REQUIRED':
      'Sapati staff accounts are changed in the admin panel, not here.',
  'NETWORK': 'No connection. Check your internet and try again.',
  'INVALID_PHONE': 'Enter a Nepali mobile number, for example 98XXXXXXXX.',
  'PHONE_TAKEN': 'This mobile number is already used by another account.',
  'PHONE_REQUIRED': 'Please add your mobile number first.',
  'ACCOUNT_RESTRICTED': 'Your account is restricted. Please contact support.',
};

/// Text that is safe to show for any sign-in, sign-up or profile error.
/// [overrides] replaces the text of some codes for one screen.
String friendlyAuthError(
  Object error, {
  Map<String, String> overrides = const {},
}) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && overrides.containsKey(code)) return overrides[code]!;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}

/// Simple e-mail check for the forms (the server still has the last word).
String? validateEmail(String? value) {
  final text = value?.trim() ?? '';
  if (text.isEmpty) return 'Enter your e-mail.';
  final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text);
  return ok ? null : 'Enter a valid e-mail.';
}

String? validatePassword(String? value) {
  if ((value ?? '').length < 8) return 'Use at least 8 characters.';
  return null;
}

/// Supabase sends six digits unless a project is set to more (ten at most).
String? validateCode(String? value) {
  final ok = RegExp(r'^\d{6,10}$').hasMatch((value ?? '').trim());
  return ok ? null : 'Enter the digits from the e-mail.';
}
