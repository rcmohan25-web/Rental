import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import 'package:rental_core/rental_core.dart' show AppException, ListPage;

import '../admin_ledger_repository.dart';
import '../image_upload.dart';
import 'supabase_helpers.dart';

/// Ledger screen through `admin_list_ledger` and `admin_mark_ledger_paid`.
class SupabaseAdminLedgerRepository implements AdminLedgerRepository {
  SupabaseAdminLedgerRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminLedgerRow>> listLedger({
    LedgerStatus? status,
    bool newestFirst = false,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_ledger',
          params: {
            'p_status': status?.wire,
            'p_newest': newestFirst,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminLedgerRow.fromJson);
      });

  @override
  Future<LedgerTotals> totals(LedgerStatus status) => guarded(() async {
        final result = await _client.rpc(
          'admin_ledger_totals',
          params: {'p_status': status.wire},
        );
        return LedgerTotals.fromJson(asRow(result));
      });

  @override
  Future<void> markPaid({
    required String entryId,
    required String reference,
    ImageUpload? proof,
  }) =>
      guarded(() async {
        String? proofPath;
        if (proof != null) {
          final adminId = _client.auth.currentUser?.id;
          if (adminId == null) {
            throw const AppException(
              'Please sign in to continue.',
              code: 'NOT_AUTHENTICATED',
            );
          }
          // admin_mark_ledger_paid accepts only the admin's own payouts folder.
          proofPath = '$adminId/payouts/${randomId()}.${extensionFor(proof)}';
          await _client.storage.from('payment-proof').uploadBinary(
                proofPath,
                proof.bytes,
                fileOptions: FileOptions(contentType: proof.contentType),
              );
        }
        await _client.rpc(
          'admin_mark_ledger_paid',
          params: {
            'p_ledger_entry_id': entryId,
            'p_reference': reference,
            'p_proof_path': proofPath,
          },
        );
      });
}
