import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// The one place the Renter handover and return screens pick their repositories.
final renterHandoverRepositoryProvider = Provider<RenterHandoverRepository>(
  (ref) => RentalBackend.renterHandover(),
);

final handoverBookingsRepositoryProvider = Provider<RenterBookingRepository>(
  (ref) => RentalBackend.renterBookings(),
);

/// The statuses this feature works on.
const Set<BookingStatus> handoverStatuses = {
  BookingStatus.paymentVerified,
  BookingStatus.handedOver,
  BookingStatus.returned,
  BookingStatus.disputed,
};

/// The Renter's bookings from payment verified to the return. Invalidate after any change.
final handoverBookingsProvider =
    FutureProvider.autoDispose<List<IncomingRequest>>((ref) async {
  final all =
      await ref.watch(handoverBookingsRepositoryProvider).listIncoming();
  return all.where((r) => handoverStatuses.contains(r.booking.status)).toList();
});

/// One booking of the Renter, from the same list (null when it is not there any more).
final handoverBookingProvider =
    FutureProvider.autoDispose.family<IncomingRequest?, String>(
  (ref, bookingId) async {
    final list = await ref.watch(handoverBookingsProvider.future);
    for (final r in list) {
      if (r.booking.id == bookingId) return r;
    }
    return null;
  },
);

/// Verified name, attempts left and lock state for the handover screen.
final handoverCheckProvider =
    FutureProvider.autoDispose.family<HandoverCheck, String>(
  (ref, bookingId) =>
      ref.watch(renterHandoverRepositoryProvider).handoverCheck(bookingId),
);

const String _generic = 'Something went wrong. Please try again.';

const Map<String, String> _messages = {
  'NOT_ALLOWED': 'This is not your booking.',
  'ACCOUNT_RESTRICTED': 'Your account is restricted. Please contact support.',
  'INVALID_STATE':
      'This booking has already moved on. Go back and refresh the list.',
  'EVIDENCE_MISSING':
      'A photo is missing or did not upload. Add every photo again and retry.',
  'CODE_USED': 'This handover is already recorded.',
  'CODE_LOCKED':
      'The handover code is locked after five wrong tries. Ask Sapati support '
          'to reset it; the Borrower then sees a new code.',
  'CODE_INVALID': 'Wrong handover code. Ask the Borrower to read it again.',
  'NOTE_REQUIRED': 'Please describe the issue in a few words.',
  'INVALID_VALUE':
      'Please check the details: at most 5 photos, and a claim of 0 or more.',
  'IMAGE_TOO_LARGE': 'This photo is too large. Please choose a smaller one.',
  'UPLOAD_FAILED': 'The photo could not be uploaded. Please try again.',
  'NETWORK': 'No connection. Check your internet and try again.',
};

/// Text that is safe to show for any handover, return or damage error.
String friendlyHandoverError(Object error) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}
