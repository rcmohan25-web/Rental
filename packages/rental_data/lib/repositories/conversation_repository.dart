import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';
import 'chat_repository.dart';

/// The published Peer-to-Peer terms and whether the signed-in person accepted this version
/// (`get_peer_terms`).
class PeerTerms extends Equatable {
  const PeerTerms({
    required this.id,
    required this.version,
    required this.body,
    required this.accepted,
  });

  factory PeerTerms.fromJson(Map<String, dynamic> json) {
    final terms = Map<String, dynamic>.from(json['terms'] as Map);
    return PeerTerms(
      id: terms['id'] as String,
      version: terms['version'] as String,
      body: terms['content'] as String,
      accepted: json['accepted'] == true,
    );
  }

  final String id;
  final String version;
  final String body;
  final bool accepted;

  @override
  List<Object?> get props => [id, version, body, accepted];
}

/// One row of the Messages list (`list_my_conversations`).
class ConversationSummary extends Equatable {
  const ConversationSummary({
    required this.id,
    required this.itemId,
    required this.itemTitle,
    required this.iAmOwner,
    required this.otherUserId,
    required this.otherFirstName,
    required this.lastMessage,
    required this.lastMessageAt,
    this.itemPhotoUrl,
    this.unread = 0,
    this.closed = false,
  });

  factory ConversationSummary.fromJson(
    Map<String, dynamic> json, {
    String? itemPhotoUrl,
  }) =>
      ConversationSummary(
        id: json['id'] as String,
        itemId: json['item_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? '',
        itemPhotoUrl: itemPhotoUrl,
        iAmOwner: json['i_am_owner'] == true,
        otherUserId: json['other_user_id'] as String,
        otherFirstName: (json['other_first_name'] as String?) ?? '',
        lastMessage: ChatMessage.fromJson(
          Map<String, dynamic>.from(json['last_message'] as Map),
        ),
        lastMessageAt: parseTimestamp(json['last_message_at']),
        unread: (json['unread'] as num?)?.toInt() ?? 0,
        closed: json['closed'] == true,
      );

  final String id;
  final String itemId;
  final String itemTitle;
  final String? itemPhotoUrl;

  /// True for the person who lends the item.
  final bool iAmOwner;
  final String otherUserId;
  final String otherFirstName;
  final ChatMessage lastMessage;

  /// Sorts the list, and is the `before` of the next page.
  final DateTime lastMessageAt;
  final int unread;

  /// The other person deleted their account: readable, no answers.
  final bool closed;

  @override
  List<Object?> get props => [
        id,
        itemId,
        itemTitle,
        itemPhotoUrl,
        iAmOwner,
        otherUserId,
        otherFirstName,
        lastMessage,
        lastMessageAt,
        unread,
        closed,
      ];
}

/// One open conversation (`list_conversation_messages`), oldest message first.
class ConversationThread extends Equatable {
  const ConversationThread({
    required this.id,
    required this.itemId,
    required this.itemTitle,
    required this.iAmOwner,
    required this.messages,
    required this.canSend,
    required this.termsNeeded,
    this.otherUserId,
    this.otherFirstName = '',
    this.closed = false,
    this.blockedByMe = false,
  });

  factory ConversationThread.fromJson(Map<String, dynamic> json) =>
      ConversationThread(
        id: json['conversation_id'] as String,
        itemId: json['item_id'] as String,
        itemTitle: (json['item_title'] as String?) ?? '',
        iAmOwner: json['i_am_owner'] == true,
        otherUserId: json['other_user_id'] as String?,
        otherFirstName: (json['other_first_name'] as String?) ?? '',
        messages: [
          for (final m in (json['messages'] as List? ?? const []))
            ChatMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
        canSend: json['can_send'] == true,
        termsNeeded: json['terms_needed'] == true,
        closed: json['closed'] == true,
        blockedByMe: json['blocked_by_me'] == true,
      );

  final String id;
  final String itemId;
  final String itemTitle;
  final bool iAmOwner;

  /// Null for an admin who reads the conversation.
  final String? otherUserId;
  final String otherFirstName;
  final List<ChatMessage> messages;

  /// False when closed, blocked by either person, or the own account is suspended.
  final bool canSend;

  /// The person must accept the published terms with the next message.
  final bool termsNeeded;
  final bool closed;
  final bool blockedByMe;

  @override
  List<Object?> get props => [
        id,
        itemId,
        itemTitle,
        iAmOwner,
        otherUserId,
        otherFirstName,
        messages,
        canSend,
        termsNeeded,
        closed,
        blockedByMe,
      ];
}

/// Somebody the signed-in person blocked (`list_my_blocks`).
class BlockedPerson extends Equatable {
  const BlockedPerson({
    required this.userId,
    required this.firstName,
    required this.blockedAt,
  });

  factory BlockedPerson.fromJson(Map<String, dynamic> json) => BlockedPerson(
        userId: json['user_id'] as String,
        firstName: (json['first_name'] as String?) ?? '',
        blockedAt: parseTimestamp(json['blocked_at']),
      );

  final String userId;
  final String firstName;
  final DateTime blockedAt;

  @override
  List<Object?> get props => [userId, firstName, blockedAt];
}

/// Peer-to-Peer: a Renter and an Owner talk about a listing (docs/api-contract.md section 5.6b). There is
/// never a booking or a payment. Only a new conversation needs the active mode.
abstract class ConversationRepository {
  /// TERMS_UNAVAILABLE when none are published.
  Future<PeerTerms> peerTerms();

  /// The Renter's first message about a listing; continues the conversation when there is one. [termsId]
  /// and [appVersion] record the acceptance and are needed only while [PeerTerms.accepted] is false. The
  /// same [clientId] sends once. Errors: MODE_NOT_ACTIVE, ACCOUNT_RESTRICTED, KYC_REQUIRED, PHONE_REQUIRED,
  /// OWN_ITEM, ITEM_UNAVAILABLE, USER_BLOCKED, TERMS_NOT_ACCEPTED, TERMS_VERSION_MISMATCH,
  /// TERMS_UNAVAILABLE, INVALID_VALUE, RATE_LIMITED.
  Future<({String conversationId, ChatMessage message})> start({
    required String itemId,
    required String body,
    String? termsId,
    String? appVersion,
    String? clientId,
  });

  /// 1 to 1,000 characters. Errors: NOT_ALLOWED, INVALID_STATE (closed), and those of [start] about the
  /// person, the terms and the limits.
  Future<ChatMessage> send(
    String conversationId,
    String body, {
    String? termsId,
    String? appVersion,
    String? clientId,
  });

  /// Newest first. [before] is the [ConversationSummary.lastMessageAt] of the last row shown.
  Future<List<ConversationSummary>> list({DateTime? before, int limit = 30});

  Future<ConversationThread> thread(String conversationId);

  /// The thread, then again on every new or changed message (realtime).
  Stream<ConversationThread> watchThread(String conversationId);

  /// Marks the other person's messages read; returns how many changed.
  Future<int> markRead(String conversationId);

  /// Unread messages in total and per conversation.
  Future<({int total, Map<String, int> byConversation})> unread();

  /// As [ChatRepository.report].
  Future<void> report(String messageId, String reason);

  /// Stops new requests and Peer-to-Peer messages both ways; a running booking keeps its chat. Errors:
  /// INVALID_VALUE (yourself), NOT_ALLOWED (an admin, or nobody you had contact with).
  Future<void> setBlocked(String userId, {required bool blocked});

  Future<List<BlockedPerson>> blocks();
}
