import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../../shared/back_to_explore.dart';
import '../application/message_errors.dart';
import '../application/messages_providers.dart';

/// Every Peer-to-Peer conversation of the signed-in person, newest first.
class MessagesScreen extends ConsumerWidget {
  const MessagesScreen({super.key});

  Future<void> _open(
    BuildContext context,
    WidgetRef ref,
    ConversationSummary c,
  ) async {
    await context.push('/conversation/${c.id}');
    if (context.mounted) ref.invalidate(messagesProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(messagesProvider);
    return BackToExplore(
      child: Scaffold(
        appBar: AppBar(
          leading: backToExploreButton(context),
          title: const Text('Messages'),
          actions: [
            IconButton(
              tooltip: 'Blocked people',
              icon: const Icon(Icons.block),
              onPressed: () => context.push('/messages/blocked'),
            ),
          ],
        ),
        body: list.when(
          loading: () => const LoadingView(message: 'Loading messages'),
          error: (e, _) => ErrorState(
            message: friendlyMessageError(e),
            onRetry: () => ref.invalidate(messagesProvider),
          ),
          data: (page) => RefreshIndicator(
            onRefresh: () => ref.refresh(messagesProvider.future),
            child: page.items.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(height: 80),
                      EmptyState(
                        title: 'No conversations yet',
                        message:
                            'When you contact an Owner about a listing, or '
                            'somebody contacts you, it appears here. The chat '
                            'of a booking is on the booking itself.',
                        icon: Icons.chat_bubble_outline,
                      ),
                    ],
                  )
                : NotificationListener<ScrollNotification>(
                    onNotification: (n) {
                      if (n.metrics.extentAfter < 300 && !page.moreFailed) {
                        ref.read(messagesProvider.notifier).loadMore();
                      }
                      return false;
                    },
                    child: ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: page.items.length + (page.hasMore ? 1 : 0),
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, i) => i == page.items.length
                          ? _More(
                              page: page,
                              onTap:
                                  ref.read(messagesProvider.notifier).loadMore,
                            )
                          : _Row(
                              page.items[i],
                              onTap: () => _open(context, ref, page.items[i]),
                            ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.c, {required this.onTap});

  final ConversationSummary c;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bold = TextStyle(
      fontWeight: c.unread > 0 ? FontWeight.w700 : FontWeight.w400,
    );
    return ListTile(
      leading: ClipRRect(
        borderRadius: BorderRadius.circular(AppTheme.radius),
        child: SizedBox.square(
          dimension: 52,
          child: c.itemPhotoUrl == null
              ? const _NoPhoto()
              : CachedNetworkImage(
                  imageUrl: c.itemPhotoUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => const _NoPhoto(),
                  errorWidget: (_, __, ___) => const _NoPhoto(),
                ),
        ),
      ),
      title: Text(
        '${c.otherFirstName} · ${c.itemTitle}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: bold,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${c.lastMessage.mine ? 'You: ' : ''}${c.lastMessage.body}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: bold,
          ),
          Text(
            '${c.iAmOwner ? 'Your listing' : 'You asked'} · '
            '${Formatters.dateTime(c.lastMessageAt.toLocal())}'
            '${c.closed ? ' · Closed' : ''}',
            style: const TextStyle(fontSize: 12, color: BrandColors.textMuted),
          ),
        ],
      ),
      trailing: c.unread == 0
          ? null
          : Badge(
              backgroundColor: BrandColors.hotPink,
              label: Text(
                c.unread > 99 ? '99+' : '${c.unread}',
                semanticsLabel: '${c.unread} new',
              ),
            ),
      onTap: onTap,
    );
  }
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: BrandColors.border,
        child: Icon(Icons.image_outlined, color: BrandColors.textMuted),
      );
}

class _More extends StatelessWidget {
  const _More({required this.page, required this.onTap});

  final MessagesPage page;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(16),
        child: page.loadingMore
            ? const Center(child: CircularProgressIndicator())
            : SecondaryButton(
                label: page.moreFailed
                    ? 'Could not load more. Tap to retry'
                    : 'Show older conversations',
                onPressed: onTap,
              ),
      );
}
