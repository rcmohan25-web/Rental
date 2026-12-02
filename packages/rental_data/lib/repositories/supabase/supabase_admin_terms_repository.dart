import 'package:supabase_flutter/supabase_flutter.dart';

import '../../models/models.dart';
import '../admin_terms_repository.dart';
import 'supabase_helpers.dart';

/// Reads every terms version (admin RLS policy) and publishes through `admin_publish_terms`.
class SupabaseAdminTermsRepository implements AdminTermsRepository {
  SupabaseAdminTermsRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<TermsDocument>> listAll() => guarded(() async {
        final rows = await _client
            .from('terms_documents')
            .select()
            .order('created_at', ascending: false);
        return [for (final row in rows) TermsDocument.fromJson(asRow(row))];
      });

  @override
  Future<void> publish({
    required TermsAudience audience,
    required String body,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_publish_terms',
          params: {'p_audience': audience.wire, 'p_body': body},
        );
      });
}
