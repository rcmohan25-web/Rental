import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/models.dart';

/// One request or booking in the Owner's inbox. Only the Renter's first name is here:
/// no phone number and no address (they unlock after payment verification).
class IncomingRequest extends Equatable {
  const IncomingRequest({
    required this.booking,
    required this.itemTitle,
    required this.renterFirstName,
  });

  /// Reads one element of the `list_renter_inbox` result.
  factory IncomingRequest.fromJson(Map<String, dynamic> json) =>
      IncomingRequest(
        booking: Booking.fromJson(
          Map<String, dynamic>.from(json['booking'] as Map),
        ),
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        renterFirstName: (json['borrower_first_name'] as String?) ?? '',
      );

  final Booking booking;
  final String itemTitle;
  final String renterFirstName;

  @override
  List<Object?> get props => [booking, itemTitle, renterFirstName];
}

/// Owner-side booking calls (RPCs `list_renter_inbox` and `renter_decide_booking`).
abstract class OwnerBookingRepository {
  /// Newest first. Null [statuses] means every status.
  Future<ListPage<IncomingRequest>> listIncoming({
    Set<BookingStatus>? statuses,
    String? after,
    int limit = ListPage.size,
  });

  /// One request or booking, however old it is. Null when it is not the Owner's.
  Future<IncomingRequest?> incoming(String bookingId);

  /// The owner terms version snapshotted on the booking.
  Future<TermsDocument> ownerTerms(String bookingId);

  /// Accepts a request. The tick travels with it: TERMS_NOT_ACCEPTED when [termsAccepted] is
  /// false, TERMS_VERSION_MISMATCH when [termsId] is not the snapshotted version. Pending
  /// requests for overlapping dates are declined by the server.
  Future<void> accept({
    required String bookingId,
    required String termsId,
    required bool termsAccepted,
    required String appVersion,
  });

  /// Declines a request. A reason is optional.
  Future<void> decline(String bookingId, {String? reason});
}
