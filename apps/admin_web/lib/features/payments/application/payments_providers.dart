import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Payments waiting for an admin, oldest first. Invalidate to reload (this also
/// fetches fresh signed proof URLs).
final pendingPaymentsProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<PendingPayment>, ListPage<PendingPayment>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(adminPaymentRepositoryProvider);
    return (after) => repo.listPending(after: after);
  }),
);
