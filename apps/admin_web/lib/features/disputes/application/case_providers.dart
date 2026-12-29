import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// One case queue (handover, settle, disputes, closed). Invalidate to reload.
final adminCasesProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AdminCase>, ListPage<AdminCase>, CaseQueue>(
  (queue) => PagedNotifier((ref) {
    final repo = ref.watch(adminCaseRepositoryProvider);
    return (after) => repo.listCases(queue, after: after);
  }),
);

/// One case with fresh signed evidence URLs. Invalidate to reload.
final adminCaseDetailProvider =
    FutureProvider.autoDispose.family<AdminCaseDetail, String>(
  (ref, bookingId) => ref.watch(adminCaseRepositoryProvider).getCase(bookingId),
);

/// Reloads every queue and the case after a decision.
void refreshCases(WidgetRef ref, {String? bookingId}) {
  for (final q in CaseQueue.values) {
    ref.invalidate(adminCasesProvider(q));
  }
  if (bookingId != null) ref.invalidate(adminCaseDetailProvider(bookingId));
}

/// Plain words for a closed case decision.
String decisionLabel(String? decision) => switch (decision) {
      'no_deduction' => 'Closed without a deduction',
      'deduct' => 'Closed with a deduction from the deposit',
      _ => 'Settled with no issue',
    };
