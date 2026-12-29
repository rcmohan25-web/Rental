import 'package:rental_core/rental_core.dart' show AppException;

/// How providers repeat a failed read. While Riverpod repeats, a screen shows its loading state, and by
/// default that lasts 38 seconds, also for an answer that never changes ("not allowed"). So only a lost
/// connection is repeated, twice within a second; after that the screen shows the error with "Retry".
Duration? retryLostConnection(int retryCount, Object error) {
  if (retryCount >= 2) return null;
  if (error is! AppException || error.code != 'NETWORK') return null;
  return Duration(milliseconds: 200 << retryCount);
}
