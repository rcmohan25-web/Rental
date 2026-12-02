import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Ledger rows with one status (null: all). Invalidate to reload.
final adminLedgerProvider =
    FutureProvider.autoDispose.family<List<AdminLedgerRow>, LedgerStatus?>(
  (ref, status) =>
      ref.watch(adminLedgerRepositoryProvider).listLedger(status: status),
);

/// The views of the Settlement and ledger screen.
enum SettlementTab {
  ready('Ready to settle'),
  due('Payouts and refunds due'),
  paid('Paid'),
  closed('Closed bookings');

  const SettlementTab(this.label);
  final String label;
}
