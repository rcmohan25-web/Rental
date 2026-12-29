import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rental_data/rental_data.dart';

import '../../notifications/application/notification_providers.dart';

/// Peer-to-Peer conversations. The one place this feature picks its repository.
final conversationRepositoryProvider = Provider<ConversationRepository>(
  (ref) => RentalBackend.conversations(),
);

/// One conversation, live (Supabase Realtime, RLS: the two people and admins).
final conversationProvider =
    StreamProvider.autoDispose.family<ConversationThread, String>(
  (ref, id) => ref.watch(conversationRepositoryProvider).watchThread(id),
);

/// Unread messages in total and per conversation. A new message also raises the bell, which is live.
final unreadConversationsProvider =
    FutureProvider.autoDispose<({int total, Map<String, int> byConversation})>(
        (ref) {
  _refreshWithTheBell(ref);
  return ref.watch(conversationRepositoryProvider).unread();
});

final blockedPeopleProvider = FutureProvider.autoDispose<List<BlockedPerson>>(
  (ref) => ref.watch(conversationRepositoryProvider).blocks(),
);

/// The loaded part of the Messages list.
class MessagesPage {
  const MessagesPage(
    this.items, {
    required this.hasMore,
    this.loadingMore = false,
    this.moreFailed = false,
  });

  final List<ConversationSummary> items;
  final bool hasMore;
  final bool loadingMore;
  final bool moreFailed;
}

/// The Messages list, newest first, 30 at a time.
class MessagesController extends AsyncNotifier<MessagesPage> {
  static const int pageSize = 30;

  @override
  Future<MessagesPage> build() async {
    _refreshWithTheBell(ref);
    final items = await ref
        .watch(conversationRepositoryProvider)
        // ignore: avoid_redundant_argument_values
        .list(limit: pageSize);
    return MessagesPage(items, hasMore: items.length == pageSize);
  }

  Future<void> loadMore() async {
    final page = state.value;
    if (page == null || !page.hasMore || page.loadingMore || state.isLoading) {
      return;
    }
    final loading = MessagesPage(page.items, hasMore: true, loadingMore: true);
    state = AsyncData(loading);
    MessagesPage next;
    try {
      final more = await ref
          .read(conversationRepositoryProvider)
          // ignore: avoid_redundant_argument_values
          .list(before: page.items.last.lastMessageAt, limit: pageSize);
      next = MessagesPage(
        [...page.items, ...more],
        hasMore: more.length == pageSize,
      );
    } catch (_) {
      next = MessagesPage(page.items, hasMore: true, moreFailed: true);
    }
    // The list was closed, or loaded again from the start in the meantime.
    if (!ref.mounted || !identical(state.value, loading)) return;
    state = AsyncData(next);
  }
}

final messagesProvider =
    AsyncNotifierProvider.autoDispose<MessagesController, MessagesPage>(
  MessagesController.new,
);

void _refreshWithTheBell(Ref ref) {
  ref.listen(unreadNotificationCountProvider, (before, now) {
    if (before?.value != null && before?.value != now.value) {
      ref.invalidateSelf();
    }
  });
}
