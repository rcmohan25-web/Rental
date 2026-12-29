import 'package:supabase_flutter/supabase_flutter.dart';

import '../chat_repository.dart';
import '../conversation_repository.dart';
import 'supabase_helpers.dart';
import 'table_changes.dart';

/// Peer-to-Peer conversations through the RPCs; realtime through `booking_messages`, which holds the
/// messages of both kinds of chat (RLS limits it to the two people and admins).
class SupabaseConversationRepository implements ConversationRepository {
  SupabaseConversationRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<PeerTerms> peerTerms() => guarded(
        () async => PeerTerms.fromJson(
          asRow(await _client.rpc('get_peer_terms')),
        ),
      );

  @override
  Future<({String conversationId, ChatMessage message})> start({
    required String itemId,
    required String body,
    String? termsId,
    String? appVersion,
    String? clientId,
  }) =>
      guarded(() async {
        final row = asRow(
          await _client.rpc(
            'start_conversation',
            params: {
              'p_item_id': itemId,
              'p_body': body,
              'p_terms_id': termsId,
              'p_app_version': appVersion,
              'p_client_id': clientId,
            },
          ),
        );
        return (
          conversationId: row['conversation_id'] as String,
          message: ChatMessage.fromJson(asRow(row['message'])),
        );
      });

  @override
  Future<ChatMessage> send(
    String conversationId,
    String body, {
    String? termsId,
    String? appVersion,
    String? clientId,
  }) =>
      guarded(
        () async => ChatMessage.fromJson(
          asRow(
            await _client.rpc(
              'send_conversation_message',
              params: {
                'p_conversation_id': conversationId,
                'p_body': body,
                'p_client_id': clientId,
                'p_terms_id': termsId,
                'p_app_version': appVersion,
              },
            ),
          ),
        ),
      );

  @override
  Future<List<ConversationSummary>> list({DateTime? before, int limit = 30}) =>
      guarded(() async {
        final rows = await _client.rpc(
          'list_my_conversations',
          params: {
            'p_before': before?.toUtc().toIso8601String(),
            'p_limit': limit,
          },
        );
        final photos = _client.storage.from('item-photos');
        return [
          for (final row in (rows as List? ?? const []).map(asRow))
            ConversationSummary.fromJson(
              row,
              itemPhotoUrl: switch (row['item_photo_path']) {
                final String path => photos.getPublicUrl(path),
                _ => null,
              },
            ),
        ];
      });

  @override
  Future<ConversationThread> thread(String conversationId) => guarded(
        () async => ConversationThread.fromJson(
          asRow(
            await _client.rpc(
              'list_conversation_messages',
              params: {
                'p_conversation_id': conversationId,
                'p_limit': chatMessageLimit,
              },
            ),
          ),
        ),
      );

  @override
  Stream<ConversationThread> watchThread(String conversationId) async* {
    yield await thread(conversationId);
    final changes = tableChanges(
      _client,
      table: 'booking_messages',
      column: 'conversation_id',
      value: conversationId,
    );
    await for (final _ in changes) {
      yield await thread(conversationId);
    }
  }

  @override
  Future<int> markRead(String conversationId) => guarded(() async {
        final result = await _client.rpc(
          'mark_conversation_read',
          params: {'p_conversation_id': conversationId},
        );
        return (result as num?)?.toInt() ?? 0;
      });

  @override
  Future<({int total, Map<String, int> byConversation})> unread() =>
      guarded(() async {
        final result = asRow(await _client.rpc('count_unread_messages'));
        final by = (result['by_conversation'] as Map?) ?? const {};
        return (
          total: (result['conversations_total'] as num?)?.toInt() ?? 0,
          byConversation: {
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

  @override
  Future<void> setBlocked(String userId, {required bool blocked}) =>
      guarded(() async {
        await _client.rpc(
          'set_user_block',
          params: {'p_user_id': userId, 'p_blocked': blocked},
        );
      });

  @override
  Future<List<BlockedPerson>> blocks() => guarded(() async {
        final rows = await _client.rpc('list_my_blocks');
        return [
          for (final row in (rows as List? ?? const []))
            BlockedPerson.fromJson(asRow(row)),
        ];
      });
}
