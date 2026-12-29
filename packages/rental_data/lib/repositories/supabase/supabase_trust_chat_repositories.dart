import 'package:rental_core/rental_core.dart' show AppException, ListPage;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../admin_moderation_repository.dart';
import '../chat_repository.dart';
import '../image_upload.dart';
import '../trust_repository.dart';
import 'supabase_helpers.dart';
import 'table_changes.dart';

String _me(SupabaseClient client) {
  final id = client.auth.currentUser?.id;
  if (id == null) {
    throw const AppException(
      'Please sign in to continue.',
      code: 'NOT_AUTHENTICATED',
    );
  }
  return id;
}

/// Booking chat through the RPCs; realtime through `booking_messages` (RLS limits it to the
/// two parties and admins). The list RPC is read again on every change so hidden messages stay hidden.
class SupabaseChatRepository implements ChatRepository {
  SupabaseChatRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ChatThread> thread(String bookingId) => guarded(() async {
        return ChatThread.fromJson(
          asRow(
            await _client.rpc(
              'list_booking_messages',
              params: {'p_booking_id': bookingId, 'p_limit': chatMessageLimit},
            ),
          ),
        );
      });

  @override
  Stream<ChatThread> watchThread(String bookingId) async* {
    yield await thread(bookingId);
    final changes = tableChanges(
      _client,
      table: 'booking_messages',
      column: 'booking_id',
      value: bookingId,
    );
    await for (final _ in changes) {
      yield await thread(bookingId);
    }
  }

  @override
  Future<ChatMessage> send(
    String bookingId,
    String body, {
    String? clientId,
  }) =>
      guarded(() async {
        return ChatMessage.fromJson(
          asRow(
            await _client.rpc(
              'send_booking_message',
              params: {
                'p_booking_id': bookingId,
                'p_body': body,
                'p_client_id': clientId,
              },
            ),
          ),
        );
      });

  @override
  Future<int> markRead(String bookingId) => guarded(() async {
        final result = await _client.rpc(
          'mark_booking_messages_read',
          params: {'p_booking_id': bookingId},
        );
        return (result as num?)?.toInt() ?? 0;
      });

  @override
  Future<({int total, Map<String, int> byBooking})> unread() =>
      guarded(() async {
        final result = asRow(await _client.rpc('count_unread_messages'));
        final by = (result['by_booking'] as Map?) ?? const {};
        return (
          total: (result['total'] as num?)?.toInt() ?? 0,
          byBooking: {
            for (final e in by.entries) '${e.key}': (e.value as num).toInt(),
          },
        );
      });

  @override
  Future<void> report(String messageId, String reason) => guarded(() async {
        await _client.rpc(
          'report_booking_message',
          params: {'p_message_id': messageId, 'p_reason': reason.trim()},
        );
      });
}

/// Trust summary and the profile photo.
class SupabaseTrustRepository implements TrustRepository {
  SupabaseTrustRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<UserTrust> trust(String userId) => guarded(() async {
        final row = asRow(
          await _client.rpc('get_user_trust', params: {'p_user_id': userId}),
        );
        final path = row['avatar_path'] as String?;
        return UserTrust.fromJson(
          row,
          avatarUrl: path == null
              ? null
              : _client.storage.from('avatars').getPublicUrl(path),
        );
      });

  @override
  Future<String> uploadAvatar(ImageUpload photo) => guarded(() async {
        final path = '${_me(_client)}/${randomId()}.${extensionFor(photo)}';
        await _client.storage.from('avatars').uploadBinary(
              path,
              photo.bytes,
              fileOptions: FileOptions(contentType: photo.contentType),
            );
        await _client.rpc('set_my_avatar', params: {'p_path': path});
        return _client.storage.from('avatars').getPublicUrl(path);
      });

  @override
  Future<void> removeAvatar() => guarded(() async {
        await _client.rpc('set_my_avatar', params: {'p_path': null});
      });
}

/// Admin moderation through the RPCs.
class SupabaseAdminModerationRepository implements AdminModerationRepository {
  SupabaseAdminModerationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<ListPage<AdminReview>> listReviews({
    bool hiddenOnly = false,
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_reviews',
          params: {
            'p_hidden_only': hiddenOnly,
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, AdminReview.fromJson);
      });

  @override
  Future<void> setReviewHidden(
    String reviewId, {
    required bool hidden,
    String? reason,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_hide_review',
          params: {
            'p_review_id': reviewId,
            'p_hidden': hidden,
            'p_reason': reason,
          },
        );
      });

  @override
  Future<ListPage<MessageReport>> listMessageReports({
    String? status = 'open',
    String? after,
    int limit = ListPage.size,
  }) =>
      guarded(() async {
        final rows = await _client.rpc(
          'admin_list_message_reports',
          params: {
            'p_status': status,
            'p_newest': status != 'open',
            'p_limit': limit + 1,
            'p_after': after,
          },
        );
        return ListPage.fromRows(rows, limit, MessageReport.fromJson);
      });

  @override
  Future<void> resolveMessageReport(
    String reportId, {
    required String outcome,
    required String note,
    bool hideMessage = false,
  }) =>
      guarded(() async {
        await _client.rpc(
          'admin_resolve_message_report',
          params: {
            'p_report_id': reportId,
            'p_outcome': outcome,
            'p_note': note,
            'p_hide_message': hideMessage,
          },
        );
      });

  @override
  Future<void> setLegalName(String userId, String? legalName) =>
      guarded(() async {
        await _client.rpc(
          'admin_set_legal_name',
          params: {'p_user_id': userId, 'p_legal_name': legalName},
        );
      });
}
