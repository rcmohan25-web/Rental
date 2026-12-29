import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/paged.dart';

/// The one place the owner_inbox feature picks its repository.
final ownerBookingRepositoryProvider = Provider<OwnerBookingRepository>(
  (ref) => RentalBackend.ownerBookings(),
);

/// Requests and bookings of the signed-in Owner, newest first. Invalidate after any change.
final incomingRequestsProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<IncomingRequest>, ListPage<IncomingRequest>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(ownerBookingRepositoryProvider);
    return (after) => repo.listIncoming(after: after);
  }),
);

/// The owner terms version snapshotted on one booking.
final ownerTermsProvider =
    FutureProvider.autoDispose.family<TermsDocument, String>(
  (ref, bookingId) =>
      ref.watch(ownerBookingRepositoryProvider).ownerTerms(bookingId),
);

const String _generic = 'Something went wrong. Please try again.';

const Map<String, String> _messages = {
  'KYC_REQUIRED': 'Please submit your ID before you accept a request.',
  'PHONE_REQUIRED':
      'Please add your mobile number in Profile before you accept a request.',
  'ACCOUNT_RESTRICTED': 'Your account is restricted. Please contact support.',
  'NOT_ALLOWED': 'You cannot change this request.',
  'INVALID_STATE':
      'This request has already changed (it may have expired or been '
          'declined). Pull down to refresh.',
  'DATES_TAKEN': 'Those dates were already taken by another booking.',
  'ITEM_UNAVAILABLE':
      'This item is paused or removed, so it cannot be accepted.',
  'TERMS_NOT_ACCEPTED': 'Please tick the box to accept the owner terms.',
  'TERMS_VERSION_MISMATCH':
      'The terms changed. Close this window and open the request again.',
  'TERMS_UNAVAILABLE':
      'The terms are not available right now. Please try later.',
  'SETTING_UNAVAILABLE':
      'The platform rules are not available right now. Please try later.',
  'NETWORK': 'No connection. Check your internet and try again.',
};

/// Text that is safe to show for any inbox error.
String friendlyInboxError(Object error) {
  if (error is AppException) {
    final code = error.code;
    if (code != null && _messages.containsKey(code)) return _messages[code]!;
  }
  return _generic;
}
