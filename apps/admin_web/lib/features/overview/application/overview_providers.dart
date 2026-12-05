import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Counts and job status for the overview. Invalidate to reload.
final adminOverviewProvider = FutureProvider.autoDispose<AdminOverview>(
  (ref) => ref.watch(adminOverviewRepositoryProvider).overview(),
);

/// Build 1.2: is push and e-mail sending set up, and how did it go today.
final adminDeliveryStatusProvider =
    FutureProvider.autoDispose<AdminDeliveryStatus>(
  (ref) => RentalBackend.push().adminDeliveryStatus(),
);
