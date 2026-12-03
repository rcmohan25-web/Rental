import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// The newest audit entries, optionally for one action ('' for all). Invalidate to reload.
final adminAuditProvider = FutureProvider.autoDispose.family<AuditPage, String>(
  (ref, action) => ref
      .watch(adminAuditRepositoryProvider)
      .list(action: action.isEmpty ? null : action),
);
