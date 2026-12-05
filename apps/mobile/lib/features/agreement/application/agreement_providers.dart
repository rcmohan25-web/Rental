import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.7: the rental agreement. The one place this feature picks its repository. Owner: Mohan.
final agreementRepositoryProvider = Provider<AgreementRepository>(
  (ref) => RentalBackend.agreement(),
);

/// The frozen agreement of one booking (AGREEMENT_NOT_READY before the payment is verified).
final agreementProvider =
    FutureProvider.autoDispose.family<RentalAgreement, String>(
  (ref, bookingId) =>
      ref.watch(agreementRepositoryProvider).agreement(bookingId),
);

/// Statuses from which the agreement exists (same rule as the database).
bool agreementAvailable(BookingStatus status) => switch (status) {
      BookingStatus.paymentVerified ||
      BookingStatus.handedOver ||
      BookingStatus.returned ||
      BookingStatus.completed ||
      BookingStatus.disputed =>
        true,
      _ => false,
    };
