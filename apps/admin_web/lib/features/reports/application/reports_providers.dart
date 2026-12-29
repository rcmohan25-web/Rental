import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Reports with one status; null means every report. Invalidate to reload.
final adminReportsProvider = AsyncNotifierProvider.autoDispose.family<
    PagedNotifier<AdminReportRow>, ListPage<AdminReportRow>, ReportStatus?>(
  (status) => PagedNotifier((ref) {
    final repo = ref.watch(adminReportRepositoryProvider);
    return (after) => repo.list(status: status, after: after);
  }),
);
