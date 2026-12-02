import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin_settings_repository.dart';
import 'supabase_helpers.dart';

/// Reads the admin-only `app_settings` table and writes through `admin_update_setting`.
class SupabaseAdminSettingsRepository implements AdminSettingsRepository {
  SupabaseAdminSettingsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<Map<String, Object?>> getAll() => guarded(() async {
        final rows = await _client.from('app_settings').select('key, value');
        return {
          for (final row in rows)
            (asRow(row)['key'] as String): asRow(row)['value'],
        };
      });

  @override
  Future<void> update(String key, Object value) => guarded(() async {
        await _client.rpc(
          'admin_update_setting',
          params: {'p_key': key, 'p_value': value},
        );
      });
}
