import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../application/review_providers.dart';
import 'stars.dart';

/// On a completed booking: "Rate the Owner" (or Renter) while not rated yet, otherwise the
/// rating given. Hidden while loading or on error (rating is optional). Used by the Renter booking
/// screen and the Owner earnings list.
class ReviewPromptCard extends ConsumerWidget {
  const ReviewPromptCard({
    required this.bookingId,
    required this.otherPartyLabel,
    super.key,
  });

  final String bookingId;

  /// "Owner" or "Renter".
  final String otherPartyLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(bookingReviewsProvider(bookingId));
    return reviews.maybeWhen(
      data: (r) {
        if (!r.canReview && r.mine == null) return const SizedBox.shrink();
        final mine = r.mine;
        return Card(
          child: ListTile(
            leading: const Icon(Icons.star_outline, color: BrandColors.warning),
            title: Text(
              mine == null
                  ? 'Rate the $otherPartyLabel'
                  : 'You rated the $otherPartyLabel',
            ),
            subtitle: mine == null
                ? const Text('Optional. Helps other people choose.')
                : StarsView(rating: mine.rating.toDouble()),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.push('/reviews/$bookingId'),
          ),
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}

/// Item details: average rating, count and the newest Renter reviews (first names only).
class ItemRatingSection extends ConsumerWidget {
  const ItemRatingSection({required this.itemId, super.key});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reviews = ref.watch(itemReviewsProvider(itemId));
    return reviews.maybeWhen(
      data: (r) {
        final textTheme = Theme.of(context).textTheme;
        if (r.summary.count == 0) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'No ratings yet for this item.',
              style: TextStyle(color: BrandColors.textMuted),
            ),
          );
        }
        final average = r.summary.average ?? 0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Ratings', style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Row(
              children: [
                StarsView(rating: average),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${average.toStringAsFixed(1)} of 5 '
                    '(${r.summary.count} rating${r.summary.count == 1 ? '' : 's'})',
                  ),
                ),
              ],
            ),
            if (r.summary.count > 3)
              const Text(
                'The newest 3 are shown.',
                style: TextStyle(color: BrandColors.textMuted, fontSize: 13),
              ),
            for (final review in r.reviews.take(3))
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        StarsView(rating: review.rating.toDouble(), size: 14),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${review.reviewerFirstName}, '
                            '${Formatters.date(review.createdAt.toLocal())}',
                            style: const TextStyle(
                              color: BrandColors.textMuted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (review.comment != null) Text(review.comment!),
                  ],
                ),
              ),
          ],
        );
      },
      orElse: () => const SizedBox.shrink(),
    );
  }
}
