import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/back_to_explore.dart';
import '../../../shared/friendly_errors.dart';
import '../application/notification_providers.dart';
import '../application/notification_text.dart';

/// Notification centre: booking updates, reminders and ratings, newest first. Tapping one marks it
/// read and opens its screen.
class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  bool _marking = false;

  Future<void> _markAll() async {
    setState(() => _marking = true);
    try {
      await ref.read(notificationRepositoryProvider).markRead();
      ref.invalidate(notificationsProvider);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyError(e))));
      }
    } finally {
      if (mounted) setState(() => _marking = false);
    }
  }

  Future<void> _open(AppNotification n, NotificationCopy copy) async {
    if (n.isUnread) {
      try {
        await ref.read(notificationRepositoryProvider).markRead(ids: [n.id]);
        ref.invalidate(notificationsProvider);
      } catch (_) {
        // Opening the screen matters more than the read mark.
      }
    }
    final route = copy.route;
    if (route != null && mounted) await context.push(route);
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(notificationsProvider);
    final hasUnread = list.maybeWhen(
      data: (items) => items.any((n) => n.isUnread),
      orElse: () => false,
    );
    return BackToExplore(
      child: Scaffold(
        appBar: AppBar(
          leading: backToExploreButton(context),
          title: const Text('Notifications'),
          actions: [
            if (hasUnread)
              IconButton(
                tooltip: 'Mark all read',
                icon: const Icon(Icons.done_all),
                onPressed: _marking ? null : _markAll,
              ),
            IconButton(
              tooltip: 'Push and e-mail settings',
              icon: const Icon(Icons.tune),
              onPressed: () => context.push('/notifications/settings'),
            ),
          ],
        ),
        body: list.when(
          loading: () => const LoadingView(message: 'Loading notifications'),
          error: (e, _) => ErrorState(
            message: friendlyError(e),
            onRetry: () => ref.invalidate(notificationsProvider),
          ),
          data: (items) => RefreshIndicator(
            onRefresh: () => ref.refresh(notificationsProvider.future),
            child: items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 80),
                      EmptyState(
                        title: 'No notifications yet',
                        message: 'Booking updates and reminders appear here.',
                        icon: Icons.notifications_none,
                      ),
                    ],
                  )
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      if (i == items.length) {
                        return const Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            HonestyTexts.notificationsInApp,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: BrandColors.textMuted,
                            ),
                          ),
                        );
                      }
                      final n = items[i];
                      final copy = notificationCopy(n);
                      return ListTile(
                        leading: Icon(
                          n.isUnread
                              ? Icons.notifications_active
                              : Icons.notifications_none,
                          color: n.isUnread
                              ? BrandColors.hotPink
                              : BrandColors.textMuted,
                        ),
                        title: Text(
                          copy.title,
                          style: TextStyle(
                            fontWeight:
                                n.isUnread ? FontWeight.w700 : FontWeight.w400,
                          ),
                        ),
                        subtitle: Text(
                          '${copy.body}\n'
                          '${Formatters.dateTime(n.createdAt.toLocal())}'
                          '${n.isUnread ? ' · New' : ''}',
                        ),
                        isThreeLine: true,
                        trailing: copy.route == null
                            ? null
                            : const Icon(Icons.chevron_right),
                        onTap: () => _open(n, copy),
                      );
                    },
                  ),
          ),
        ),
      ),
    );
  }
}
