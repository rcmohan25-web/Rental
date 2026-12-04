import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// The go-live checklist (`admin_release_status`). Invalidate to reload.
final releaseStatusProvider = FutureProvider.autoDispose<ReleaseStatus>(
  (ref) => ref.watch(adminReleaseRepositoryProvider).status(),
);
