import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Payments waiting for an admin, oldest first. Invalidate to reload (this also
/// fetches fresh signed proof URLs).
final pendingPaymentsProvider =
    FutureProvider.autoDispose<List<PendingPayment>>(
  (ref) => ref.watch(adminPaymentRepositoryProvider).listPending(),
);
