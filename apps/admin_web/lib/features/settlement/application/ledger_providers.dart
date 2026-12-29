import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Ledger rows with one status: what is due longest first, the last payment first.
final adminLedgerProvider = AsyncNotifierProvider.autoDispose.family<
    PagedNotifier<AdminLedgerRow>, ListPage<AdminLedgerRow>, LedgerStatus>(
  (status) => PagedNotifier((ref) {
    final repo = ref.watch(adminLedgerRepositoryProvider);
    return (after) => repo.listLedger(
          status: status,
          newestFirst: status == LedgerStatus.paid,
          after: after,
        );
  }),
);

/// The sums over every row with one status, not only the loaded ones.
final adminLedgerTotalsProvider =
    FutureProvider.autoDispose.family<LedgerTotals, LedgerStatus>(
  (ref, status) => ref.watch(adminLedgerRepositoryProvider).totals(status),
);

/// Reloads the rows and the sums after a settlement or a payout.
void refreshLedger(WidgetRef ref) {
  ref
    ..invalidate(adminLedgerProvider)
    ..invalidate(adminLedgerTotalsProvider);
}

/// The views of the Settlement and ledger screen.
enum SettlementTab {
  ready('Ready to settle'),
  due('Payouts and refunds due'),
  paid('Paid'),
  closed('Closed bookings');

  const SettlementTab(this.label);
  final String label;
}
