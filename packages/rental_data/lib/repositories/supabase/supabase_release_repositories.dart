import 'package:supabase_flutter/supabase_flutter.dart';

import '../release_repositories.dart';
import 'supabase_helpers.dart';

/// `get_app_status` (also callable before sign-in).
class SupabaseAppStatusRepository implements AppStatusRepository {
  SupabaseAppStatusRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AppStatus> status() => guarded(() async {
        final result = await _client.rpc('get_app_status');
        return result is Map
            ? AppStatus.fromJson(asRow(result))
            : AppStatus.none;
      });
}

/// `get_legal_info` (also callable before sign-in).
class SupabaseLegalInfoRepository implements LegalInfoRepository {
  SupabaseLegalInfoRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<LegalInfo> info() => guarded(() async {
        final result = await _client.rpc('get_legal_info');
        return LegalInfo.fromJson(asRow(result));
      });
}

/// `get_my_terms_acceptances`.
class SupabaseTermsHistoryRepository implements TermsHistoryRepository {
  SupabaseTermsHistoryRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<AcceptedTerms>> myAcceptedTerms({String? bookingId}) =>
      guarded(() async {
        final result = await _client.rpc(
          'get_my_terms_acceptances',
          params: {'p_booking_id': bookingId},
        );
        return [
          for (final row in (result is List ? result : const []))
            AcceptedTerms.fromJson(Map<String, dynamic>.from(row as Map)),
        ];
      });
}

/// `admin_release_status`, `admin_record_terms_review` and `admin_update_setting` for the two
/// release keys.
class SupabaseAdminReleaseRepository implements AdminReleaseRepository {
  SupabaseAdminReleaseRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ReleaseStatus> status() => guarded(() async {
        final result = await _client.rpc('admin_release_status');
        return ReleaseStatus.fromJson(asRow(result));
      });

  @override
  Future<void> recordTermsReview({
    required String termsId,
    required String note,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_record_terms_review',
          params: {'p_terms_id': termsId, 'p_note': note.trim()},
        );
      });

  @override
  Future<void> setMinAppVersion(String version) => guarded(() async {
        await _client.rpc(
          'admin_update_setting',
          params: {'p_key': 'min_app_version', 'p_value': version.trim()},
        );
      });

  @override
  Future<void> setServiceNotice(String notice) => guarded(() async {
        await _client.rpc(
          'admin_update_setting',
          params: {'p_key': 'service_notice', 'p_value': notice.trim()},
        );
      });
}
