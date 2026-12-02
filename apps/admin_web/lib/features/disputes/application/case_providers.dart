import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// One case queue (handover, settle, disputes, closed). Invalidate to reload.
final adminCasesProvider =
    FutureProvider.autoDispose.family<List<AdminCase>, CaseQueue>(
  (ref, queue) => ref.watch(adminCaseRepositoryProvider).listCases(queue),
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
