import '../../../shared/friendly_errors.dart';

/// Text for the error codes of Peer-to-Peer conversations (docs/api-contract.md section 5.6b).
String friendlyMessageError(Object error) => friendlyError(
      error,
      overrides: const {
        'NOT_ALLOWED': 'You cannot open this conversation.',
        'USER_BLOCKED': 'You and this person cannot send each other messages.',
        'KYC_REQUIRED': 'Please submit your ID before you write to an Owner.',
        'PHONE_REQUIRED': 'Please add your mobile number in Profile first.',
        'OWN_ITEM': 'This is your own listing.',
        'INVALID_STATE': 'This conversation is closed.',
        'INVALID_VALUE': 'A message has 1 to 1,000 characters.',
        'RATE_LIMITED':
            'You are sending many messages, or you started 10 new conversations '
                'today. Please try again later.',
        'TERMS_UNAVAILABLE':
            'The terms are not available right now. Please try later.',
        'TERMS_NOT_ACCEPTED':
            'Please accept the terms first. Tap Send again to read them.',
        'TERMS_VERSION_MISMATCH':
            'The terms changed. Tap Send again to read them.',
      },
    );
