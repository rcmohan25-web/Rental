import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Every group and the published listings that match. Invalidate to reload.
final adminProhibitedItemsProvider =
    FutureProvider.autoDispose<ProhibitedItems>(
  (ref) => ref.watch(adminProhibitedItemsRepositoryProvider).adminList(),
);
