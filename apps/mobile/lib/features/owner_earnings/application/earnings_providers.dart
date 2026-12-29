import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../owner_handover_return/application/handover_providers.dart';
import '../../../shared/paged.dart';

/// The Owner's earnings: settled rows and earnings on hold, newest first.
final earningsProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<EarningLine>, ListPage<EarningLine>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(ownerHandoverRepositoryProvider);
    return (after) => repo.earnings(after: after);
  }),
);

/// The sums over all earnings, not only the loaded ones.
final earningTotalsProvider = FutureProvider.autoDispose<EarningTotals>(
  (ref) => ref.watch(ownerHandoverRepositoryProvider).earningTotals(),
);
