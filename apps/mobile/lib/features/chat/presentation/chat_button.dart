import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';

import '../application/chat_providers.dart';

/// "Message the Renter / Borrower" with the unread count. Build 1.5.
class ChatButton extends ConsumerWidget {
  const ChatButton({
    required this.bookingId,
    required this.otherParty,
    super.key,
  });

  final String bookingId;

  /// For example "the Renter".
  final String otherParty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread =
        ref.watch(unreadMessagesProvider).value?.byBooking[bookingId] ?? 0;
    return SecondaryButton(
      label: unread > 0
          ? 'Message $otherParty ($unread new)'
          : 'Message $otherParty',
      icon: Icons.chat_bubble_outline,
      onPressed: () async {
        await context.push('/chat/$bookingId');
        ref.invalidate(unreadMessagesProvider);
      },
    );
  }
}
