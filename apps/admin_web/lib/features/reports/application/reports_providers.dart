import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Reports with one status; null means every report. Invalidate to reload.
final adminReportsProvider =
    FutureProvider.autoDispose.family<List<AdminReportRow>, ReportStatus?>(
  (ref, status) =>
      ref.watch(adminReportRepositoryProvider).list(status: status),
);
