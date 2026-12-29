import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Open complaints (nearest deadline first) or closed ones. Invalidate to
/// reload.
final adminComplaintsProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AdminComplaint>, ListPage<AdminComplaint>, bool>(
  (open) => PagedNotifier((ref) {
    final repo = ref.watch(adminComplaintRepositoryProvider);
    return (after) => repo.list(open: open, after: after);
  }),
);
