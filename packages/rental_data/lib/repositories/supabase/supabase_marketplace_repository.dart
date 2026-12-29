import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../marketplace_repository.dart';
import 'supabase_helpers.dart';

class SupabaseMarketplaceRepository implements MarketplaceRepository {
  SupabaseMarketplaceRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<MarketplaceConfig> config() => guarded(
        () async => MarketplaceConfig.fromJson(
          asRow(await _client.rpc('get_marketplace_config')),
        ),
      );

  @override
  Future<MarketplaceAdminConfig> adminConfig() => guarded(
        () async => MarketplaceAdminConfig.fromJson(
          asRow(await _client.rpc('admin_get_marketplace_config')),
        ),
      );

  @override
  Future<MarketplaceConfig> setMode({
    required MarketplaceMode mode,
    required int expectedVersion,
    required String reason,
  }) =>
      guarded(
        () async => MarketplaceConfig.fromJson(
          asRow(
            await _client.rpc(
              'admin_set_marketplace_mode',
              params: {
                'p_mode': mode.wire,
                'p_expected_version': expectedVersion,
                'p_reason': reason,
              },
            ),
          ),
        ),
      );
}
