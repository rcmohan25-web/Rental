import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

/// The one place the mobile app picks its notification repository.
final notificationRepositoryProvider = Provider<NotificationRepository>(
  (ref) => RentalBackend.notifications(),
);

/// The newest 100 notifications. Invalidate to reload.
final notificationsProvider = FutureProvider.autoDispose<List<AppNotification>>(
  (ref) => ref.watch(notificationRepositoryProvider).list(limit: 100),
);

/// Unread count for the bell, live (Supabase Realtime, or the fake store).
final unreadNotificationCountProvider = StreamProvider.autoDispose<int>(
  (ref) => ref.watch(notificationRepositoryProvider).watchUnreadCount(),
);
