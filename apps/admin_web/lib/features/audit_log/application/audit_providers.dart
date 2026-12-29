import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Audit entries, newest first, optionally for one action ('' for all). Invalidate to reload.
final adminAuditProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AuditEntry>, ListPage<AuditEntry>, String>(
  (action) => PagedNotifier((ref) {
    final repo = ref.watch(adminAuditRepositoryProvider);
    return (after) async {
      final page = await repo.list(
        action: action.isEmpty ? null : action,
        limit: ListPage.size + 1,
        beforeId: after == null ? null : int.parse(after),
      );
      final more = page.entries.length > ListPage.size;
      final entries = page.entries.take(ListPage.size).toList();
      return ListPage(entries, next: more ? '${entries.last.id}' : null);
    };
  }),
);

/// Every action name in the log, for the filter.
final adminAuditActionsProvider = FutureProvider.autoDispose<List<String>>(
  (ref) async =>
      (await ref.watch(adminAuditRepositoryProvider).list(limit: 1)).actions,
);
