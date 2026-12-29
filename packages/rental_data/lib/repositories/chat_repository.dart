import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// One chat message of a booking or of a Peer-to-Peer conversation; exactly one of [bookingId] and
/// [conversationId] is set. In a conversation nothing is masked. [body] is what everyone sees: before payment_verified phone numbers,
/// e-mail addresses and links are already replaced on the server ([masked] says so).
class ChatMessage extends Equatable {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.mine,
    required this.body,
    required this.createdAt,
    this.bookingId,
    this.conversationId,
    this.masked = false,
    this.hidden = false,
    this.readAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        bookingId: json['booking_id'] as String?,
        conversationId: json['conversation_id'] as String?,
        senderId: json['sender_id'] as String,
        mine: (json['mine'] as bool?) ?? false,
        body: (json['body'] as String?) ?? '',
        masked: (json['masked'] as bool?) ?? false,
        hidden: (json['hidden'] as bool?) ?? false,
        createdAt: parseTimestamp(json['created_at']),
        readAt: parseTimestampOrNull(json['read_at']),
      );

  final String id;
  final String? bookingId;
  final String? conversationId;
  final String senderId;

  /// Sent by the signed-in user.
  final bool mine;
  final String body;
  final bool masked;

  /// Removed by a Sapati admin after a report.
  final bool hidden;
  final DateTime createdAt;
  final DateTime? readAt;

  @override
  List<Object?> get props => [
        id,
        bookingId,
        conversationId,
        senderId,
        mine,
        body,
        masked,
        hidden,
        createdAt,
        readAt,
      ];
}

/// The conversation of one booking (`list_booking_messages`), oldest first.
/// How many of the newest messages a conversation shows.
const int chatMessageLimit = 200;

class ChatThread extends Equatable {
  const ChatThread({
    required this.bookingId,
    required this.messages,
    required this.canSend,
    required this.masking,
  });

  factory ChatThread.fromJson(Map<String, dynamic> json) => ChatThread(
        bookingId: json['booking_id'] as String,
        messages: [
          for (final m in (json['messages'] as List? ?? const []))
            ChatMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ],
        canSend: (json['can_send'] as bool?) ?? false,
        masking: (json['masking'] as bool?) ?? true,
      );

  final String bookingId;
  final List<ChatMessage> messages;

  /// False once a request is declined, expired or cancelled (read-only).
  final bool canSend;

  /// True until payment_verified: contact details are masked.
  final bool masking;

  int get unreadFromOther =>
      messages.where((m) => !m.mine && m.readAt == null).length;

  @override
  List<Object?> get props => [bookingId, messages, canSend, masking];
}

/// Booking chat: RPCs `list_booking_messages`, `send_booking_message`,
/// `mark_booking_messages_read`, `count_unread_messages`, `report_booking_message`; Supabase Realtime on
/// `booking_messages` (RLS: the two parties and admins only).
abstract class ChatRepository {
  Future<ChatThread> thread(String bookingId);

  /// The thread, then again on every new or changed message (realtime).
  Stream<ChatThread> watchThread(String bookingId);

  /// 1 to 1,000 characters. The same [clientId] sends once (a retry returns the first message).
  /// Errors: NOT_ALLOWED, INVALID_STATE (chat closed), INVALID_VALUE, RATE_LIMITED.
  Future<ChatMessage> send(String bookingId, String body, {String? clientId});

  /// Marks the other person's messages read; returns how many changed.
  Future<int> markRead(String bookingId);

  /// Unread messages in total and per booking id.
  Future<({int total, Map<String, int> byBooking})> unread();

  /// REASON_REQUIRED (under 3 characters), ALREADY_REPORTED, NOT_ALLOWED (own message or not a party).
  Future<void> report(String messageId, String reason);
}
