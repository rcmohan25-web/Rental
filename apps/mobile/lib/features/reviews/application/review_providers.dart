import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// The one place the mobile app picks its review repository.
final reviewRepositoryProvider = Provider<ReviewRepository>(
  (ref) => RentalBackend.reviews(),
);

/// May I still rate this booking, and both reviews once written.
final bookingReviewsProvider =
    FutureProvider.autoDispose.family<BookingReviews, String>(
  (ref, bookingId) =>
      ref.watch(reviewRepositoryProvider).bookingReviews(bookingId),
);

/// Average, count and the newest Borrower reviews of one item.
final itemReviewsProvider =
    FutureProvider.autoDispose.family<ItemReviews, String>(
  (ref, itemId) => ref.watch(reviewRepositoryProvider).itemReviews(itemId),
);
