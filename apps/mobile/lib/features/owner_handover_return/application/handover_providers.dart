import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/paged.dart';

/// The one place the Owner handover and return screens pick their repositories.
final ownerHandoverRepositoryProvider = Provider<OwnerHandoverRepository>(
  (ref) => RentalBackend.ownerHandover(),
);

final handoverBookingsRepositoryProvider = Provider<OwnerBookingRepository>(
  (ref) => RentalBackend.ownerBookings(),
);

/// The statuses this feature works on.
const Set<BookingStatus> handoverStatuses = {
  BookingStatus.paymentVerified,
  BookingStatus.handedOver,
  BookingStatus.returned,
  BookingStatus.disputed,
};

/// The Owner's bookings from payment verified to the return, newest first. After any change, call
/// [refreshHandovers].
final handoverBookingsProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<IncomingRequest>, ListPage<IncomingRequest>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(handoverBookingsRepositoryProvider);
    return (after) =>
        repo.listIncoming(statuses: handoverStatuses, after: after);
  }),
);

/// One booking of the Owner, however old it is (null when it is not in this part of the journey).
final handoverBookingProvider =
    FutureProvider.autoDispose.family<IncomingRequest?, String>(
  (ref, bookingId) async {
    final found =
        await ref.watch(handoverBookingsRepositoryProvider).incoming(bookingId);
    return found != null && handoverStatuses.contains(found.booking.status)
        ? found
        : null;
  },
);

void refreshHandovers(WidgetRef ref) {
  ref
    ..invalidate(handoverBookingsProvider)
    ..invalidate(handoverBookingProvider);
}

/// Verified name, attempts left and lock state for the handover screen.
final handoverCheckProvider =
    FutureProvider.autoDispose.family<HandoverCheck, String>(
  (ref, bookingId) =>
      ref.watch(ownerHandoverRepositoryProvider).handoverCheck(bookingId),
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
          'to reset it; the Renter then sees a new code.',
  'CODE_INVALID': 'Wrong handover code. Ask the Renter to read it again.',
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
