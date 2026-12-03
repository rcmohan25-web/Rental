import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// Phase 4 repositories shared by several features. Owner: Mohan (Build 0.7).
final reportRepositoryProvider = Provider<ReportRepository>(
  (ref) => RentalBackend.reports(),
);

final favouriteRepositoryProvider = Provider<FavouriteRepository>(
  (ref) => RentalBackend.favourites(),
);

/// Ids of the saved listings. Invalidate after a toggle.
final favouriteIdsProvider = FutureProvider.autoDispose<Set<String>>(
  (ref) => ref.watch(favouriteRepositoryProvider).myFavouriteIds(),
);

/// The saved listings that are still available.
final favouriteItemsProvider = FutureProvider.autoDispose<List<Item>>(
  (ref) => ref.watch(favouriteRepositoryProvider).myFavourites(),
);
