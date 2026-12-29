import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show AppException;
import 'package:rental_data/rental_data.dart';

final marketplaceRepositoryProvider = Provider<MarketplaceRepository>(
  (ref) => RentalBackend.marketplace(),
);

/// The active mode for the tab screens. It only decides what is shown: the server checks again.
final marketplaceModeProvider = FutureProvider<MarketplaceConfig>(
  (ref) => ref.watch(marketplaceRepositoryProvider).config(),
);

/// The active mode for one listing page, read again each time the page opens. No silent retries: the page
/// shows the failure with a "Try again" button, and offers nothing until the mode is known.
final listingModeProvider =
    FutureProvider.autoDispose.family<MarketplaceConfig, String>(
  (ref, itemId) => ref.watch(marketplaceRepositoryProvider).config(),
  retry: (_, __) => null,
);

/// True for the answer of the server to an action of the mode that is no longer active.
bool isModeNotActive(Object error) =>
    error is AppException && error.code == 'MODE_NOT_ACTIVE';
