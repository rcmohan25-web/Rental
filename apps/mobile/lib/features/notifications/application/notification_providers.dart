import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_core/rental_core.dart' show ListPage;
import 'package:rental_data/rental_data.dart';

import '../../../shared/paged.dart';

/// The one place the mobile app picks its notification repository.
final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => RentalBackend.notifications(),
);

/// Notifications, newest first. Invalidate to reload.
final notificationsProvider = AsyncNotifierProvider.autoDispose<
    PagedNotifier<AppNotification>, ListPage<AppNotification>>(
  () => PagedNotifier((ref) {
    final repo = ref.watch(notificationRepositoryProvider);
    return (after) => repo.list(after: after);
  }),
);

/// Unread count for the bell, live (Supabase Realtime, or the fake store).
final unreadNotificationCountProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(notificationRepositoryProvider).watchUnreadCount(),
);

/// The one place the mobile app picks its push repository (device
/// tokens and push and e-mail settings).
final pushRepositoryProvider = Provider<PushRepository>(
  (ref) => RentalBackend.push(),
);

/// Push and e-mail settings of the signed-in user.
final notificationPreferencesProvider =
    FutureProvider.autoDispose<NotificationPreferences>(
  (ref) => ref.watch(pushRepositoryProvider).getPreferences(),
);

/// Groups of events shown in the settings, in this order. Admin-only events
/// are not listed.
const List<(String, List<String>)> notificationEventGroups = [
  (
    'Requests',
    [
      'booking_requested',
      'booking_renter_accepted',
      'booking_declined',
      'booking_expired',
      'booking_cancelled',
    ],
  ),
  (
    'Payments and money',
    [
      'booking_awaiting_payment',
      'booking_payment_submitted',
      'booking_payment_verified',
      'payout_paid',
      'refund_paid',
    ],
  ),
  (
    'Delivery and return',
    [
      'booking_handed_over',
      'booking_returned',
      'booking_completed',
      'booking_disputed',
    ],
  ),
  ('Messages', ['chat_message', 'conversation_message']),
  (
    'Reminders',
    [
      'reminder_pay_now',
      'reminder_request_expiring',
      'reminder_pickup_today',
      'reminder_return_tomorrow',
      'reminder_return_today',
    ],
  ),
  (
    'Ratings, reports and complaints',
    [
      'review_received',
      'report_reviewed',
      'complaint_received',
      'complaint_in_review',
      'complaint_answered',
    ],
  ),
];

/// A short label for an event code in the settings list.
String notificationEventLabel(String event) => switch (event) {
      'booking_requested' => 'New or sent requests',
      'booking_renter_accepted' => 'Request accepted',
      'booking_declined' => 'Request declined',
      'booking_expired' => 'Request expired',
      'booking_cancelled' => 'Booking cancelled',
      'booking_awaiting_payment' => 'Ready to pay',
      'booking_payment_submitted' => 'Payment sent for checking',
      'booking_payment_verified' => 'Payment verified',
      'payout_paid' => 'Earning paid',
      'refund_paid' => 'Deposit refunded',
      'booking_handed_over' => 'Item handed over',
      'booking_returned' => 'Item returned',
      'booking_completed' => 'Booking completed',
      'booking_disputed' => 'Booking under review',
      'chat_message' => 'Messages about a booking',
      'conversation_message' => 'Messages about a listing',
      'reminder_pay_now' => 'Payment still open',
      'reminder_request_expiring' => 'Request expires soon',
      'reminder_pickup_today' => 'Handover day',
      'reminder_return_tomorrow' => 'Return due tomorrow',
      'reminder_return_today' => 'Return due today',
      'review_received' => 'New rating',
      'report_reviewed' => 'Report reviewed',
      'complaint_received' => 'Complaint received',
      'complaint_in_review' => 'Complaint in review',
      'complaint_answered' => 'Complaint answered',
      _ => event,
    };
