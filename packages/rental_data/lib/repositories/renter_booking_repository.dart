import 'package:equatable/equatable.dart';

import '../models/models.dart';

/// One request or booking in the Renter's inbox. Only the Borrower's first name is here:
/// no phone number and no address (they unlock after payment verification).
class IncomingRequest extends Equatable {
  const IncomingRequest({
    required this.booking,
    required this.itemTitle,
    required this.borrowerFirstName,
  });

  /// Reads one element of the `list_renter_inbox` result.
  factory IncomingRequest.fromJson(Map<String, dynamic> json) =>
      IncomingRequest(
        booking: Booking.fromJson(
          Map<String, dynamic>.from(json['booking'] as Map),
        ),
        itemTitle: (json['item_title'] as String?) ?? 'Item',
        borrowerFirstName: (json['borrower_first_name'] as String?) ?? '',
      );

  final Booking booking;
  final String itemTitle;
  final String borrowerFirstName;

  @override
  List<Object?> get props => [booking, itemTitle, borrowerFirstName];
}

/// Renter-side booking calls (RPCs `list_renter_inbox` and `renter_decide_booking`).
abstract class RenterBookingRepository {
  /// Newest first.
  Future<List<IncomingRequest>> listIncoming();

  /// The renter terms version snapshotted on the booking.
  Future<TermsDocument> renterTerms(String bookingId);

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
