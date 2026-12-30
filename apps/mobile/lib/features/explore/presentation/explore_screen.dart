import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/marketplace_mode.dart';
import '../../../shared/messages_button.dart';
import '../../../shared/notification_bell.dart';
import '../application/explore_controller.dart';
import 'filter_sheet.dart';

/// Renter home: search, category chips, filters and the paginated list.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final ScrollController _scroll = ScrollController();
  late final TextEditingController _search = TextEditingController(
    text: ref.read(exploreControllerProvider).query.search,
  );

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scroll.position.extentAfter < 300) {
      ref.read(exploreControllerProvider.notifier).loadMore();
    }
  }

  Future<void> _openFilters(ItemQuery query) async {
    final choice = await showFilterSheet(context, query);
    if (choice == null || !mounted) return;
    ref.read(exploreControllerProvider.notifier).applyFilters(
          area: choice.area,
          minPrice: choice.minPrice,
          maxPrice: choice.maxPrice,
          sort: choice.sort,
        );
  }

  /// Empties the field as well: a word that is still shown but no longer searched for would mislead.
  void _clear({required bool everything}) {
    _search.clear();
    final controller = ref.read(exploreControllerProvider.notifier);
    everything ? controller.clearAll() : controller.setSearch('', now: true);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(exploreControllerProvider);
    final controller = ref.read(exploreControllerProvider.notifier);

    // Navy gradient header with the search inside (approved mockups).
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: GradientHeader(
                title: 'Explore',
                subtitle: 'Borrow from people near you',
                trailing: const IconTheme(
                  data: IconThemeData(color: Colors.white),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [MessagesButton(), NotificationBell()],
                  ),
                ),
                bottom: Row(
                  children: [
                    Expanded(
                      child: ValueListenableBuilder(
                        valueListenable: _search,
                        builder: (context, text, _) => TextField(
                          controller: _search,
                          onChanged: controller.setSearch,
                          onSubmitted: (v) => controller.setSearch(
                            v,
                            now: true,
                          ),
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search items',
                            prefixIcon: const Icon(Icons.search),
                            suffixIcon: text.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    icon: const Icon(Icons.close),
                                    onPressed: () => _clear(everything: false),
                                  ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Badge(
                      isLabelVisible: state.query.activeFilterCount > 0,
                      label: Text('${state.query.activeFilterCount}'),
                      child: IconButton.filled(
                        tooltip: 'Filters',
                        style: IconButton.styleFrom(
                          backgroundColor: BrandColors.pinkStrong,
                          foregroundColor: Colors.white,
                          minimumSize: const Size(52, 52),
                        ),
                        icon: const Icon(Icons.tune),
                        onPressed: () => _openFilters(state.query),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // As high as the chips, so that large text is not cut off.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  for (final category in [null, ...kItemCategories])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(category ?? 'All'),
                        selected: state.query.category == category,
                        onSelected: (_) => controller.setCategory(category),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: _buildBody(state, controller)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(ExploreState state, ExploreController controller) {
    if (state.status == ExploreStatus.loading && state.items.isEmpty) {
      return const LoadingView(message: 'Loading items');
    }
    if (state.status == ExploreStatus.error && state.items.isEmpty) {
      return ErrorState(
        message: state.errorMessage ?? 'Something went wrong.',
        onRetry: controller.retry,
      );
    }
    if (state.items.isEmpty) {
      final search = state.query.search;
      final category = search == null ? null : categoryFor(search);
      final suggest = category != null && category != state.query.category;
      return EmptyState(
        title: 'No items found',
        message: [
          if (search != null) 'No title has "$search" in it.',
          if (suggest)
            'There is a category for it.'
          else
            'Try another word or fewer filters.',
        ].join(' '),
        icon: Icons.search_off,
        action: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (suggest) ...[
              PrimaryButton(
                label: 'Show $category',
                onPressed: () {
                  _search.clear();
                  controller.showCategory(category);
                },
              ),
              const SizedBox(height: 8),
            ],
            SecondaryButton(
              label: 'Clear search and filters',
              onPressed: () => _clear(everything: true),
            ),
          ],
        ),
      );
    }

    final showFooter = state.status == ExploreStatus.loadingMore ||
        state.status == ExploreStatus.error;
    return RefreshIndicator(
      onRefresh: () {
        ref.invalidate(marketplaceModeProvider);
        return controller.refresh();
      },
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: state.items.length + (showFooter ? 1 : 0),
        itemBuilder: (context, index) {
          if (index == state.items.length) {
            return _Footer(state: state, onRetry: controller.loadMore);
          }
          final item = state.items[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ItemCard(
              title: item.title,
              pricePerDay: item.dailyPrice,
              area: item.pickupArea,
              imageUrl: item.coverPhoto,
              onTap: () => context.push('/item-details/${item.id}'),
            ),
          );
        },
      ),
    );
  }
}

/// Bottom of the list: a spinner while loading more, or a retry after an error.
class _Footer extends StatelessWidget {
  const _Footer({required this.state, required this.onRetry});

  final ExploreState state;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    if (state.status == ExploreStatus.error) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: SecondaryButton(
          label: 'Could not load more. Tap to retry',
          onPressed: onRetry,
        ),
      );
    }
    return const InlineLoading(label: 'Loading more');
  }
}
