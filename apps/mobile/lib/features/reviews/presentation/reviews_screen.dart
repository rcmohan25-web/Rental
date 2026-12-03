import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/friendly_errors.dart';
import '../application/review_providers.dart';
import 'widgets/stars.dart';

/// Rate the other person of a completed booking (1 to 5 stars, optional comment), then see both
/// ratings. One rating per person and booking; it cannot be changed. Owner: Smaran (built by Mohan in
/// Build 0.7).
class ReviewsScreen extends ConsumerStatefulWidget {
  const ReviewsScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<ReviewsScreen> createState() => _ReviewsScreenState();
}

class _ReviewsScreenState extends ConsumerState<ReviewsScreen> {
  final TextEditingController _comment = TextEditingController();
  int _rating = 0;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_rating == 0) {
      setState(() => _error = 'Choose 1 to 5 stars.');
      return;
    }
    if (_comment.text.trim().length > 500) {
      setState(() => _error = 'Please keep the comment under 500 characters.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref.read(reviewRepositoryProvider).submit(
            bookingId: widget.bookingId,
            rating: _rating,
            comment: _comment.text,
          );
      ref.invalidate(bookingReviewsProvider(widget.bookingId));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Thank you!')));
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = friendlyError(
            e,
            overrides: const {
              'INVALID_STATE':
                  'You can rate only after Sapati completes the booking.',
            },
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final reviews = ref.watch(bookingReviewsProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Rating')),
      body: reviews.when(
        loading: () => const LoadingView(message: 'Loading'),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () =>
              ref.invalidate(bookingReviewsProvider(widget.bookingId)),
        ),
        data: (r) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (r.mine != null)
              _ReviewCard(title: 'Your rating', review: r.mine!)
            else if (r.canReview)
              _form(context)
            else
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'You can rate the other person once Sapati completes '
                    'this booking.',
                  ),
                ),
              ),
            const SizedBox(height: 12),
            if (r.theirs != null)
              _ReviewCard(title: 'Their rating of you', review: r.theirs!)
            else
              const Text(
                'The other person has not rated you yet.',
                style: TextStyle(color: BrandColors.textMuted),
              ),
            const SizedBox(height: 16),
            const Text(
              HonestyTexts.reviewsHonest,
              style: TextStyle(fontSize: 12, color: BrandColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _form(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How did it go?',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            StarsInput(
              value: _rating,
              onChanged: (v) => setState(() {
                _rating = v;
                _error = null;
              }),
            ),
            const SizedBox(height: 8),
            AppTextField(
              label: 'Comment (optional)',
              controller: _comment,
              maxLines: 3,
              hintText: 'At most 500 characters',
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: BrandColors.danger)),
            ],
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Send rating',
              loading: _sending,
              onPressed: _send,
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.title, required this.review});

  final String title;
  final ReviewView review;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Row(
              children: [
                StarsView(rating: review.rating.toDouble()),
                const SizedBox(width: 8),
                Text('${review.rating} of 5'),
              ],
            ),
            if (review.comment != null) ...[
              const SizedBox(height: 6),
              Text(review.comment!),
            ],
            const SizedBox(height: 4),
            Text(
              Formatters.date(review.createdAt.toLocal()),
              style: const TextStyle(color: BrandColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}
