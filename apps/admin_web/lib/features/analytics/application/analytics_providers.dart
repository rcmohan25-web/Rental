import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Analytics for the last [days] days (7 to 365). Invalidate to reload.
final adminAnalyticsProvider =
    FutureProvider.autoDispose.family<AnalyticsReport, int>(
  (ref, days) =>
      ref.watch(adminAnalyticsRepositoryProvider).analytics(days: days),
);
