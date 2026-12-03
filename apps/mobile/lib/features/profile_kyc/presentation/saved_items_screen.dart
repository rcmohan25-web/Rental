import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../../../shared/favourite_button.dart';
import '../../../shared/friendly_errors.dart';
import '../../../shared/safety_providers.dart';

/// Saved listings (the heart on an item). Paused or deleted listings drop out on their own.
/// Owner: Mohan (Build 0.7).
class SavedItemsScreen extends ConsumerWidget {
  const SavedItemsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(favouriteItemsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Saved listings')),
      body: items.when(
        loading: () => const LoadingView(message: 'Loading saved listings'),
        error: (e, _) => ErrorState(
          message: friendlyError(e),
          onRetry: () => ref.invalidate(favouriteItemsProvider),
        ),
        data: (list) => list.isEmpty
            ? EmptyState(
                title: 'Nothing saved yet',
                message: 'Tap the heart on an item to keep it here.',
                icon: Icons.favorite_border,
                action: SecondaryButton(
                  label: 'Go to Explore',
                  onPressed: () => context.go('/explore'),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final item = list[i];
                  return Stack(
                    children: [
                      ItemCard(
                        title: item.title,
                        pricePerDay: item.dailyPrice,
                        area: item.pickupArea,
                        imageUrl: item.coverPhoto,
                        onTap: () => context.push('/item-details/${item.id}'),
                      ),
                      Positioned(
                        top: 4,
                        right: 4,
                        child: Material(
                          color: Colors.white.withValues(alpha: 0.85),
                          shape: const CircleBorder(),
                          child: FavouriteButton(itemId: item.id),
                        ),
                      ),
                    ],
                  );
                },
              ),
      ),
    );
  }
}
