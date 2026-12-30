import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../features/messages/application/messages_providers.dart';
import 'marketplace_mode.dart';

/// Opens the Messages list, with the unread count. Hidden in Managed Rental unless something is unread:
/// the chat of a booking is opened from the booking.
class MessagesButton extends ConsumerWidget {
  const MessagesButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadConversationsProvider).value?.total ?? 0;
    final mode = ref.watch(marketplaceModeProvider).value?.mode;
    if (mode != MarketplaceMode.peerToPeer && unread == 0) {
      return const SizedBox.shrink();
    }
    return IconButton(
      tooltip: unread == 0 ? 'Messages' : 'Messages, $unread new',
      onPressed: () => context.push('/messages'),
      icon: Badge(
        isLabelVisible: unread > 0,
        backgroundColor: BrandColors.pinkStrong,
        label: Text(unread > 99 ? '99+' : '$unread'),
        child: const Icon(Icons.chat_bubble_outline),
      ),
    );
  }
}
