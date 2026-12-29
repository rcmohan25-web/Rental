import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// One review for the admin moderation page (`admin_list_reviews`).
class AdminReview extends Equatable {
  const AdminReview({
    required this.id,
    required this.bookingId,
    required this.rating,
    required this.reviewerRole,
    required this.createdAt,
    required this.reviewerName,
    required this.targetName,
    this.comment,
    this.itemTitle,
    this.hiddenAt,
    this.hiddenReason,
  });

  factory AdminReview.fromJson(Map<String, dynamic> json) => AdminReview(
        id: json['id'] as String,
        bookingId: json['booking_id'] as String,
        rating: (json['rating'] as num?)?.toInt() ?? 0,
        reviewerRole: (json['reviewer_role'] as String?) ?? '',
        createdAt: parseTimestamp(json['created_at']),
        reviewerName: (json['reviewer_name'] as String?) ?? '',
        targetName: (json['target_name'] as String?) ?? '',
        comment: json['comment'] as String?,
        itemTitle: json['item_title'] as String?,
        hiddenAt: parseTimestampOrNull(json['hidden_at']),
        hiddenReason: json['hidden_reason'] as String?,
      );

  final String id;
  final String bookingId;
  final int rating;
  final String reviewerRole;
  final DateTime createdAt;
  final String reviewerName;
  final String targetName;
  final String? comment;
  final String? itemTitle;
  final DateTime? hiddenAt;
  final String? hiddenReason;

  bool get hidden => hiddenAt != null;

  @override
  List<Object?> get props => [
        id,
        bookingId,
        rating,
        reviewerRole,
        createdAt,
        reviewerName,
        targetName,
        comment,
        itemTitle,
        hiddenAt,
        hiddenReason,
      ];
}

/// One reported chat message (`admin_list_message_reports`). [originalBody] is the unmasked text when
/// masking changed it: admins only.
class MessageReport extends Equatable {
  const MessageReport({
    required this.id,
    required this.messageId,
    required this.reason,
    required this.status,
    required this.body,
    required this.senderName,
    required this.reporterName,
    required this.createdAt,
    this.bookingId,
    this.conversationId,
    this.originalBody,
    this.hidden = false,
    this.resolutionNote,
    this.itemTitle,
  });

  factory MessageReport.fromJson(Map<String, dynamic> json) => MessageReport(
        id: json['id'] as String,
        messageId: json['message_id'] as String,
        bookingId: json['booking_id'] as String?,
        conversationId: json['conversation_id'] as String?,
        reason: (json['reason'] as String?) ?? '',
        status: (json['status'] as String?) ?? 'open',
        body: (json['body'] as String?) ?? '',
        originalBody: json['original_body'] as String?,
        hidden: (json['hidden'] as bool?) ?? false,
        senderName: (json['sender_name'] as String?) ?? '',
        reporterName: (json['reporter_name'] as String?) ?? '',
        resolutionNote: json['resolution_note'] as String?,
        itemTitle: json['item_title'] as String?,
        createdAt: parseTimestamp(json['created_at']),
      );

  final String id;
  final String messageId;

  /// Exactly one is set: a booking chat or a Peer-to-Peer conversation.
  final String? bookingId;
  final String? conversationId;
  final String reason;

  /// open, dismissed or actioned.
  final String status;
  final String body;
  final String? originalBody;
  final bool hidden;
  final String senderName;
  final String reporterName;
  final String? resolutionNote;
  final String? itemTitle;
  final DateTime createdAt;

  @override
  List<Object?> get props => [
        id,
        messageId,
        bookingId,
        conversationId,
        reason,
        status,
        body,
        originalBody,
        hidden,
        senderName,
        reporterName,
        resolutionNote,
        itemTitle,
        createdAt,
      ];
}

/// Admin moderation: reviews, chat reports and the verified legal name. Every change is
/// audited on the server.
abstract class AdminModerationRepository {
  /// Newest first.
  Future<ListPage<AdminReview>> listReviews({
    bool hiddenOnly = false,
    String? after,
    int limit = ListPage.size,
  });

  /// Hiding needs a reason (REASON_REQUIRED); hiding twice is INVALID_STATE.
  Future<void> setReviewHidden(
    String reviewId, {
    required bool hidden,
    String? reason,
  });

  /// Open reports oldest first, the others newest first.
  Future<ListPage<MessageReport>> listMessageReports({
    String? status = 'open',
    String? after,
    int limit = ListPage.size,
  });

  /// [outcome] dismissed or actioned; a note is required (NOTE_REQUIRED).
  Future<void> resolveMessageReport(
    String reportId, {
    required String outcome,
    required String note,
    bool hideMessage = false,
  });

  /// The name on the user's checked ID; null clears it.
  Future<void> setLegalName(String userId, String? legalName);
}
