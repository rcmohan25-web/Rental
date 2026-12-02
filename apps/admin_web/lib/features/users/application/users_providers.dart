import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';

/// Accounts matching a search text ('' for all), newest first. Invalidate to reload.
final adminUsersProvider =
    FutureProvider.autoDispose.family<List<AdminUserRow>, String>(
  (ref, search) => ref
      .watch(adminUserRepositoryProvider)
      .listUsers(search: search.isEmpty ? null : search),
);
