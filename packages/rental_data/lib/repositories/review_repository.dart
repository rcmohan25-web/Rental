import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// Who wrote a review: the Renter (about the Owner) or the Owner (about the Renter).
enum ReviewerRole {
  renter('borrower', 'Renter'),
  owner('renter', 'Owner');

  const ReviewerRole(this.wire, this.label);

  /// The stored value. `renter` is the old word for the Owner, so never show it: use [label].
  final String wire;

  /// Text shown in the UI.
  final String label;

  static ReviewerRole fromWire(String? value) =>
      value == 'renter' ? ReviewerRole.owner : ReviewerRole.renter;
}

double? _toDouble(Object? value) => value is num
    ? value.toDouble()
    : value is String
        ? double.tryParse(value)
        : null;

/// One review on a booking.
class ReviewView extends Equatable {
  const ReviewView({
    required this.rating,
    required this.createdAt,
    required this.reviewerRole,
    this.comment,
  });

  factory ReviewView.fromJson(Map<String, dynamic> json) => ReviewView(
        rating: (json['rating'] as num).toInt(),
        comment: json['comment'] as String?,
        createdAt: parseTimestamp(json['created_at']),
        reviewerRole: ReviewerRole.fromWire(json['reviewer_role'] as String?),
      );

  /// 1 to 5 stars.
  final int rating;
  final String? comment;
  final DateTime createdAt;
  final ReviewerRole reviewerRole;

  @override
  List<Object?> get props => [rating, comment, createdAt, reviewerRole];
}

/// `get_booking_reviews`: may the caller still review, and both reviews when written.
class BookingReviews extends Equatable {
  const BookingReviews({
    required this.bookingId,
    required this.canReview,
    this.mine,
    this.theirs,
  });

  factory BookingReviews.fromJson(Map<String, dynamic> json) => BookingReviews(
        bookingId: json['booking_id'] as String,
        canReview: json['can_review'] == true,
        mine: json['mine'] is Map
            ? ReviewView.fromJson(
                Map<String, dynamic>.from(json['mine'] as Map),
              )
            : null,
        theirs: json['theirs'] is Map
            ? ReviewView.fromJson(
                Map<String, dynamic>.from(json['theirs'] as Map),
              )
            : null,
      );

  final String bookingId;
  final bool canReview;
  final ReviewView? mine;
  final ReviewView? theirs;

  @override
  List<Object?> get props => [bookingId, canReview, mine, theirs];
}

/// One Renter review shown on an item (first name only).
class ItemReview extends Equatable {
  const ItemReview({
    required this.rating,
    required this.reviewerFirstName,
    required this.createdAt,
    this.comment,
  });

  factory ItemReview.fromJson(Map<String, dynamic> json) => ItemReview(
        rating: (json['rating'] as num).toInt(),
        comment: json['comment'] as String?,
        reviewerFirstName: switch (json['reviewer_first_name']) {
          // The database writes "Borrower" when the person has no name.
          null || 'Borrower' => 'Renter',
          final name => name as String,
        },
        createdAt: parseTimestamp(json['created_at']),
      );

  final int rating;
  final String? comment;
  final String reviewerFirstName;
  final DateTime createdAt;

  @override
  List<Object?> get props => [rating, comment, reviewerFirstName, createdAt];
}

/// Average (one decimal, null when there is no review yet) and count.
class RatingSummary extends Equatable {
  const RatingSummary({required this.count, this.average});

  factory RatingSummary.fromJson(Map<String, dynamic> json) => RatingSummary(
        average: _toDouble(json['average']),
        count: _toDouble(json['count'])?.round() ?? 0,
      );

  static const RatingSummary empty = RatingSummary(count: 0);

  final double? average;
  final int count;

  @override
  List<Object?> get props => [average, count];
}

/// `get_item_reviews`.
class ItemReviews extends Equatable {
  const ItemReviews({required this.summary, required this.reviews});

  factory ItemReviews.fromJson(Map<String, dynamic> json) => ItemReviews(
        summary: RatingSummary.fromJson(json),
        reviews: [
          for (final r in (json['reviews'] as List? ?? const []))
            ItemReview.fromJson(Map<String, dynamic>.from(r as Map)),
        ],
      );

  final RatingSummary summary;
  final List<ItemReview> reviews;

  @override
  List<Object?> get props => [summary, reviews];
}

/// Ratings and reviews after a completed booking (RPCs `submit_review`, `get_booking_reviews`,
/// `get_item_reviews`, `get_user_rating`).
abstract class ReviewRepository {
  Future<BookingReviews> bookingReviews(String bookingId);

  /// [rating] 1 to 5; [comment] optional, at most 500 characters. Errors: INVALID_STATE (not
  /// completed), ALREADY_REVIEWED, NOT_ALLOWED, INVALID_VALUE.
  Future<void> submit({
    required String bookingId,
    required int rating,
    String? comment,
  });

  Future<ItemReviews> itemReviews(String itemId);

  Future<RatingSummary> userRating(String userId);
}
