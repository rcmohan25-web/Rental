import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_user_repository.dart';
import 'supabase_helpers.dart';

/// Users screen through `admin_list_users` and `admin_set_user_status`.
class SupabaseAdminUserRepository implements AdminUserRepository {
  SupabaseAdminUserRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminUserRow>> listUsers({
    String? search,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_users',
          params: {
            'p_search': search,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminUserRow.fromJson);
      });

  @override
  Future<void> setStatus({
    required String userId,
    required AccountStatus status,
    required String reason,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_set_user_status',
          params: {
            'p_user_id': userId,
            'p_status': status.wire,
            'p_reason': reason,
          },
        );
      });
}
