import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

/// Build 1.5: the trust summary of another person (photo, ID badge, rating, completed rentals).
/// Owner: Mohan (shared/).
final trustRepositoryProvider = Provider<TrustRepository>(
  (ref) => RentalBackend.trust(),
);

final userTrustProvider = FutureProvider.autoDispose.family<UserTrust, String>(
  (ref, userId) => ref.watch(trustRepositoryProvider).trust(userId),
);

/// Text for a badge code from `get_user_trust`.
String badgeLabel(String code) => switch (code) {
      'id_verified' => 'ID verified',
      'phone_added' => 'Phone added',
      'experienced' => '5+ rentals',
      'top_rated' => 'Top rated',
      _ => code,
    };

IconData _badgeIcon(String code) => switch (code) {
      'id_verified' => Icons.verified_user_outlined,
      'phone_added' => Icons.phone_iphone,
      'experienced' => Icons.workspace_premium_outlined,
      'top_rated' => Icons.star_outline,
      _ => Icons.check_circle_outline,
    };

/// A round profile photo with the first letter as a fallback.
class UserAvatar extends StatelessWidget {
  const UserAvatar({
    required this.name,
    this.url,
    this.radius = 22,
    super.key,
  });

  final String name;
  final String? url;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final letter = name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase();
    final photo = url;
    return CircleAvatar(
      radius: radius,
      backgroundColor: BrandColors.navy,
      foregroundImage: photo == null ? null : NetworkImage(photo),
      child: Text(
        letter,
        style: const TextStyle(
          color: BrandColors.surface,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// One card with everything a person may know about the other party before deciding.
class TrustSummaryCard extends ConsumerWidget {
  const TrustSummaryCard({
    required this.userId,
    required this.fallbackName,
    required this.role,
    super.key,
  });

  final String userId;

  /// Shown while loading or when the summary cannot be read.
  final String fallbackName;

  /// "Renter" or "Borrower".
  final String role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trust = ref.watch(userTrustProvider(userId));
    final t = trust.value;
    final name = t?.firstName ?? fallbackName;
    final rating = t?.rating;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            UserAvatar(name: name, url: t?.avatarUrl),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$role $name',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (trust.isLoading)
                    const Text(
                      'Loading',
                      style: TextStyle(color: BrandColors.textMuted),
                    )
                  else if (t != null) ...[
                    Text(
                      [
                        if (rating != null)
                          '${rating.toStringAsFixed(1)} from ${t.ratingCount} '
                              '${t.ratingCount == 1 ? 'review' : 'reviews'}'
                        else
                          'No reviews yet',
                        '${t.completedRentals} completed',
                        if (t.memberSince != null) 'since ${t.memberSince}',
                      ].join(' · '),
                      style: const TextStyle(color: BrandColors.textMuted),
                    ),
                    if (t.badges.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final b in t.badges)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              avatar: Icon(_badgeIcon(b), size: 16),
                              label: Text(badgeLabel(b)),
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
