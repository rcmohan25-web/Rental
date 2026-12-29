import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/listing_error_messages.dart';
import '../application/listing_providers.dart';

/// What cannot be listed on Rental.
class ProhibitedItemsScreen extends ConsumerWidget {
  const ProhibitedItemsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(prohibitedItemsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('What you cannot list')),
      body: list.when(
        loading: () => const LoadingView(message: 'Loading the list'),
        error: (e, _) => ErrorState(
          message: friendlyListingError(e),
          onRetry: () => ref.invalidate(prohibitedItemsProvider),
        ),
        data: (data) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(HonestyTexts.prohibitedItemsCheck),
            const SizedBox(height: 12),
            for (final item in data.items) ...[
              Card(
                child: ListTile(
                  leading: const Icon(Icons.block, color: BrandColors.danger),
                  title: Text(item.name),
                  subtitle: item.examples.isEmpty ? null : Text(item.examples),
                ),
              ),
              const SizedBox(height: 8),
            ],
            if (!data.approved) ...[
              const SizedBox(height: 8),
              const Text(
                HonestyTexts.prohibitedItemsDraft,
                style: TextStyle(color: BrandColors.textMuted),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
