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
  // Phase 3 (Build 0.6).
  'NOTE_REQUIRED': 'Please write a note. It is kept in the audit log.',
  'OPEN_CASE_EXISTS':
      'This booking has an issue (damage, a return issue or a Borrower '
          'concern). Decide it in Disputes instead of settling it.',
  'LATE_RULE_NOT_APPROVED':
      'This item came back late. The late-fee rule is not approved yet, so '
          'decide the booking in Disputes (no deduction, or a deduction you '
          'choose).',
  'SETTING_UNAVAILABLE':
      'A platform setting is missing (return grace hours or legal action '
          'period). Set it in Platform settings first.',
  'CANNOT_TARGET_ADMIN': 'Admin accounts cannot be suspended here.',
  'PAYMENT_NOT_VERIFIED':
      'The payment of this booking is not verified correctly. Check it first.',
  'HANDOVER_MISSING': 'The handover evidence of this booking is incomplete.',
  'RETURN_EVIDENCE_MISSING':
      'The return evidence of this booking is incomplete.',
  'LEDGER_MISMATCH':
      'The ledger of this booking does not match. Do not pay; tell the lead.',
  'PROOF_MISSING': 'The payout proof file was not found. Upload it again.',
};

/// Text that is safe to show to an admin for any failed action. [overrides] replaces the text
/// of some codes for one screen (for example INVALID_VALUE on the case screen).
String adminErrorText(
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
