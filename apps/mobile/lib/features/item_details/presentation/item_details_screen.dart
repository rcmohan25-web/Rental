import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/back_to_explore.dart';
import '../../../shared/favourite_button.dart';
import '../../../shared/marketplace_mode.dart';
import '../../../shared/report_dialog.dart';
import '../../../shared/trust_summary.dart';
import '../../reviews/presentation/widgets/review_widgets.dart';
import '../application/item_details_provider.dart';
import 'widgets/contact_owner_section.dart';
import 'widgets/photo_carousel.dart';
import 'widgets/rental_request_section.dart';

/// One item: photos, price, trust and ratings, then what the active marketplace mode offers: a rental
/// request (Managed Rental) or "Contact Owner" (Peer-to-Peer). Nothing is offered until the mode is known.
class ItemDetailsScreen extends ConsumerStatefulWidget {
  const ItemDetailsScreen({this.itemId, super.key});

  /// Null when opened from the skeleton list without an item.
  final String? itemId;

  @override
  ConsumerState<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends ConsumerState<ItemDetailsScreen> {
  bool _modeChanged = false;

  /// The server refused because an admin switched the mode while this page was open.
  void _onModeChanged(String itemId) {
    ref
      ..invalidate(listingModeProvider(itemId))
      ..invalidate(marketplaceModeProvider);
    setState(() => _modeChanged = true);
  }

  @override
  Widget build(BuildContext context) {
    final itemId = widget.itemId;
    if (itemId == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Item details')),
        body: EmptyState(
          title: 'No item selected',
          message: 'Choose an item from Explore.',
          icon: Icons.search,
          action: SecondaryButton(
            label: 'Go to Explore',
            onPressed: () => context.go('/explore'),
          ),
        ),
      );
    }

    final details = ref.watch(itemDetailsProvider(itemId));
    final loaded = details.value?.item;
    return BackToExplore(
      child: Scaffold(
        appBar: AppBar(
          leading: backToExploreButton(context),
          title: const Text('Item details'),
          // Save the listing, report it or its Owner.
          actions: loaded == null
              ? null
              : [
                  FavouriteButton(itemId: loaded.id),
                  PopupMenuButton<String>(
                    tooltip: 'More',
                    onSelected: (choice) => showReportDialog(
                      context,
                      ref,
                      itemId: choice == 'item' ? loaded.id : null,
                      userId: choice == 'owner' ? loaded.ownerId : null,
                      targetName: loaded.ownerFirstName ?? 'the Owner',
                      peerToPeer: ref
                              .read(listingModeProvider(loaded.id))
                              .value
                              ?.mode ==
                          MarketplaceMode.peerToPeer,
                    ),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'item',
                        child: Text('Report this listing'),
                      ),
                      PopupMenuItem(
                        value: 'owner',
                        child: Text('Report the Owner'),
                      ),
                    ],
                  ),
                ],
        ),
        body: details.when(
          loading: () => const LoadingView(message: 'Loading item'),
          error: (error, stack) => ErrorState(
            onRetry: () => ref.invalidate(itemDetailsProvider(itemId)),
          ),
          data: (data) {
            final item = data.item;
            final settings = data.settings;
            if (item == null || settings == null) {
              return ErrorState(
                message: data.errorMessage ?? 'This item is not available.',
                onRetry: () => ref.invalidate(itemDetailsProvider(itemId)),
              );
            }
            return _buildItem(context, item, data, settings);
          },
        ),
      ),
    );
  }

  Widget _buildItem(
    BuildContext context,
    Item item,
    ItemDetailsData data,
    AppSettings settings,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final modeState = ref.watch(listingModeProvider(item.id));
    // While it is read again the old answer does not count.
    final mode = modeState.isLoading ? null : modeState.value?.mode;
    final managed = mode == MarketplaceMode.managedRental;

    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        PhotoCarousel(photoUrls: item.photoUrls),
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.title, style: textTheme.titleLarge),
              const SizedBox(height: 4),
              if (mode == MarketplaceMode.peerToPeer)
                const Text(
                  'Asking price per day',
                  style: TextStyle(color: BrandColors.textMuted),
                ),
              Text(
                mode == MarketplaceMode.peerToPeer
                    ? Formatters.npr(item.dailyPrice)
                    : '${Formatters.npr(item.dailyPrice)} / day',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: BrandColors.navy,
                ),
              ),
              if (managed) ...[
                const SizedBox(height: 2),
                Text(
                  'Refundable deposit: ${Formatters.npr(
                    Money.deposit(
                      item.declaredValue,
                      settings.depositRateBps,
                      minDepositAmount: settings.minDepositAmount ?? 0,
                    ),
                  )}',
                  style: const TextStyle(color: BrandColors.textMuted),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  Chip(label: Text(item.pickupArea)),
                  // Delivery by the Owner and instant booking belong to a request.
                  if (managed)
                    Chip(
                      avatar:
                          const Icon(Icons.local_shipping_outlined, size: 18),
                      label: Text(
                        item.deliveryFee == 0
                            ? 'Free delivery'
                            : 'Delivery ${Formatters.npr(item.deliveryFee)}',
                      ),
                    ),
                  if (managed && item.autoAccept)
                    const Chip(
                      avatar: Icon(Icons.bolt, size: 18),
                      label: Text('Instant booking'),
                    ),
                  Chip(label: Text(item.category)),
                  Chip(label: Text('Condition: ${item.condition}')),
                ],
              ),
              const SizedBox(height: 16),
              Text('About this item', style: textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(item.description),
              if (item.rules != null) ...[
                const SizedBox(height: 16),
                Text('Rules', style: textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(item.rules!),
              ],
              const SizedBox(height: 16),
              // Photo, ID badge, rating and completed rentals of the Owner.
              TrustSummaryCard(
                userId: item.ownerId,
                fallbackName: item.ownerFirstName ?? 'Owner',
                role: 'Owner',
              ),
              if (managed) ...[
                const SizedBox(height: 8),
                Text(
                  item.autoAccept
                      ? '${HonestyTexts.instantBooking} '
                          '${HonestyTexts.deliveryByOwner}'
                      : HonestyTexts.deliveryByOwner,
                  style: const TextStyle(
                    color: BrandColors.textMuted,
                    fontSize: 13,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ItemRatingSection(itemId: item.id),
              const SizedBox(height: 20),
              if (_modeChanged && !modeState.isLoading) ...[
                const _ModeChangedCard(),
                const SizedBox(height: 16),
              ],
              if (modeState.isLoading)
                const LoadingView(message: 'Checking how renting works')
              else
                switch (mode) {
                  MarketplaceMode.managedRental => RentalRequestSection(
                      item: item,
                      blockedDates: data.blockedDates,
                      settings: settings,
                      onModeChanged: () => _onModeChanged(item.id),
                    ),
                  MarketplaceMode.peerToPeer => ContactOwnerSection(item: item),
                  null => ErrorState(
                      message: 'We could not check how renting works right '
                          'now, so you cannot ask for this item yet.',
                      onRetry: () =>
                          ref.invalidate(listingModeProvider(item.id)),
                    ),
                },
            ],
          ),
        ),
      ],
    );
  }
}

class _ModeChangedCard extends StatelessWidget {
  const _ModeChangedCard();

  @override
  Widget build(BuildContext context) => const Card(
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Sapati changed how renting works while this page was open. Your '
            'request was not sent and nothing was charged. The page now shows '
            'what is possible.',
          ),
        ),
      );
}
