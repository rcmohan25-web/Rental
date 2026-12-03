import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_user_repository.dart';
import 'supabase_helpers.dart';

/// Users screen through `admin_list_users` and `admin_set_user_status`.
class SupabaseAdminUserRepository implements AdminUserRepository {
  SupabaseAdminUserRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AdminUserRow>> listUsers({String? search}) => guarded(() async {
        final result = await _client.rpc(
          'admin_list_users',
          params: {'p_search': search},
        );
        return [
          for (final row in (result as List)) AdminUserRow.fromJson(asRow(row)),
        ];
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
