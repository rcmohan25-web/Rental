import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// IDs waiting for an admin, oldest first. Invalidate to reload (this also
/// fetches fresh signed photo URLs).
final pendingKycProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<PendingKyc>, ListPage<PendingKyc>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(adminKycRepositoryProvider);
    return (after) => repo.listPending(after: after);
  }),
);
