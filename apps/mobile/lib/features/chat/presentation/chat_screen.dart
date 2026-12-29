import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rental_core/rental_core.dart';
import 'package:rental_data/rental_data.dart';

import '../../item_details/application/booking_error_messages.dart';
import '../application/chat_providers.dart';
import 'widgets/message_bubble.dart';
import 'widgets/message_composer.dart';
import 'widgets/report_message_dialog.dart';

/// The chat of one booking, open from the request on. Until the payment is verified the
/// server hides phone numbers, e-mail addresses and links. Long-press a message from the other person to
/// report it.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  int _seen = -1;

  Future<bool> _send(String body, String clientId) async {
    try {
      await ref
          .read(chatRepositoryProvider)
          .send(widget.bookingId, body, clientId: clientId);
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(friendlyBookingError(e))));
      }
      return false;
    }
  }

  void _markReadIfNew(ChatThread t) {
    final count = t.messages.length;
    if (count == _seen || t.unreadFromOther == 0) {
      _seen = count;
      return;
    }
    _seen = count;
    unawaited(_markRead());
  }

  Future<void> _markRead() async {
    try {
      await ref.read(chatRepositoryProvider).markRead(widget.bookingId);
      if (mounted) ref.invalidate(unreadMessagesProvider);
    } catch (_) {
      // Read receipts are best effort; the next open tries again.
    }
  }

  @override
  Widget build(BuildContext context) {
    final thread = ref.watch(chatThreadProvider(widget.bookingId));
    return Scaffold(
      appBar: AppBar(title: const Text('Chat')),
      body: thread.when(
        loading: () => const LoadingView(message: 'Loading messages'),
        error: (e, _) => ErrorState(
          message: friendlyBookingError(e),
          onRetry: () => ref.invalidate(chatThreadProvider(widget.bookingId)),
        ),
        data: (t) {
          _markReadIfNew(t);
          return SafeArea(
            child: Column(
              children: [
                if (t.masking)
                  Container(
                    width: double.infinity,
                    color: BrandColors.background,
                    padding: const EdgeInsets.all(12),
                    child: const Text(
                      HonestyTexts.chatMasking,
                      style: TextStyle(color: BrandColors.textMuted),
                    ),
                  ),
                Expanded(
                  child: t.messages.isEmpty
                      ? const EmptyState(
                          title: 'No messages yet',
                          message: 'Ask about the item, the dates or the '
                              'delivery time.',
                          icon: Icons.chat_bubble_outline,
                        )
                      : MessageBubbles(
                          messages: t.messages,
                          onReport: (m) => reportMessage(
                            context,
                            (reason) => ref
                                .read(chatRepositoryProvider)
                                .report(m.id, reason),
                            example: 'asks me to pay outside the app',
                          ),
                        ),
                ),
                if (t.canSend)
                  MessageComposer(onSend: _send)
                else
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text(
                      'This request is closed, so the chat is read-only.',
                      style: TextStyle(color: BrandColors.textMuted),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
