import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Open complaints (nearest deadline first) or closed ones. Invalidate to
/// reload.
final adminComplaintsProvider =
    FutureProvider.autoDispose.family<List<AdminComplaint>, bool>(
  (ref, open) => ref.watch(adminComplaintRepositoryProvider).list(open: open),
);
