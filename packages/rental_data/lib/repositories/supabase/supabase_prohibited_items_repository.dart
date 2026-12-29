import 'package:supabase_flutter/supabase_flutter.dart';

import '../prohibited_items_repository.dart';
import 'supabase_helpers.dart';

class SupabaseProhibitedItemsRepository implements ProhibitedItemsRepository {
  SupabaseProhibitedItemsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ProhibitedItems> list() => guarded(
        () async => ProhibitedItems.fromJson(
          asRow(await _client.rpc('get_prohibited_items')),
        ),
      );

  @override
  Future<ProhibitedItems> adminList() => guarded(
        () async => ProhibitedItems.fromJson(
          asRow(await _client.rpc('admin_list_prohibited_items')),
        ),
      );

  @override
  Future<ProhibitedItem> save(ProhibitedItem item) => guarded(
        () async => ProhibitedItem.fromJson(
          asRow(
            await _client.rpc(
              'admin_save_prohibited_item',
              params: {
                'p_id': item.id,
                'p_name': item.name,
                'p_examples': item.examples,
                'p_words': item.words,
                'p_allowed': item.allowed,
                'p_active': item.active,
              },
            ),
          ),
        ),
      );
}
