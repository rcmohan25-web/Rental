import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../shell/application/admin_providers.dart';
import '../../shell/application/paged.dart';

/// Accounts matching a search text ('' for all), newest first. Invalidate to reload.
final adminUsersProvider = AsyncNotifierProvider.autoDispose
    .family<PagedNotifier<AdminUserRow>, ListPage<AdminUserRow>, String>(
  (search) => PagedNotifier((ref) {
    final repo = ref.watch(adminUserRepositoryProvider);
    return (after) =>
        repo.listUsers(search: search.isEmpty ? null : search, after: after);
  }),
);
