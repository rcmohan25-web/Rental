import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_ledger_repository.dart';
import 'supabase_helpers.dart';

/// Ledger screen through `admin_list_ledger` and `admin_mark_ledger_paid`.
class SupabaseAdminLedgerRepository implements AdminLedgerRepository {
  SupabaseAdminLedgerRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AdminLedgerRow>> listLedger({LedgerStatus? status}) =>
      guarded(() async {
        final result = await _client.rpc(
          'admin_list_ledger',
          params: {'p_status': status?.wire},
        );
        return [
          for (final row in (result as List))
            AdminLedgerRow.fromJson(asRow(row)),
        ];
      });

  @override
  Future<void> markPaid({
    required String entryId,
    required String reference,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_mark_ledger_paid',
          params: {'p_ledger_entry_id': entryId, 'p_reference': reference},
        );
      });
}
