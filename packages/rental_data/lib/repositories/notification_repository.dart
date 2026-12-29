import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:equatable/equatable.dart';

import '../models/json_helpers.dart';

/// Which side of the booking the notification is for, so the app opens the right screen.
enum NotificationRole {
  renter('borrower'),
  owner('renter'),
  admin('admin'),
  none('none');

  const NotificationRole(this.wire);
  final String wire;

  static NotificationRole fromWire(String? value) => values.firstWhere(
        (e) => e.wire == value,
        orElse: () => NotificationRole.none,
      );
}

/// One row of the notification centre (`list_my_notifications`). [event] is a short code such as
/// `booking_payment_verified` or `reminder_return_tomorrow`; the app turns it into text.
class AppNotification extends Equatable {
  const AppNotification({
    required this.id,
    required this.event,
    required this.createdAt,
    this.bookingId,
    this.conversationId,
    this.itemTitle,
    this.readAt,
    this.role = NotificationRole.none,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) =>
      AppNotification(
        id: json['id'] as String,
        event: json['event'] as String,
        bookingId: json['booking_id'] as String?,
        conversationId: json['conversation_id'] as String?,
        itemTitle: json['item_title'] as String?,
        createdAt: parseTimestamp(json['created_at']),
        readAt: parseTimestampOrNull(json['read_at']),
        role: NotificationRole.fromWire(json['role'] as String?),
      );

  final String id;
  final String event;
  final String? bookingId;

  /// Set for Peer-to-Peer messages; then there is no booking.
  final String? conversationId;
  final String? itemTitle;
  final DateTime createdAt;
  final DateTime? readAt;
  final NotificationRole role;

  bool get isUnread => readAt == null;

  AppNotification markedRead(DateTime at) => AppNotification(
        id: id,
        event: event,
        bookingId: bookingId,
        conversationId: conversationId,
        itemTitle: itemTitle,
        createdAt: createdAt,
        readAt: readAt ?? at,
        role: role,
      );

  @override
  List<Object?> get props => [
        id,
        event,
        bookingId,
        conversationId,
        itemTitle,
        createdAt,
        readAt,
        role,
      ];
}

/// The signed-in user's notification centre (RPCs `list_my_notifications`,
/// `mark_notifications_read`, `count_unread_notifications`; Realtime on `notifications`).
abstract class NotificationRepository {
  /// Newest first, at most [limit] (1 to 99) at a time.
  Future<ListPage<AppNotification>> list({
    String? after,
    int limit = ListPage.size,
  });

  /// Marks [ids] read, or every unread notification when [ids] is null. Returns how many changed.
  Future<int> markRead({List<String>? ids});

  Future<int> unreadCount();

  /// The unread count now and again whenever a notification arrives or is read.
  Stream<int> watchUnreadCount();
}
